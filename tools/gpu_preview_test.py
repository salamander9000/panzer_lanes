#!/usr/bin/env python3
"""Tests of tools/gpu_preview.py and tools/gpu_lock.py (run: python3 tools/gpu_preview_test.py). Uses a lock file in a temp dir
(PL_GPU_LOCK) and a fake nvidia-smi (PL_NVIDIA_SMI): never the real GPU lock or GPU."""
import json
import os
import shutil
import signal
import subprocess
import sys
import tempfile
import time
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import gpu_lock  # noqa: E402

WRAPPER = os.path.join(HERE, "gpu_preview.sh")
TIMEOUT_S = 30.0
# `test.py &` in a script starts with SIGINT ignored and children inherit that; a handler here gives them the default again.
signal.signal(signal.SIGINT, signal.default_int_handler)
SETTLE_S = 1.0   # longer than the slot and writer polls: "has not started" means something after this
MEMORY_SETTLE_S = 2.5   # longer than the memory poll

FAKE_SMI = """#!/bin/sh
dir=$(dirname "$0")
case "$(cat "$dir/mode")" in
	fail) echo 9000; exit 9 ;;
	garbage) echo "Unable to determine the device handle"; exit 0 ;;
	hang) exec sleep 60 ;;
esac
case "$*" in
	*memory.free*) cat "$dir/free" ;;
	*compute-apps*) cat "$dir/apps" ;;
esac
"""

# The command under test: logs that it runs, then waits until the test releases it.
JOB = 'echo "$1 $$" >> "$2/log"; : > "$2/$1.started"; while [ ! -e "$2/$1.release" ]; do sleep 0.05; done; echo "$1 done" >> "$2/log"'

# Real Cycles lines from a run that ran out of memory, and lines that healthy runs print.
OOM_LINES = [
	b"03:07.748  cycles           | ERROR System is out of GPU memory\n",
	b"00:01.901  cycles           | ERROR Out of memory in CUDA queue enqueue (integrator_shade_surface)\n",
	b"CUDA_ERROR_OUT_OF_MEMORY\n",
	b"OPTIX_ERROR_DEVICE_OUT_OF_MEMORY\n",
	b"OptiX error: out of memory in optixAccelBuild\n",
	b"System is out of GPU and shared host memory\n",
]
HEALTHY_LINES = [
	b"UR adapter initialization failed: 43 (UR_RESULT_ERROR_UNSUPPORTED_VERSION)\n",
	b"Refer to the Cycles GPU rendering documentation for possible solutions:\n",
	b"Fra:1 Mem: 900M, Peak 1200M | Rendering 1 / 64 samples\n",
]


class GpuPreviewTest(unittest.TestCase):
	def setUp(self):
		tmp = tempfile.TemporaryDirectory()
		self.addCleanup(tmp.cleanup)
		self.dir = tmp.name
		self.lock = os.path.join(self.dir, "gpu.lock")
		self.lock_free_suffixes = ("", ".preview-queue", ".preview-slot0", ".preview-slot1", ".preview-admit")
		smi = os.path.join(self.dir, "nvidia-smi")
		self.write("nvidia-smi", FAKE_SMI)
		os.chmod(smi, 0o755)
		self.telemetry(free=10000, apps="", mode="ok")
		self.env = {k: v for k, v in os.environ.items() if not k.startswith("PL_GPU")}
		self.env.update(PL_GPU_LOCK=self.lock, PL_NVIDIA_SMI=smi)
		self.procs = []
		self.addCleanup(self.kill_all)

	def kill_all(self):
		"""Kills what the test started, found by its private PL_GPU_LOCK (commands have their own sessions)."""
		mark = ("PL_GPU_LOCK=%s\0" % self.lock).encode()
		for name in os.listdir("/proc"):
			if not name.isdigit() or int(name) == os.getpid():
				continue
			try:
				with open("/proc/%s/environ" % name, "rb") as f:
					if mark in f.read():
						os.kill(int(name), signal.SIGKILL)
			except OSError:
				pass
		for p in self.procs:
			p.wait(TIMEOUT_S)

	def path(self, name):
		return os.path.join(self.dir, name)

	def write(self, name, text):
		with open(self.path(name + ".tmp"), "w") as f:
			f.write(text)
		os.replace(self.path(name + ".tmp"), self.path(name))   # atomic: the fake nvidia-smi may be reading it

	def read(self, name):
		try:
			with open(self.path(name)) as f:
				return f.read()
		except FileNotFoundError:
			return ""

	def telemetry(self, free=None, apps=None, mode=None):
		for name, value in (("free", free), ("apps", apps), ("mode", mode)):
			if value is not None:
				self.write(name, "%s\n" % value)

	def spawn(self, name, argv):
		with open(self.path(name + ".err"), "w") as err:
			p = subprocess.Popen(argv, env=self.env, stderr=err, start_new_session=True)
		self.procs.append(p)
		return p

	def job(self, name):
		return ["sh", "-c", JOB, "job", name, self.dir]

	def preview(self, name, *options):
		return self.spawn(name, [WRAPPER, *options, "--", *self.job(name)])

	def writer(self, name):
		return self.spawn(name, ["flock", self.lock, *self.job(name)])

	def wait_until(self, condition, what):
		end = time.monotonic() + TIMEOUT_S
		while not condition():
			self.assertLess(time.monotonic(), end, "timeout: %s\n%s" % (what, self.errors()))
			time.sleep(0.02)

	def errors(self):
		return "".join("%s: %s" % (f, self.read(f)) for f in sorted(os.listdir(self.dir)) if f.endswith(".err"))

	def started(self, name):
		return os.path.exists(self.path(name + ".started"))

	def wait_started(self, name):
		self.wait_until(lambda: self.started(name), "%s to start" % name)

	def wait_message(self, name, text):
		self.wait_until(lambda: text in self.read(name + ".err"), "%s to say %r" % (name, text))

	def assert_stays_waiting(self, name, settle=SETTLE_S):
		time.sleep(settle)
		self.assertFalse(self.started(name), "%s must not run yet\n%s" % (name, self.errors()))

	def finish(self, name, proc):
		self.write(name + ".release", "")
		self.assertEqual(proc.wait(TIMEOUT_S), 0, self.errors())

	def assert_all_free(self):
		for suffix in self.lock_free_suffixes:
			self.assertEqual(subprocess.run(["flock", "-n", self.lock + suffix, "true"]).returncode, 0, "still locked: " + suffix)

	def holders(self):
		return [pid for _, pid, waiter in gpu_lock.proc_locks(self.lock) if not waiter]

	def writer_queued(self):
		return any(mode == "WRITE" and waiter for mode, _, waiter in gpu_lock.proc_locks(self.lock))

	def test_two_in_parallel_third_waits(self):
		a = self.preview("a")
		self.wait_started("a")
		b = self.preview("b")
		self.wait_started("b")
		self.assertIn("second", self.read("b.err"))
		c = self.preview("c")
		self.wait_message("c", "waiting for a slot")
		self.assert_stays_waiting("c")
		self.assertNotIn(c.pid, self.holders())
		self.finish("a", a)
		self.wait_started("c")
		self.finish("b", b)
		self.finish("c", c)
		self.assertEqual(self.read("log").count("c "), 2, "runs exactly once")
		self.assert_all_free()

	def test_flock_excludes_preview(self):
		w = self.writer("w")
		self.wait_started("w")
		p = self.preview("p")
		self.wait_message("p", "waiting for the exclusive job")
		self.assert_stays_waiting("p")
		self.finish("w", w)
		self.wait_started("p")
		self.finish("p", p)

	def test_preview_excludes_flock(self):
		p = self.preview("p")
		self.wait_started("p")
		w = self.writer("w")
		self.wait_until(self.writer_queued, "writer to queue")
		self.assertFalse(self.started("w"))
		self.finish("p", p)
		self.wait_started("w")
		self.finish("w", w)

	def test_queued_writer_is_not_overtaken(self):
		a = self.preview("a")
		self.wait_started("a")
		w = self.writer("w")
		self.wait_until(self.writer_queued, "writer to queue")
		b = self.preview("b")
		self.wait_message("b", "waiting for the exclusive job")
		self.assert_stays_waiting("b")
		self.finish("a", a)
		self.wait_started("w")
		self.assert_stays_waiting("b")
		self.finish("w", w)
		self.wait_started("b")
		self.finish("b", b)

	def serialised_case(self):
		a = self.preview("a")
		self.wait_started("a")
		b = self.preview("b")
		self.wait_message("b", "waiting for memory")
		self.assert_stays_waiting("b", MEMORY_SETTLE_S)
		self.assertNotIn(b.pid, self.holders(), "no shared lock while waiting for memory")
		self.finish("a", a)
		self.wait_started("b")
		self.finish("b", b)
		self.assert_all_free()

	def test_low_memory_serialises(self):
		self.telemetry(free=3000)
		self.serialised_case()

	def test_exactly_enough_memory_runs_in_parallel(self):
		self.telemetry(free=4096 + 2048)
		a = self.preview("a")
		self.wait_started("a")
		b = self.preview("b")
		self.wait_started("b")
		self.finish("a", a)
		self.finish("b", b)

	def test_failing_telemetry_serialises(self):
		self.telemetry(mode="fail")
		self.serialised_case()

	def test_garbage_telemetry_serialises(self):
		self.telemetry(mode="garbage")
		self.serialised_case()

	def test_hanging_telemetry_serialises(self):
		self.telemetry(mode="hang")
		self.serialised_case()

	def test_missing_telemetry_serialises(self):
		self.env["PL_NVIDIA_SMI"] = self.path("no-such-nvidia-smi")
		self.serialised_case()

	def simultaneous(self, free):
		self.telemetry(free=free)
		procs = {"a": self.preview("a"), "b": self.preview("b")}
		self.wait_until(lambda: self.started("a") or self.started("b"), "one to start")
		first = "a" if self.started("a") else "b"
		return procs, first, "b" if first == "a" else "a"

	def test_simultaneous_start_counts_reservation(self):
		procs, first, other = self.simultaneous(5000)
		self.wait_message(other, "waiting for memory")
		self.assert_stays_waiting(other, MEMORY_SETTLE_S)
		self.finish(first, procs[first])
		self.wait_started(other)
		self.finish(other, procs[other])

	def test_simultaneous_start_with_room_for_both(self):
		procs, first, other = self.simultaneous(7000)
		self.wait_started(other)
		self.finish(first, procs[first])
		self.finish(other, procs[other])

	def test_measured_use_reduces_the_reservation(self):
		self.telemetry(free=5000)
		a = self.preview("a")
		self.wait_started("a")
		self.telemetry(apps="%d, 1500\n%d, [N/A]" % (a.pid, os.getpid()))
		b = self.preview("b")
		self.wait_started("b")
		self.finish("a", a)
		self.finish("b", b)

	def test_memory_waiter_is_not_overtaken(self):
		self.telemetry(free=3000)
		a = self.preview("a")
		self.wait_started("a")
		b = self.preview("b")
		self.wait_message("b", "waiting for memory")
		c = self.preview("c")
		self.wait_message("c", "waiting for a slot")
		self.finish("a", a)
		self.wait_started("b")
		self.assertFalse(self.started("c"))
		self.finish("b", b)
		self.wait_started("c")
		self.finish("c", c)

	def test_stale_record_is_ignored(self):
		self.telemetry(free=3000)
		dead = subprocess.Popen(["true"])
		dead.wait()
		for i in (0, 1):
			self.write("gpu.lock.preview-slot%d" % i,
					json.dumps({"pid": dead.pid, "start_time": 1, "state": "admitted", "reserve_mib": 9999}))
		a = self.preview("a")
		self.wait_started("a")
		self.assertIn("alone", self.read("a.err"))
		self.finish("a", a)

	def test_sigkill_of_wrapper_keeps_exclusion_until_child_ends(self):
		p = self.preview("p")
		self.wait_started("p")
		p.kill()
		self.assertEqual(p.wait(TIMEOUT_S), -signal.SIGKILL)
		self.assertNotEqual(subprocess.run(["flock", "-n", self.lock, "true"]).returncode, 0)
		self.assertNotEqual(subprocess.run(["flock", "-n", self.lock + ".preview-slot0", "true"]).returncode, 0)
		os.kill(int(self.read("log").split()[1]), signal.SIGKILL)
		self.wait_until(lambda: not self.holders(), "locks to be freed")
		self.wait_until(lambda: subprocess.run(["flock", "-n", self.lock + ".preview-slot0", "true"]).returncode == 0, "slot to be freed")
		self.assert_all_free()

	def test_signals(self):
		for sig in (signal.SIGINT, signal.SIGTERM, signal.SIGHUP):
			w = self.writer("w")
			self.wait_started("w")
			p = self.preview("p")
			self.wait_message("p", "waiting for the exclusive job")
			p.send_signal(sig)
			self.assertEqual(p.wait(TIMEOUT_S), -sig)
			self.assertNotIn("Traceback", self.read("p.err"))
			self.finish("w", w)
			os.remove(self.path("w.started"))
			os.remove(self.path("w.release"))
			self.assert_all_free()
		self.assertFalse(self.started("p"))

	def test_signal_reaches_the_running_command(self):
		p = self.preview("p")
		self.wait_started("p")
		p.send_signal(signal.SIGTERM)
		self.assertEqual(p.wait(TIMEOUT_S), 128 + signal.SIGTERM)
		self.assertNotIn("Traceback", self.read("p.err"))
		self.wait_until(lambda: not self.holders(), "the command's last child to end")
		self.assert_all_free()

	def test_signal_is_forwarded_once(self):
		for sig, name in ((signal.SIGINT, "INT"), (signal.SIGHUP, "HUP")):
			script = 'trap \'echo got >> "$1/%s.got"; stop=1\' %s; : > "$1/%s.started"; while [ -z "$stop" ]; do sleep 0.05; done; sleep 0.3; exit 5' % (name, name, name)
			p = self.spawn(name, [WRAPPER, "--", "sh", "-c", script, "sh", self.dir])
			self.wait_started(name)
			p.send_signal(sig)
			self.assertEqual(p.wait(TIMEOUT_S), 5, self.errors())
			self.assertEqual(self.read(name + ".got"), "got\n")

	def run_wrapper(self, *args):
		return subprocess.run([WRAPPER, *args], env=self.env, capture_output=True, text=True, timeout=TIMEOUT_S)

	def test_exit_codes(self):
		self.assertEqual(self.run_wrapper("--", "true").returncode, 0)
		self.assertEqual(self.run_wrapper("--", "sh", "-c", "exit 7").returncode, 7)
		self.assertEqual(self.run_wrapper("--", "no-such-command-xyz").returncode, 127)
		self.assertEqual(self.run_wrapper("--", self.path("free")).returncode, 126)
		self.assertEqual(self.run_wrapper().returncode, 64)
		self.assertEqual(self.run_wrapper("--").returncode, 64)
		self.assertEqual(self.run_wrapper("--bogus", "--", "true").returncode, 64)
		self.assertEqual(self.run_wrapper("--reserve-mib", "x", "--", "true").returncode, 64)
		self.assertEqual(self.run_wrapper("--help").returncode, 0)
		self.assert_all_free()

	def test_stdio_and_signal_defaults(self):
		r = self.run_wrapper("--", "sh", "-c", "grep SigIgn /proc/$$/status; echo --help")
		ignored = int(r.stdout.split()[1], 16)
		for sig in (signal.SIGPIPE, signal.SIGXFSZ):
			self.assertFalse(ignored & (1 << (sig - 1)), "%s still ignored" % sig)
		self.assertIn("--help", r.stdout)

	def test_serial_excludes_preview(self):
		s = self.preview("s", "--serial")
		self.wait_started("s")
		p = self.preview("p")
		self.wait_message("p", "waiting for the exclusive job")
		self.assert_stays_waiting("p")
		self.finish("s", s)
		self.wait_started("p")
		self.env["PL_GPU_PREVIEW_SERIAL"] = "1"
		t = self.preview("t")
		self.wait_message("t", "waiting for the exclusive lock")
		self.assertFalse(self.started("t"))
		self.finish("p", p)
		self.wait_started("t")
		self.finish("t", t)

	def test_nested_runs_directly(self):
		for outer in (["flock", self.lock], ["flock", "-o", self.lock], ["flock", "-s", self.lock], [WRAPPER, "--"]):
			r = subprocess.run([*outer, WRAPPER, "--", "true"], env=self.env, capture_output=True, text=True, timeout=TIMEOUT_S)
			self.assertEqual(r.returncode, 0, r.stderr)
			self.assertIn("running directly", r.stderr)

	def test_held_by_ancestor(self):
		code = "import sys; sys.path.insert(0, %r); import gpu_lock; print(gpu_lock.held_by_ancestor())" % HERE
		probe = [shutil.which("python3"), "-c", code]
		for prefix, expected in (([], "None"), (["flock", self.lock], "WRITE"), (["flock", "-s", self.lock], "READ")):
			out = subprocess.run(prefix + probe, env=self.env, capture_output=True, text=True, timeout=TIMEOUT_S).stdout
			self.assertEqual(out.strip(), expected)

	def python(self, code, *options):
		return subprocess.run([WRAPPER, *options, "--", sys.executable, "-c", "import os, sys, time\n" + code], env=self.env,
				capture_output=True, timeout=TIMEOUT_S)

	def test_oom_with_exit_0_is_an_error(self):
		for line in OOM_LINES:
			for fd in (1, 2):
				r = self.python("os.write(%d, %r)" % (fd, line))
				self.assertEqual(r.returncode, 86, line)
				self.assertIn(line, r.stdout if fd == 1 else r.stderr)
				self.assertIn(b"must not be used", r.stderr)

	def test_oom_split_across_writes(self):
		r = self.python("os.write(1, b'System is out of GP'); time.sleep(0.3); os.write(1, b'U memory\\n')")
		self.assertEqual(r.returncode, 86)
		self.assertEqual(r.stdout, b"System is out of GPU memory\n")

	def test_oom_patterns(self):
		for line in OOM_LINES:
			scanner = gpu_lock.OomScanner()
			for i in range(len(line)):
				scanner.feed(line[i:i + 1])
			self.assertTrue(scanner.found, line)
		for line in HEALTHY_LINES:
			scanner = gpu_lock.OomScanner()
			scanner.feed(line)
			self.assertFalse(scanner.found, line)

	def test_healthy_output_and_nonzero_codes(self):
		self.assertEqual(self.python("os.write(1, %r)" % b"".join(HEALTHY_LINES)).returncode, 0)
		r = self.python("os.write(2, %r); sys.exit(3)" % OOM_LINES[0])
		self.assertEqual(r.returncode, 3)
		self.assertIn(b"must not be used", r.stderr)
		self.assertEqual(self.python("os.kill(os.getpid(), 9)").returncode, 137)

	def test_large_output_is_passed_through_unchanged(self):
		code = ("for i in range(24):\n"
				"\tfor out, c in ((sys.stdout.buffer, 1), (sys.stderr.buffer, 2)):\n"
				"\t\tout.write(bytes((i * c + k) % 256 for k in range(256)) * 256); out.flush()")
		r = self.python(code)
		expected = [b"".join(bytes((i * c + k) % 256 for k in range(256)) * 256 for i in range(24)) for c in (1, 2)]
		self.assertEqual(r.returncode, 0)
		self.assertGreater(len(expected[0]), 1 << 20)
		self.assertEqual(r.stdout, expected[0])
		self.assertEqual(r.stderr.split(b"\n", 1)[1], expected[1])   # after our own "start" line

	def test_closed_reader_does_not_deadlock(self):
		code = "os.write(1, b'x' * 3000000); open(%r, 'w').close()" % self.path("written")
		with open(self.path("e.err"), "w") as err:
			p = subprocess.Popen([WRAPPER, "--", sys.executable, "-c", "import os\n" + code], env=self.env, stdout=subprocess.PIPE, stderr=err)
		self.procs.append(p)
		p.stdout.close()
		self.assertEqual(p.wait(TIMEOUT_S), 0, self.errors())
		self.assertTrue(os.path.exists(self.path("written")))

	def test_surviving_grandchild_does_not_hang_the_wrapper(self):
		r = self.run_wrapper("--", "sh", "-c", "sleep 60 & echo out")
		self.assertEqual((r.returncode, r.stdout), (0, "out\n"))
		self.assertNotEqual(subprocess.run(["flock", "-n", self.lock, "true"]).returncode, 0, "it still holds the lock")

	def test_low_memory_alone_gives_up(self):
		self.telemetry(free=1000)
		for name, options in (("p", []), ("s", ["--serial"])):
			p = self.preview(name, "--mem-wait", "3", *options)
			self.assertEqual(p.wait(TIMEOUT_S), 75, self.errors())
			self.assertIn("1000 MiB free, 2048 MiB needed", self.read(name + ".err"))
			self.assertFalse(self.started(name))
			self.assert_all_free()
		r = subprocess.run(["flock", self.lock, WRAPPER, "--", *self.job("n")], env=self.env, capture_output=True, timeout=TIMEOUT_S)
		self.assertEqual(r.returncode, 75)
		self.assertFalse(self.started("n"))

	def test_low_memory_recovers(self):
		for name, options in (("p", []), ("s", ["--serial"])):
			self.telemetry(free=1000)
			p = self.preview(name, *options)
			self.wait_message(name, "waiting for memory")
			self.assert_stays_waiting(name)
			self.telemetry(free=2048)
			self.wait_started(name)
			self.finish(name, p)

	def test_writer_runs_while_preview_waits_for_memory(self):
		self.telemetry(free=1000)
		for name, options in (("p", []), ("s", ["--serial"])):
			self.telemetry(free=1000)
			p = self.preview(name, "--mem-wait", "4", *options)
			self.wait_message(name, "waiting for memory")
			w = self.writer("w" + name)
			self.wait_started("w" + name)
			time.sleep(5)   # longer than --mem-wait: time behind an exclusive job doesn't count
			self.assertIsNone(p.poll(), self.errors())
			self.telemetry(free=9000)
			self.finish("w" + name, w)
			self.wait_started(name)
			self.finish(name, p)

	def test_no_timeout_while_another_preview_runs(self):
		self.telemetry(free=3000)
		a = self.preview("a")
		self.wait_started("a")
		b = self.preview("b", "--mem-wait", "1")
		self.wait_message("b", "waiting for memory")
		self.assert_stays_waiting("b", 3.0)
		self.assertIsNone(b.poll())
		self.finish("a", a)
		self.wait_started("b")
		self.finish("b", b)

	def test_gpu_who(self):
		"""Finds the lock on a flock(1) parent and on a shell's open fd, tells an unlocked job apart, shows no private arguments."""
		blender = self.path("blender")
		self.write("blender", "#!/bin/sh\n: > \"$0.$1.started\"\nwhile [ ! -e \"$0.release\" ]; do sleep 0.05; done\n")
		os.chmod(blender, 0o755)
		args = ["-P", "/private/dir/render.py", "--", "--tank", "pz2", "--token", "SECRET"]
		in_fd = 'exec 9>>"$1"; shift; flock 9; "$@"; exit'
		for name, prefix, expected in (("flock", ["flock", self.lock], "lock WRITE"), ("fd", ["bash", "-c", in_fd, "x", self.lock], "lock WRITE"),
				("shared", ["flock", "-s", self.lock], "lock READ"), ("none", [], "NO LOCK")):
			with self.subTest(name):
				p = self.spawn(name, [*prefix, blender, name, *args])
				self.wait_until(lambda: os.path.exists("%s.%s.started" % (blender, name)), name)
				pid = next(q for q in gpu_lock.process_tree(p.pid) if self.comm(q) == "blender")
				self.telemetry(apps="%d, 700" % pid)
				out = subprocess.run([sys.executable, os.path.join(HERE, "gpu_who.py")], env=self.env, capture_output=True, text=True, timeout=TIMEOUT_S).stdout
				self.assertIn("%d 700 MiB, %s: blender render.py --tank pz2\n" % (pid, expected), out)
				self.assertNotIn("SECRET", out)
				self.assertNotIn("/private", out)
				self.write("blender.release", "")
				p.wait(TIMEOUT_S)
				os.remove(self.path("blender.release"))

	def comm(self, pid):
		try:
			with open("/proc/%d/comm" % pid) as f:
				return f.read().strip()
		except OSError:
			return ""


if __name__ == "__main__":
	unittest.main()
