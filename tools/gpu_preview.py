#!/usr/bin/env python3
"""Runs a lightweight GPU preview next to at most one other, while exclusive `flock` jobs still exclude both.

Lock order: preview queue (FIFO among previews) -> one of two slots -> shared main lock -> short admit mutex (VRAM check).
The command runs as a child that inherits the slot and main lock fds (as with flock(1)); its output is passed through and scanned
for GPU out-of-memory messages, because Blender can print one and still exit 0."""
import argparse
import contextlib
import fcntl
import json
import os
import select
import signal
import subprocess
import sys
import termios
import threading
import time

import gpu_lock

SLOTS = 2
DEFAULT_RESERVE_MIB = 2048
DEFAULT_MIN_FREE_MIB = 4096
SLOT_POLL_S = 0.2
WRITER_POLL_S = 0.5
MEMORY_POLL_S = 2.0
DEFAULT_MEM_WAIT_S = 120.0
DRAIN_S = 0.5   # how long output is still read after the command ended while a grandchild keeps a pipe open
FORWARDED_SIGNALS = (signal.SIGINT, signal.SIGTERM, signal.SIGHUP)
EXIT_USAGE = 64
EXIT_LOW_MEMORY = 75
EXIT_OOM = 86
EXIT_NOT_EXECUTABLE = 126
EXIT_NOT_FOUND = 127

HELP = """Run a lightweight GPU preview; at most %d run at the same time.
Example: tools/gpu_preview.sh -- nice -n 10 blender -b ...

For lightweight previews only: bakes and heavy or high-VRAM renders keep the exclusive
`flock /tmp/opencode/pl-bake.lock`. Keep CPU-only preparation and post-processing outside of this wrapper.
Two previews may run at once, so they must not write to the same output files.
A preview only starts if enough VRAM is free (more for the second one).

Exit codes: the command's own; 128+n if signal n killed it; %d usage; %d not enough free VRAM
(nothing was run); %d the output reported a GPU out-of-memory error although the command exited 0
(its output files are suspect: don't use them); %d command not executable; %d command not found.""" % (
		SLOTS, EXIT_USAGE, EXIT_LOW_MEMORY, EXIT_OOM, EXIT_NOT_EXECUTABLE, EXIT_NOT_FOUND)


class NoProcLocks(Exception):
	"""/proc/locks can't be read, so waiting exclusive jobs can't be seen."""


class LowMemory(Exception):
	"""Not enough free VRAM and no running preview to wait for."""

	def __init__(self, free, needed, waited):
		super().__init__("not enough free GPU memory: %d MiB free, %d MiB needed (waited %.0f s); nothing was run" % (free, needed, waited))


class Parser(argparse.ArgumentParser):
	def error(self, message):
		self.print_usage(sys.stderr)
		say("error: %s" % message)
		sys.exit(EXIT_USAGE)


def say(message):
	with contextlib.suppress(OSError):   # a closed reader must not stop the job
		print("[gpu_preview] %s" % message, file=sys.stderr, flush=True)


def parse_args(argv):
	parser = Parser(prog="tools/gpu_preview.sh", usage="%(prog)s [options] -- command [args...]", description=HELP,
			formatter_class=argparse.RawDescriptionHelpFormatter, allow_abbrev=False)
	env = os.environ
	parser.add_argument("--reserve-mib", type=int, default=env.get("PL_GPU_PREVIEW_RESERVE_MIB") or DEFAULT_RESERVE_MIB,
			help="VRAM this preview is expected to use (default %d, env PL_GPU_PREVIEW_RESERVE_MIB)" % DEFAULT_RESERVE_MIB)
	parser.add_argument("--min-free-mib", type=int, default=env.get("PL_GPU_PREVIEW_MIN_FREE_MIB") or DEFAULT_MIN_FREE_MIB,
			help="free VRAM needed to start as the second preview (default %d, env PL_GPU_PREVIEW_MIN_FREE_MIB)" % DEFAULT_MIN_FREE_MIB)
	parser.add_argument("--mem-wait", type=float, default=env.get("PL_GPU_PREVIEW_MEM_WAIT") or DEFAULT_MEM_WAIT_S,
			help="seconds to wait for free VRAM when no other preview runs, then exit %d (default %d, env PL_GPU_PREVIEW_MEM_WAIT)" % (
					EXIT_LOW_MEMORY, DEFAULT_MEM_WAIT_S))
	parser.add_argument("--serial", action="store_true", default=env.get("PL_GPU_PREVIEW_SERIAL") == "1",
			help="take the exclusive lock instead of a preview slot (env PL_GPU_PREVIEW_SERIAL=1)")
	split = argv.index("--") if "--" in argv else len(argv)
	args = parser.parse_args(argv[:split])
	args.command = argv[split + 1:]
	if not args.command:
		parser.error("no command: put it after `--`")
	if args.reserve_mib < 0 or args.min_free_mib < 0 or not args.mem_wait >= 0:
		parser.error("MiB and second values must not be negative")
	return args


def try_lock(fd, mode):
	try:
		fcntl.flock(fd, mode | fcntl.LOCK_NB)
		return True
	except BlockingIOError:
		return False


def check_alone(reserve_mib):
	"""(may start, free MiB) for a job that has the GPU to itself; unknown telemetry lets it run."""
	free = gpu_lock.free_vram_mib()
	if free is None:
		say("warning: free GPU memory is unknown (nvidia-smi): running alone anyway")
	return free is None or free >= reserve_mib, free


class Preview:
	"""State of one preview waiting for its turn."""

	def __init__(self, path, reserve_mib, min_free_mib, mem_wait_s):
		self.path = path
		self.reserve_mib = reserve_mib
		self.min_free_mib = min_free_mib
		self.mem_wait_s = mem_wait_s
		self.low_waited_s = 0.0
		self.free_mib = 0
		self.main_fd = gpu_lock.open_lock(path)
		self.admit_fd = gpu_lock.open_lock(path + ".preview-admit")
		self.slot = -1
		self.slot_fd = -1
		self.queued_at = 0.0
		self.second = False
		self.said = set()

	def say_once(self, message, key=None):
		"""Prints a message unless it (or its `key`, for messages with changing figures) was printed before."""
		key = key or message
		if key not in self.said:
			self.said.add(key)
			say(message)

	def close(self):
		"""Drops every lock (used when falling back to the exclusive one)."""
		for fd in (self.slot_fd, self.admit_fd, self.main_fd):
			if fd >= 0:
				os.close(fd)

	@contextlib.contextmanager
	def admit_mutex(self):
		fcntl.flock(self.admit_fd, fcntl.LOCK_EX)
		try:
			yield
		finally:
			fcntl.flock(self.admit_fd, fcntl.LOCK_UN)

	def write_record(self, state):
		"""Writes this slot's record (call under the admit mutex)."""
		record = {"pid": os.getpid(), "start_time": gpu_lock.proc_start_time(os.getpid()), "state": state,
				"reserve_mib": self.reserve_mib, "queued_at": self.queued_at}
		os.ftruncate(self.slot_fd, 0)
		os.pwrite(self.slot_fd, json.dumps(record).encode(), 0)

	def take_slot(self):
		queue_fd = gpu_lock.open_lock(self.path + ".preview-queue")
		fcntl.flock(queue_fd, fcntl.LOCK_EX)
		self.queued_at = time.monotonic()
		fds = [gpu_lock.open_lock("%s.preview-slot%d" % (self.path, i)) for i in range(SLOTS)]
		while self.slot < 0:
			for i, fd in enumerate(fds):
				if try_lock(fd, fcntl.LOCK_EX):
					self.slot, self.slot_fd = i, fd
					break
			else:
				self.say_once("waiting for a slot (%d previews are ahead)" % SLOTS)
				time.sleep(SLOT_POLL_S)
		for i, fd in enumerate(fds):
			if i != self.slot:
				os.close(fd)
		with self.admit_mutex():
			self.write_record("waiting")
		os.close(queue_fd)

	def acquire_shared(self):
		"""Takes the shared main lock without overtaking a waiting exclusive job.

		The kernel grants a new shared lock while another one is held, even with writers queued, so don't ask then."""
		while True:
			locks = gpu_lock.proc_locks(self.path)
			if locks is None:
				raise NoProcLocks()
			read_held = any(mode == "READ" and not waiter for mode, _, waiter in locks)
			writer_waits = any(mode == "WRITE" and waiter for mode, _, waiter in locks)
			if not (read_held and writer_waits):
				break
			self.say_once("waiting for the exclusive job")
			time.sleep(WRITER_POLL_S)
		if not try_lock(self.main_fd, fcntl.LOCK_SH):
			self.say_once("waiting for the exclusive job")
			fcntl.flock(self.main_fd, fcntl.LOCK_SH)

	def other_record(self):
		"""Record of the other slot if its lock is really held, else None."""
		for i in range(SLOTS):
			if i == self.slot:
				continue
			fd = gpu_lock.open_lock("%s.preview-slot%d" % (self.path, i))
			try:
				if try_lock(fd, fcntl.LOCK_SH):
					continue   # nobody holds it: whatever is written there is stale
				record = json.loads(os.pread(fd, 4096, 0))
				if isinstance(record, dict):
					return record
			except ValueError:
				pass
			finally:
				os.close(fd)
		return None

	def may_start(self):
		"""The admission decision (call under the admit mutex): "start", "other" (wait for the other preview) or
		"low" (too little memory with no preview running). Sets `second` and `free_mib`."""
		self.second = False
		other = self.other_record()
		# Somebody who queued earlier and waits for memory is not overtaken, or it could wait forever.
		if other is not None and other.get("state") == "memory" and other.get("queued_at", 0.0) < self.queued_at:
			return "other"
		if other is None or other.get("state") != "admitted":
			ok, self.free_mib = check_alone(self.reserve_mib)
			return "start" if ok else "low"
		self.second = True
		reserve = other.get("reserve_mib", self.reserve_mib)
		used = None
		pid = other.get("pid")
		if pid and gpu_lock.proc_start_time(pid) == other.get("start_time"):
			used = gpu_lock.tree_vram_mib(pid)   # read before the free figure: errs towards waiting
		outstanding = max(0, reserve - (used or 0))
		free = gpu_lock.free_vram_mib()
		ok = free is not None and free - outstanding >= max(self.min_free_mib, self.reserve_mib)
		return "start" if ok else "other"

	def check_patience(self, verdict):
		"""Raises LowMemory once the time waited with too little memory and no preview running is used up."""
		if verdict == "other":
			self.low_waited_s = 0.0
			self.say_once("waiting for memory (the other preview is running)")
		elif self.low_waited_s >= self.mem_wait_s:
			raise LowMemory(self.free_mib, self.reserve_mib, self.low_waited_s)
		else:
			self.say_once("waiting for memory (%d MiB free, %d MiB needed, at most %.0f s)" % (self.free_mib, self.reserve_mib, self.mem_wait_s), "low")

	def wait_for_turn(self):
		"""Returns holding a slot and the shared lock, admitted."""
		self.take_slot()
		while True:
			self.acquire_shared()
			with self.admit_mutex():
				verdict = self.may_start()
				self.write_record("admitted" if verdict == "start" else "memory")
			if verdict == "start":
				return
			fcntl.flock(self.main_fd, fcntl.LOCK_UN)
			while verdict != "start":
				self.check_patience(verdict)
				before = time.monotonic()
				time.sleep(MEMORY_POLL_S if verdict == "other" else min(MEMORY_POLL_S, max(0.1, self.mem_wait_s - self.low_waited_s)))
				if any(mode == "WRITE" and not waiter for mode, _, waiter in gpu_lock.proc_locks(self.path) or []):
					break   # an exclusive job runs: queue for the lock, that time doesn't count
				with self.admit_mutex():
					verdict = self.may_start()
				if verdict == "low":
					self.low_waited_s += time.monotonic() - before


def acquire_exclusive(path, reserve_mib, mem_wait_s):
	"""Takes the exclusive main lock once there is enough free memory; the lock is dropped while waiting for memory."""
	fd = gpu_lock.open_lock(path)
	waited = 0.0
	said = set()
	while True:
		if not try_lock(fd, fcntl.LOCK_EX):
			if "lock" not in said:
				say("waiting for the exclusive lock")
				said.add("lock")
			fcntl.flock(fd, fcntl.LOCK_EX)
		before = time.monotonic()
		ok, free = check_alone(reserve_mib)
		if ok:
			return fd
		fcntl.flock(fd, fcntl.LOCK_UN)
		if waited >= mem_wait_s:
			raise LowMemory(free, reserve_mib, waited)
		if "memory" not in said:
			say("waiting for memory (%d MiB free, %d MiB needed, at most %.0f s)" % (free, reserve_mib, mem_wait_s))
			said.add("memory")
		time.sleep(min(MEMORY_POLL_S, max(0.1, mem_wait_s - waited)))
		waited += time.monotonic() - before


def forward(source, target, scanner, ended):
	"""Copies pipe `source` to fd `target` until EOF, or shortly after `ended` if somebody else keeps the pipe open."""
	pending = None   # bytes in the pipe when the command ended: those are always delivered
	since = 0.0
	read_after = 0
	while True:
		if pending is None and ended.is_set():
			pending = int.from_bytes(fcntl.ioctl(source, termios.FIONREAD, bytes(4)), sys.byteorder)
			since = time.monotonic()
		if select.select([source], [], [], 0.05)[0]:
			data = os.read(source, 65536)
			if not data:
				return
			if pending is not None:
				read_after += len(data)
			scanner.feed(data)
			view = memoryview(data)
			while view and target >= 0:
				try:
					view = view[os.write(target, view):]
				except BlockingIOError:
					select.select([], [target], [])
				except OSError:
					target = -1   # our reader went away: keep draining, so the command can't block
		if pending is not None and read_after >= pending and time.monotonic() - since >= DRAIN_S:
			return


def run(command):
	"""Runs the command as a child that inherits the lock fds, and returns the wrapper's exit code."""
	child = None
	early = []

	def relay(signum, _frame):
		if child is None:
			early.append(signum)
			return
		with contextlib.suppress(ProcessLookupError):
			os.killpg(child.pid, signum)
		if child.returncode is not None:
			os._exit(128 + signum)   # the command is gone and our reader is stuck or a grandchild lingers

	for signum in FORWARDED_SIGNALS:
		if signal.getsignal(signum) != signal.SIG_IGN:
			signal.signal(signum, relay)
	try:
		# Own session: a terminal Ctrl-C reaches only us and is passed on once. close_fds=False keeps the lock fds (and
		# any the caller handed to us, e.g. from flock(1)); everything Python opened itself is non-inheritable.
		child = subprocess.Popen(command, stdout=subprocess.PIPE, stderr=subprocess.PIPE, close_fds=False, start_new_session=True)
	except (FileNotFoundError, NotADirectoryError) as e:
		say("%s: %s" % (command[0], e.strerror))
		return EXIT_NOT_FOUND
	except OSError as e:
		say("%s: %s" % (command[0], e.strerror))
		return EXIT_NOT_EXECUTABLE
	for signum in early:
		relay(signum, None)
	ended = threading.Event()
	scanners = [gpu_lock.OomScanner(), gpu_lock.OomScanner()]
	threads = [threading.Thread(target=forward, args=(pipe.fileno(), target, scanner, ended), daemon=True)
			for pipe, target, scanner in zip((child.stdout, child.stderr), (1, 2), scanners)]
	# The readers must not take signals, or the main thread would not wake from its wait.
	signal.pthread_sigmask(signal.SIG_BLOCK, FORWARDED_SIGNALS)
	for thread in threads:
		thread.start()
	signal.pthread_sigmask(signal.SIG_UNBLOCK, FORWARDED_SIGNALS)
	code = child.wait()
	ended.set()
	for thread in threads:
		thread.join()
	if code < 0:
		code = 128 - code
	if any(scanner.found for scanner in scanners):
		say("ERROR: the command reported that the GPU ran out of memory: its output files are suspect and must not be used")
		code = code or EXIT_OOM
	return code


def main(argv):
	# Python turns SIGINT into an exception; while waiting it should just end the process.
	if signal.getsignal(signal.SIGINT) is signal.default_int_handler:
		signal.signal(signal.SIGINT, signal.SIG_DFL)
	args = parse_args(argv)
	try:
		lock_and_start(args)
	except LowMemory as e:
		say(str(e))
		return EXIT_LOW_MEMORY
	return run(args.command)


def lock_and_start(args):
	"""Returns once this process may start the command, holding the needed locks (inheritable)."""
	path = gpu_lock.lock_path()
	held = gpu_lock.held_by_ancestor(path)
	if held:
		say("the GPU lock is already held by a parent process (%s): running directly" % held)
		ok, free = check_alone(args.reserve_mib)
		if not ok:   # waiting here could deadlock with the parent's lock
			raise LowMemory(free, args.reserve_mib, 0)
		return
	started = time.monotonic()
	serial = args.serial
	if not serial and gpu_lock.proc_locks("/proc/self/stat") is None:
		say("/proc/locks is unreadable: running serially")
		serial = True
	if not serial:
		preview = Preview(path, args.reserve_mib, args.min_free_mib, args.mem_wait)
		try:
			preview.wait_for_turn()
		except NoProcLocks:
			say("/proc/locks is unreadable: running serially")
			preview.close()
			serial = True
		else:
			os.close(preview.admit_fd)
			os.set_inheritable(preview.slot_fd, True)
			os.set_inheritable(preview.main_fd, True)
			say("start: slot %d, %s, waited %.0f s" % (preview.slot, "second" if preview.second else "alone", time.monotonic() - started))
	if serial:
		os.set_inheritable(acquire_exclusive(path, args.reserve_mib, args.mem_wait), True)
		say("start: exclusive, waited %.0f s" % (time.monotonic() - started))


if __name__ == "__main__":
	sys.exit(main(sys.argv[1:]))
