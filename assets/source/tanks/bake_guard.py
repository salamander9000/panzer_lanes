"""Safety around the Cycles part of texture_bake.py, without bpy (tested by tools/texture_bake_lock_test.py):
the GPU lock and memory preflight, out-of-memory detection in Cycles' output, a pass cache that can't be reused half written,
one process per <work>/<id>, and real exit codes (`blender -P` exits 0 on an uncaught exception)."""
import contextlib
import ctypes
import fcntl
import gc
import json
import os
import sys
import time
import traceback

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "..", "tools"))
import gpu_lock  # noqa: E402

EXIT_ERROR = 1
EXIT_PREVIEW_LOCK = 64
EXIT_CACHE_BUSY = 73
EXIT_LOW_MEMORY = 75
EXIT_OOM = 86

# Light tanks peaked at about 1.2 GiB at 2048 px (pz2, gx_al_light5); heavies are not measured, hence the margin.
DEFAULT_MIN_FREE_MIB = int(os.environ.get("PL_GPU_BAKE_MIN_FREE_MIB") or 4096)
DEFAULT_MEM_WAIT_S = 60.0   # the previous job's memory may still be draining
MEM_POLL_S = 2.0
RELEASE_MAX_MIB = 256   # this process may keep that much VRAM (CUDA context) and still give up the lock
RELEASE_WAIT_S = 15.0
MARKER = "INCOMPLETE"


class OutOfMemory(Exception):
	"""Cycles reported that a GPU allocation failed: nothing baked by this run can be trusted."""


def log(*a):
	print("[bake guard]", *a, flush=True)


def die(code, message):
	log("ERROR: %s" % message)
	sys.exit(code)


def run_main(main):
	"""Runs `main` so that any failure gives a nonzero exit code; explicit sys.exit codes pass through."""
	try:
		main()
	except SystemExit:
		raise
	except BaseException as e:
		traceback.print_exc()
		oom = isinstance(e, OutOfMemory) or _is_oom(traceback.format_exc().encode(errors="replace"))
		if oom:
			log("ERROR: the GPU ran out of memory: the bake was stopped, nothing of it may be used")
		sys.stderr.flush()
		sys.exit(EXIT_OOM if oom else EXIT_ERROR)


# ------------------------------------------------------------------------------------------------ one process per work dir

_work_fds = []   # kept open until the process ends


def lock_work(directory):
	"""Claims <work>/<id> for this process, or exits. The fd is not inherited by child processes."""
	fd = gpu_lock.open_lock(os.path.join(directory, "run.lock"))
	try:
		fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
	except BlockingIOError:
		die(EXIT_CACHE_BUSY, "%s is in use by another bake of this tank (use another --work, or wait)" % directory)
	_work_fds.append(fd)


# ------------------------------------------------------------------------------------------------ output scan

def _is_oom(data):
	scanner = gpu_lock.OomScanner()
	scanner.feed(data)
	return scanner.found


def _flush():
	for stream in (sys.stdout, sys.stderr):
		with contextlib.suppress(OSError, ValueError):
			stream.flush()
	ctypes.CDLL(None).fflush(None)   # C stdio buffers of Blender / Cycles


def _write_all(fd, data):
	view = memoryview(data)
	while view:
		view = view[os.write(fd, view):]


@contextlib.contextmanager
def scanned(scratch_dir):
	"""Captures fd 1 and 2 (Cycles writes from C++) into files in `scratch_dir`, replays them when the block ends and raises
	OutOfMemory if they, or the block's exception, report one. Files, not pipes: a reader thread would need the GIL, which
	the bake may hold. If the process dies inside the block the output stays in bake_fd<n>.tmp."""
	paths = [os.path.join(scratch_dir, "bake_fd%d.tmp" % fd) for fd in (1, 2)]
	files = [open(p, "w+b") for p in paths]
	saved = [os.dup(1), os.dup(2)]

	def restore():
		_flush()
		found = False
		for fd, old, f, path in zip((1, 2), saved, files, paths):
			os.dup2(old, fd)
			os.close(old)
			scanner = gpu_lock.OomScanner()
			f.seek(0)
			while chunk := f.read(1 << 16):
				scanner.feed(chunk)
				with contextlib.suppress(OSError):   # a closed reader must not stop the bake
					_write_all(fd, chunk)
			found = found or scanner.found
			f.close()
			os.remove(path)
		return found

	try:
		_flush()
		for fd, f in zip((1, 2), files):
			os.dup2(f.fileno(), fd)
		yield
	except BaseException as e:
		if restore() or _is_oom(str(e).encode(errors="replace")):
			raise OutOfMemory("out of GPU memory") from e
		raise
	if restore():
		raise OutOfMemory("out of GPU memory")


# ------------------------------------------------------------------------------------------------ GPU lock

class GpuLock:
	"""The exclusive GPU lock around the Cycles work only."""

	def __init__(self):
		self.fd = -1   # -1: not ours to release (not taken, or an ancestor holds it)

	def acquire(self, min_free_mib, mem_wait_s):
		"""Takes the lock and waits for enough free VRAM; exits 64 under a shared lock, 75 if memory stays low."""
		held = gpu_lock.held_by_ancestor()
		if held == "READ":
			die(EXIT_PREVIEW_LOCK, "the GPU lock is held shared by a parent (tools/gpu_preview.sh): a bake is not a preview, run it outside")
		if held == "WRITE":
			log("the GPU lock is already held by a parent (flock): not locking again")
		else:
			self.fd = gpu_lock.open_lock(gpu_lock.lock_path())
			log("waiting for the GPU lock")
			fcntl.flock(self.fd, fcntl.LOCK_EX)
			log("GPU lock taken")
		deadline = time.monotonic() + mem_wait_s
		while True:
			free = gpu_lock.free_vram_mib()
			if free is None:
				log("warning: free GPU memory is unknown (nvidia-smi): going on, the lock is exclusive")
				return
			if free >= min_free_mib:
				return
			if time.monotonic() >= deadline:
				self.release()
				die(EXIT_LOW_MEMORY, "not enough free GPU memory: %d MiB free, %d MiB needed (waited %.0f s); nothing was baked" % (
						free, min_free_mib, mem_wait_s))
			time.sleep(max(0.0, min(MEM_POLL_S, deadline - time.monotonic())))

	def release(self):
		if self.fd >= 0:
			os.close(self.fd)
			self.fd = -1

	def release_when_idle(self, free_scene):
		"""Frees Cycles' device (`free_scene`), then releases once this process tree holds almost no VRAM; otherwise the
		lock stays until the process exits."""
		if self.fd < 0:
			return
		try:
			free_scene()
		except Exception as e:
			log("could not reset the Cycles device: %s" % e)
		gc.collect()
		deadline = time.monotonic() + RELEASE_WAIT_S
		while True:
			used = gpu_lock.tree_vram_now_mib(os.getpid())
			if used is not None and used <= RELEASE_MAX_MIB:
				self.release()
				log("GPU lock released (%d MiB still held by this process)" % used)
				return
			if time.monotonic() >= deadline:
				break
			time.sleep(1.0)
		log("keeping the GPU lock until exit: %s" % ("VRAM use can't be measured" if used is None else "%d MiB still in use" % used))


# ------------------------------------------------------------------------------------------------ pass cache

def _fsync(path):
	fd = os.open(path, os.O_RDONLY)
	try:
		os.fsync(fd)
	finally:
		os.close(fd)


class PassCache:
	"""<work>/<id>/bake_<size>/: the passes are only reusable while there is no INCOMPLETE marker."""

	def __init__(self, directory):
		self.dir = directory
		self.marker = os.path.join(directory, MARKER)

	def path(self, name):
		return os.path.join(self.dir, name + ".npy")

	def tmp_path(self, name):
		return os.path.join(self.dir, name + ".tmp.npy")

	def unusable(self, names):
		"""Why the cached passes can't be reused, or None."""
		if os.path.exists(self.marker):
			return "%s marker: an earlier bake did not finish" % MARKER
		missing = [n for n in names if not os.path.exists(self.path(n))]
		return "missing passes: %s" % ", ".join(missing) if missing else None

	def begin(self):
		"""Call before the first pass: drops leftovers and puts the marker on disk."""
		os.makedirs(self.dir, exist_ok=True)
		for name in os.listdir(self.dir):
			if name.endswith((".tmp", ".tmp.npy")):
				os.remove(os.path.join(self.dir, name))
		with open(self.marker, "w") as f:
			f.write("bake in progress or failed: these passes must not be reused\n")
			f.flush()
			os.fsync(f.fileno())
		_fsync(self.dir)

	def write_info(self, info):
		path = os.path.join(self.dir, "info.json")
		with open(path + ".tmp", "w") as f:
			json.dump(info, f, indent=1)
			f.flush()
			os.fsync(f.fileno())
		os.replace(path + ".tmp", path)

	def commit(self, names, info):
		"""All passes are in their temp files and clean: publish them, then remove the marker (last)."""
		for name in names:
			_fsync(self.tmp_path(name))
		for name in names:
			os.replace(self.tmp_path(name), self.path(name))
		if info is not None:
			self.write_info(info)
		_fsync(self.dir)
		os.remove(self.marker)
		_fsync(self.dir)


def passes(directory, names, info, reuse, load, bake, lock_gpu, free_scene, min_free_mib, mem_wait_s):
	"""The passes of one bake: from the cache (`reuse`, and it is complete) or from `bake(cache)`, which saves every pass to
	cache.tmp_path(name) and returns them. `lock_gpu` holds the GPU lock around the baking only."""
	cache = PassCache(directory)
	if reuse:
		why = cache.unusable(names)
		if why is None:
			result = {n: load(cache.path(n)) for n in names}
			log("reused cached passes", directory)
			cache.write_info(info)
			return result
		log("--reuse-bake ignored, baking fully: %s" % why)
	gpu = GpuLock()
	if lock_gpu:
		gpu.acquire(min_free_mib, mem_wait_s)
	cache.begin()
	result = bake(cache)
	cache.commit(names, info)
	gpu.release_when_idle(free_scene)
	return result
