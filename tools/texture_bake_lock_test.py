#!/usr/bin/env python3
"""Tests of assets/source/tanks/bake_guard.py, the safety part of texture_bake.py (run: python3 tools/texture_bake_lock_test.py).
A fake bake script stands in for Blender; the lock is a file in a temp dir (PL_GPU_LOCK) and nvidia-smi is faked
(PL_NVIDIA_SMI): never the real GPU lock or GPU."""
import json
import os
import signal
import subprocess
import sys
import tempfile
import time
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))
GUARD_DIR = os.path.join(HERE, "..", "assets", "source", "tanks")
TIMEOUT_S = 30.0
NAMES = ("cov", "ao", "cav")

FAKE_SMI = """#!/bin/sh
dir=$(dirname "$0")
[ "$(cat "$dir/mode")" = fail ] && exit 9
case "$*" in
	*memory.free*) cat "$dir/free" ;;
	*compute-apps*) cat "$dir/apps" ;;
esac
"""

# Stands in for texture_bake.main(): the same bake_guard calls, with files for passes, composite and publishing.
FAKE_BAKE = r"""
import json, os, signal, subprocess, sys, time
sys.path.insert(0, GUARD_DIR)
import bake_guard as g
g.RELEASE_WAIT_S = 1.0
O = json.loads(sys.argv[1])
D = O["dir"]

def mark(name, text=""):
	with open(os.path.join(D, name), "w") as f:
		f.write(text)

def hold(name):
	if name in O.get("hold", []):
		mark(name + ".at")
		while not os.path.exists(os.path.join(D, name + ".go")):
			time.sleep(0.02)

def bake(cache):
	out = {}
	for n in NAMES:
		with g.scanned(cache.dir):
			os.write(1, ("Fra: %s Mem: 900M, Peak 1200M\n" % n).encode())
			hold(n)
			if O.get("fault") == n:
				os.write(O.get("fd", 1), O["line"].encode())
			if O.get("raise") == n:
				raise RuntimeError(O.get("message", "boom"))
		mark_path = cache.tmp_path(n)
		with open(mark_path, "w") as f:
			f.write("new " + n)
		out[n] = "new " + n
		mark("baked." + n)
	return out

real_replace = os.replace
def replace(a, b):
	if O.get("die_at_replace") == os.path.basename(b):
		os.kill(os.getpid(), signal.SIGKILL)
	real_replace(a, b)
os.replace = replace

def main():
	tank = os.path.join(O.get("work", os.path.join(D, "work")), O.get("tank", "pz"))
	g.lock_work(tank)
	hold("input")
	if O.get("input_only"):
		return
	if O.get("exit"):
		sys.exit(O["exit"])
	P = g.passes(os.path.join(tank, "bake_256"), NAMES, {"islands": 1}, O.get("reuse", False), lambda p: open(p).read(), bake,
			O.get("lock", True) and O.get("device", "CUDA") != "CPU", lambda: None, 4096, O.get("mem_wait", 0.0))
	mark("passes.json", json.dumps(P))
	hold("composite")
	mark("published")

g.run_main(main)
"""


class BakeGuardTest(unittest.TestCase):
	def setUp(self):
		tmp = tempfile.TemporaryDirectory()
		self.addCleanup(tmp.cleanup)
		self.dir = tmp.name
		self.lock = os.path.join(self.dir, "gpu.lock")
		self.cache = os.path.join(self.dir, "work", "pz", "bake_256")
		self.write("nvidia-smi", FAKE_SMI)
		os.chmod(self.path("nvidia-smi"), 0o755)
		self.telemetry(free=10000, apps="", mode="ok")
		self.write("bake.py", "GUARD_DIR = %r\nNAMES = %r\n" % (GUARD_DIR, NAMES) + FAKE_BAKE)
		self.env = {k: v for k, v in os.environ.items() if not k.startswith("PL_GPU")}
		self.env.update(PL_GPU_LOCK=self.lock, PL_NVIDIA_SMI=self.path("nvidia-smi"), PYTHONDONTWRITEBYTECODE="1")
		self.procs = []
		self.addCleanup(self.kill_all)

	def kill_all(self):
		for p in self.procs:
			p.kill()
			p.wait(TIMEOUT_S)
			p.stdout.close()
			p.stderr.close()

	def path(self, *names):
		return os.path.join(self.dir, *names)

	def write(self, name, text):
		with open(self.path(name), "w") as f:
			f.write(text)

	def read(self, path):
		with open(path) as f:
			return f.read()

	def telemetry(self, free=None, apps=None, mode=None):
		for name, value in (("free", free), ("apps", apps), ("mode", mode)):
			if value is not None:
				self.write(name, "%s\n" % value)

	def start(self, prefix=(), **options):
		options["dir"] = self.dir
		p = subprocess.Popen([*prefix, sys.executable, self.path("bake.py"), json.dumps(options)], env=self.env,
				stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True)
		self.procs.append(p)
		return p

	def bake(self, prefix=(), **options):
		p = self.start(prefix, **options)
		out, err = p.communicate(timeout=TIMEOUT_S)
		return p.returncode, out, err

	def wait_for(self, name, proc):
		end = time.monotonic() + TIMEOUT_S
		while not os.path.exists(self.path(name)):
			self.assertIsNone(proc.poll(), "ended early")
			self.assertLess(time.monotonic(), end, "timeout: " + name)
			time.sleep(0.02)

	def go(self, name):
		self.write(name + ".go", "")

	def locked(self):
		return subprocess.run(["flock", "-n", self.lock, "true"]).returncode != 0

	def marker(self):
		return os.path.exists(os.path.join(self.cache, "INCOMPLETE"))

	def old_cache(self):
		os.makedirs(self.cache, exist_ok=True)
		for n in NAMES:
			with open(os.path.join(self.cache, n + ".npy"), "w") as f:
				f.write("old " + n)

	def finals(self):
		return [self.read(os.path.join(self.cache, n + ".npy")) for n in NAMES]

	def test_lock_only_around_the_gpu_part(self):
		p = self.start(hold=["input", "ao", "composite"])
		self.wait_for("input.at", p)
		self.assertFalse(self.locked())
		self.go("input")
		self.wait_for("ao.at", p)
		self.assertTrue(self.locked())
		self.assertTrue(self.marker())
		self.go("ao")
		self.wait_for("composite.at", p)
		self.assertFalse(self.locked())
		self.assertFalse(self.marker())
		self.go("composite")
		out, err = p.communicate(timeout=TIMEOUT_S)
		self.assertEqual(p.returncode, 0, out + err)
		self.assertIn("Fra: ao Mem: 900M, Peak 1200M", out)
		self.assertEqual(self.finals(), ["new " + n for n in NAMES])
		self.assertEqual(json.loads(self.read(os.path.join(self.cache, "info.json"))), {"islands": 1})
		self.assertEqual(sorted(os.listdir(self.cache)), ["ao.npy", "cav.npy", "cov.npy", "info.json"])

	def test_no_lock_without_flag_for_cpu_input_only_or_cache_hit(self):
		self.old_cache()
		self.write("gpu.lock", "")
		with_holder = subprocess.Popen(["flock", self.lock, "sleep", "30"])
		self.addCleanup(with_holder.wait)
		self.addCleanup(with_holder.kill)
		end = time.monotonic() + TIMEOUT_S
		while not self.locked():
			self.assertLess(time.monotonic(), end)
		self.telemetry(free=0)
		for options in ({"reuse": True}, {"input_only": True}, {"device": "CPU"}, {"lock": False}):
			code, out, err = self.bake(**options)
			self.assertEqual(code, 0, out + err)

	def test_outer_flock_does_not_deadlock(self):
		code, out, err = self.bake(["flock", self.lock])
		self.assertEqual(code, 0, out + err)
		self.assertIn("already held", out)

	def test_shared_lock_is_refused(self):
		code, out, err = self.bake(["flock", "-s", self.lock])
		self.assertEqual(code, 64, out + err)
		self.assertIn("not a preview", out)
		self.assertFalse(os.path.exists(self.path("baked.cov")))

	def test_low_memory(self):
		self.old_cache()
		self.telemetry(free=1000)
		code, out, err = self.bake(mem_wait=1.0)
		self.assertEqual(code, 75, out + err)
		self.assertIn("1000 MiB free, 4096 MiB needed", out)
		self.assertFalse(self.locked())
		self.assertFalse(self.marker(), "an untouched cache stays reusable")
		p = self.start(mem_wait=20.0)
		time.sleep(0.5)
		self.assertTrue(self.locked(), "waits holding the lock")
		self.telemetry(free=4096)
		p.communicate(timeout=TIMEOUT_S)
		self.assertEqual(p.returncode, 0)

	def lock_kept_case(self, apps=None, mode=None):
		p = self.start(hold=["cav", "composite"])
		self.wait_for("cav.at", p)
		self.telemetry(apps=None if apps is None else apps % p.pid, mode=mode)
		self.go("cav")
		self.wait_for("composite.at", p)
		self.assertTrue(self.locked())
		self.go("composite")
		out, err = p.communicate(timeout=TIMEOUT_S)
		self.assertEqual(p.returncode, 0, out + err)
		self.assertIn("keeping the GPU lock until exit", out)
		self.assertFalse(self.locked())

	def test_retained_vram_keeps_the_lock(self):
		self.lock_kept_case(apps="%d, 900")

	def test_unmeasurable_vram_keeps_the_lock(self):
		self.lock_kept_case(apps="%d, [N/A]")

	def test_missing_telemetry_keeps_the_lock(self):
		self.lock_kept_case(mode="fail")

	def test_small_remainder_releases(self):
		p = self.start(hold=["cav", "composite"])
		self.wait_for("cav.at", p)
		self.telemetry(apps="%d, 256\n999999999, 5000" % p.pid)
		self.go("cav")
		self.wait_for("composite.at", p)
		self.assertFalse(self.locked())

	def test_missing_telemetry_still_bakes(self):
		self.telemetry(mode="fail")
		code, out, err = self.bake()
		self.assertEqual(code, 0, out + err)
		self.assertIn("warning: free GPU memory is unknown", out)

	def assert_failed_bake(self, code, expected, out, err):
		self.assertEqual(code, expected, out + err)
		self.assertTrue(self.marker())
		self.assertEqual(self.finals(), ["old " + n for n in NAMES])
		self.assertFalse(os.path.exists(self.path("published")))
		self.assertFalse(os.path.exists(self.path("baked.cav")), "no further passes")
		self.assertFalse(self.locked())

	def test_oom_on_either_fd(self):
		for fd, line in ((1, "03:07.748  cycles           | ERROR System is out of GPU memory\n"),
				(2, "00:01.901  cycles           | ERROR Out of memory in CUDA queue enqueue (integrator_shade_surface)\n")):
			for device in ("CUDA", "CPU"):
				self.old_cache()
				code, out, err = self.bake(fault="ao", fd=fd, line=line, device=device)
				self.assert_failed_bake(code, 86, out, err)
				self.assertIn(line, out if fd == 1 else err, "output still shown")
				self.assertEqual([n for n in os.listdir(self.cache) if n.startswith("bake_fd")], [])

	def test_exceptions(self):
		self.old_cache()
		code, out, err = self.bake(**{"raise": "ao"})
		self.assert_failed_bake(code, 1, out, err)
		self.assertIn("RuntimeError: boom", err)
		self.assertIn("Fra: ao", out, "fds restored")
		code, out, err = self.bake(**{"raise": "ao", "message": "System is out of GPU memory"})
		self.assert_failed_bake(code, 86, out, err)
		code, out, err = self.bake(**{"raise": "ao", "fault": "ao", "line": "System is out of GPU memory\n"})
		self.assert_failed_bake(code, 86, out, err)
		self.assertEqual(self.bake(exit=7)[0], 7, "explicit exit codes pass")

	def assert_rebakes(self):
		code, out, err = self.bake(reuse=True)
		self.assertEqual(code, 0, out + err)
		self.assertIn("--reuse-bake ignored", out)
		self.assertFalse(self.marker())
		self.assertEqual(json.loads(self.read(self.path("passes.json"))), {n: "new " + n for n in NAMES})
		self.assertEqual([n for n in os.listdir(self.cache) if ".tmp" in n], [])

	def test_sigkill_mid_pass(self):
		self.old_cache()
		p = self.start(hold=["ao"])
		self.wait_for("ao.at", p)
		p.kill()
		p.wait(TIMEOUT_S)
		self.assertTrue(self.marker())
		self.assertFalse(self.locked())
		self.assertEqual(self.finals(), ["old " + n for n in NAMES])
		self.assert_rebakes()

	def test_sigkill_between_replaces(self):
		for target in ("ao.npy", "info.json"):
			self.old_cache()
			self.assertEqual(self.bake(die_at_replace=target)[0], -signal.SIGKILL)
			self.assertTrue(self.marker())
			self.assert_rebakes()

	def test_success_is_reusable_and_old_caches_accepted(self):
		self.assertEqual(self.bake()[0], 0)
		for _ in range(2):
			code, out, err = self.bake(reuse=True)
			self.assertIn("reused cached passes", out)
			self.assertEqual(code, 0, err)
		os.remove(os.path.join(self.cache, "info.json"))
		self.old_cache()
		self.assertIn("reused", self.bake(reuse=True)[1])
		os.remove(os.path.join(self.cache, "cav.npy"))
		self.assertIn("missing passes: cav", self.bake(reuse=True)[1])

	def test_second_process_on_the_same_tank_is_refused(self):
		p = self.start(hold=["input"])
		self.wait_for("input.at", p)
		code, out, err = self.bake(input_only=True)
		self.assertEqual(code, 73, out + err)
		self.assertIn("in use", out)
		self.assertEqual(self.bake(input_only=True, tank="other")[0], 0)
		self.assertEqual(self.bake(input_only=True, work=self.path("work2"))[0], 0)
		self.go("input")
		p.communicate(timeout=TIMEOUT_S)
		self.assertEqual(p.returncode, 0)


if __name__ == "__main__":
	unittest.main()
