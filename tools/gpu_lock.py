"""Shared helpers for the GPU job lock (tools/gpu_preview.py; also importable from Blender's Python). Stdlib only, Linux only.

The lock is the flock(2) file every GPU job on this machine uses (`flock /tmp/opencode/pl-bake.lock <cmd>`). It is opened
without truncating and never unlinked or replaced, so everybody locks the same inode."""
import os
import re
import subprocess

DEFAULT_LOCK = "/tmp/opencode/pl-bake.lock"
SMI_TIMEOUT_S = 5.0

## Output lines of Cycles / CUDA / OptiX that mean a GPU allocation failed: the job's result files can't be trusted, whatever
## its exit code says. Bytes, matched case-insensitively, each within one line of at most OOM_MATCH_MAX bytes.
OOM_PATTERNS = (
	rb"out of (?:gpu|video|device)(?: and (?:shared )?host)? memory",
	rb"out of memory in (?:cuda|optix)",
	rb"(?:cuda|optix)(?:_error)?(?:_device|_host)?_out_of_memory",
	rb"(?:cuda|optix)\b[^\r\n]{0,80}\bout of memory",
)
OOM_MATCH_MAX = 200
_OOM_RE = re.compile(b"|".join(OOM_PATTERNS), re.IGNORECASE)


class OomScanner:
	"""Looks for OOM_PATTERNS in one output stream fed in arbitrary chunks (a match may be split between two)."""

	def __init__(self):
		self.found = False
		self._tail = b""

	def feed(self, data):
		if not self.found:
			text = self._tail + data
			self.found = _OOM_RE.search(text) is not None
			self._tail = text[-OOM_MATCH_MAX:]


def lock_path():
	"""Path of the main lock file (env PL_GPU_LOCK overrides it, for tests)."""
	return os.environ.get("PL_GPU_LOCK") or DEFAULT_LOCK


def open_lock(path):
	"""Opens (creating if needed, never truncating) a lock file and returns its non-inheritable fd."""
	os.makedirs(os.path.dirname(os.path.abspath(path)), exist_ok=True)
	return os.open(path, os.O_RDWR | os.O_CREAT, 0o666)


def _parse_lock_line(tokens, st):
	"""(mode, pid, is_waiter) of one /proc/locks style line if it is a FLOCK on the inode of `st`, else None."""
	# "1: [->] FLOCK ADVISORY WRITE 1234 08:01:5678 0 EOF"
	waiter = "->" in tokens
	tokens = [t for t in tokens if t != "->"]
	if len(tokens) < 6 or tokens[1] != "FLOCK":
		return None
	try:
		major, minor, inode = tokens[5].split(":")
		if (int(major, 16), int(minor, 16), int(inode)) != (os.major(st.st_dev), os.minor(st.st_dev), st.st_ino):
			return None
		return tokens[3], int(tokens[4]), waiter
	except ValueError:
		return None


def proc_locks(path):
	"""All FLOCKs on `path` from /proc/locks as a list of (mode "READ"/"WRITE", pid, is_waiter); None if unreadable."""
	try:
		st = os.stat(path)
		with open("/proc/locks") as f:
			lines = f.readlines()
	except OSError:
		return None
	found = (_parse_lock_line(line.split(), st) for line in lines)
	return [entry for entry in found if entry]


def _stat_fields(pid):
	"""Fields of /proc/<pid>/stat after the command name (index 0 = state, 1 = ppid, 19 = start time), or None."""
	try:
		with open("/proc/%d/stat" % pid, "rb") as f:
			return f.read().rsplit(b")", 1)[1].split()
	except (OSError, IndexError):
		return None


def proc_start_time(pid):
	"""Start time of a process in clock ticks since boot (tells a reused pid apart), or None."""
	fields = _stat_fields(pid)
	return int(fields[19]) if fields else None


def held_by_ancestor(path=None, pid=None):
	"""Whether this process (or `pid`) or an ancestor already holds a FLOCK on the lock file: None, "READ" or "WRITE".

	Taking the lock again in that case would deadlock on the parent. Processes of other users are unreadable and skipped."""
	try:
		st = os.stat(path or lock_path())
	except OSError:
		return None
	result = None
	pid = pid or os.getpid()
	seen = set()
	while pid > 0 and pid not in seen:
		seen.add(pid)
		base = "/proc/%d/fdinfo" % pid
		try:
			names = os.listdir(base)
		except OSError:
			names = []
		for name in names:
			try:
				with open(os.path.join(base, name)) as f:
					lines = f.readlines()
			except OSError:
				continue
			for line in lines:
				if not line.startswith("lock:"):
					continue
				entry = _parse_lock_line(line.split()[1:], st)
				if entry and not entry[2]:
					if entry[0] == "WRITE":
						return "WRITE"
					result = entry[0]
		fields = _stat_fields(pid)
		pid = int(fields[1]) if fields else 0
	return result


def _nvidia_smi(args, timeout):
	"""Output lines of nvidia-smi (GPU 0, csv without header and units), or None on any failure or timeout."""
	command = [os.environ.get("PL_NVIDIA_SMI") or "nvidia-smi", "--id=0", "--format=csv,noheader,nounits"] + args
	try:
		proc = subprocess.Popen(command, stdin=subprocess.DEVNULL, stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, text=True, errors="replace")
	except OSError:
		return None
	try:
		out, _ = proc.communicate(timeout=timeout)
	except subprocess.TimeoutExpired:
		proc.kill()
		try:
			proc.wait(timeout=1)   # a process stuck in the driver can't be killed: don't hang with it
		except subprocess.TimeoutExpired:
			pass
		proc.stdout.close()
		return None
	if proc.returncode != 0:
		return None
	return [line.strip() for line in out.splitlines() if line.strip()]


def free_vram_mib(timeout=SMI_TIMEOUT_S):
	"""Free VRAM of GPU 0 in MiB, or None if the telemetry is missing, failing or unparsable."""
	lines = _nvidia_smi(["--query-gpu=memory.free"], timeout)
	if not lines or not lines[0].isdigit():
		return None
	return int(lines[0])


def vram_by_pid(timeout=SMI_TIMEOUT_S):
	"""{pid: MiB} of the compute processes on GPU 0 (entries without a figure are left out), or None on failure."""
	lines = _nvidia_smi(["--query-compute-apps=pid,used_memory"], timeout)
	if lines is None:
		return None
	result = {}
	for line in lines:
		parts = [p.strip() for p in line.split(",")]
		if len(parts) == 2 and parts[0].isdigit() and parts[1].isdigit():
			result[int(parts[0])] = result.get(int(parts[0]), 0) + int(parts[1])
	return result


def process_tree(root):
	"""Set of pids of `root` and all its descendants."""
	children = {}
	for name in os.listdir("/proc"):
		if name.isdigit():
			fields = _stat_fields(int(name))
			if fields:
				children.setdefault(int(fields[1]), []).append(int(name))
	tree = set()
	todo = [root]
	while todo:
		pid = todo.pop()
		if pid not in tree:
			tree.add(pid)
			todo.extend(children.get(pid, []))
	return tree


def tree_vram_now_mib(root, timeout=SMI_TIMEOUT_S):
	"""Like tree_vram_mib for checking that memory was given back: a tree nvidia-smi doesn't list uses 0; None only if the
	query fails or lists a process of the tree without a figure."""
	lines = _nvidia_smi(["--query-compute-apps=pid,used_memory"], timeout)
	if lines is None:
		return None
	tree = process_tree(root)
	total = 0
	for line in lines:
		parts = [p.strip() for p in line.split(",")]
		if len(parts) != 2 or not parts[0].isdigit():
			return None
		if int(parts[0]) in tree:
			if not parts[1].isdigit():
				return None
			total += int(parts[1])
	return total


def tree_vram_mib(root, timeout=SMI_TIMEOUT_S):
	"""VRAM in MiB used by the process tree of `root`, or None if nvidia-smi reports no figure for any of it."""
	by_pid = vram_by_pid(timeout)
	if not by_pid:
		return None
	used = [by_pid[pid] for pid in process_tree(root) if pid in by_pid]
	return sum(used) if used else None
