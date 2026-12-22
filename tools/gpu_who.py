#!/usr/bin/env python3
"""Read-only: who uses VRAM on GPU 0 and who holds the GPU lock. VRAM use does not mean the lock is held: EEVEE renders, Godot and
ComfyUI don't take it. Prints one block, or one per N seconds: python3 tools/gpu_who.py [N] >> who.log"""
import os
import sys
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gpu_lock  # noqa: E402


def label(pid):
	"""Program name, plus script and tank / asset id for Blender and Godot. Other arguments are never shown: they can be private."""
	try:
		with open("/proc/%d/comm" % pid) as f:
			name = f.read().strip()
		with open("/proc/%d/cmdline" % pid, "rb") as f:
			args = f.read().decode(errors="replace").split("\0")
	except OSError:
		return "(gone)"
	if not name.lower().startswith(("blender", "godot")):
		return name
	shown = [name]
	for i, arg in enumerate(args[:-1]):
		if arg in ("-P", "--python", "-s", "--script"):
			shown.append(os.path.basename(args[i + 1]))
		elif arg in ("--tank", "--group"):
			shown.append("%s %s" % (arg, args[i + 1]))
	shown += [os.path.basename(a) for a in args[1:] if a.endswith(".tscn")]
	return " ".join(shown)


def snapshot():
	path = gpu_lock.lock_path()
	locks = gpu_lock.proc_locks(path) or []
	holders = ["%s %d (%s)" % (mode, pid, label(pid)) for mode, pid, waiter in locks if not waiter]
	lines = ["%s free %s MiB, lock: %s, %d waiting" % (time.strftime("%F %T"), gpu_lock.free_vram_mib(), ", ".join(holders) or "free",
			sum(waiter for _, _, waiter in locks))]
	for pid, mib in sorted((gpu_lock.vram_by_pid() or {}).items()):
		# The holder is usually a parent: flock(1), the preview wrapper, or a shell with the lock on an open fd.
		mode = gpu_lock.held_by_ancestor(path, pid)
		lines.append("  %d %d MiB, %s: %s" % (pid, mib, "lock " + mode if mode else "NO LOCK", label(pid)))
	return "\n".join(lines)


if __name__ == "__main__":
	while True:
		print(snapshot(), flush=True)
		if len(sys.argv) < 2:
			break
		time.sleep(float(sys.argv[1]))
