#!/usr/bin/env bash
# Godot launcher for agents on blackbird (also used as GODOT_PATH by the Godot MCP server).
#
# Windowed runs go to the private Xvfb display :99 (user service hotf-xvfb, shared with hotf), never to the real
# desktop, which Steam streams to David's laptop. Rendering there is software: Forward+ on Vulkan via the
# lavapipe ICD (mesa-vulkan-drivers; slow, ~1-2 s per 3D frame, fine for screenshots and UI checks).
# PL_XVFB_RENDER=compat falls back to GL Compatibility on llvmpipe (faster, but not the real look).
# PL_DISPLAY=desktop runs on the real desktop / real GPU instead (allowed without asking, David 2026-11-25;
# keep runs short and close the window; the Steam status API does not see the game itself via tools/play.sh).
set -euo pipefail
GODOT_BIN="${GODOT_BIN:-/data/godot/Godot_v4.7.2-stable_linux.x86_64}"

for arg in "$@"; do
  if [[ "$arg" == "--headless" || "$arg" == "--version" || "$arg" == "--help" ]]; then
    exec "$GODOT_BIN" "$@"
  fi
done

# Agent runs (Xvfb and desktop) are silent: their sound would otherwise play on David's speakers / Steam stream.
# PL_AUDIO=1 keeps the real audio driver (e.g. to test sound on purpose).
AUDIO_ARGS=()
[[ "${PL_AUDIO:-0}" == "1" ]] || AUDIO_ARGS=(--audio-driver Dummy)

if [[ "${PL_DISPLAY:-xvfb}" == "desktop" ]]; then
  # X11 (Xwayland) by default, like tools/play.sh: under the Wayland driver the game waited 0.5-1 s for frame callbacks
  # again and again (measured 2026-11-25 on hotf while an RDP session was connected; X11: no such stalls).
  # PL_DESKTOP_DRIVER=wayland keeps the native Wayland driver.
  export XDG_RUNTIME_DIR="/run/user/$(id -u)"
  if [[ "${PL_DESKTOP_DRIVER:-x11}" == "wayland" ]]; then
    export WAYLAND_DISPLAY="wayland-0"
    unset DISPLAY
    exec "$GODOT_BIN" --display-driver wayland "${AUDIO_ARGS[@]}" "$@"
  fi
  export DISPLAY="${PL_DESKTOP_X:-:0}"
  unset WAYLAND_DISPLAY
  # Agent shells have no XAUTHORITY; Xwayland under mutter keeps its cookie in the runtime dir.
  if [[ -z "${XAUTHORITY:-}" ]]; then
    for f in "$XDG_RUNTIME_DIR"/.mutter-Xwaylandauth.*; do
      [[ -f "$f" ]] && export XAUTHORITY="$f" && break
    done
  fi
  exec "$GODOT_BIN" --display-driver x11 "${AUDIO_ARGS[@]}" "$@"
fi

export DISPLAY="${PL_XVFB_DISPLAY:-:99}"
unset WAYLAND_DISPLAY
if ! [[ -S "/tmp/.X11-unix/X${DISPLAY#:}" ]]; then
  systemctl --user start hotf-xvfb.service 2>/dev/null || true
  for _ in 1 2 3 4 5 6 7 8 9 10; do
    [[ -S "/tmp/.X11-unix/X${DISPLAY#:}" ]] && break
    sleep 0.3
  done
fi
if [[ "${PL_XVFB_RENDER:-vulkan}" == "compat" ]]; then
  exec "$GODOT_BIN" --display-driver x11 --rendering-method gl_compatibility --rendering-driver opengl3 "${AUDIO_ARGS[@]}" "$@"
fi
export VK_ICD_FILENAMES="/usr/share/vulkan/icd.d/lvp_icd.json"
exec "$GODOT_BIN" --display-driver x11 --rendering-driver vulkan "${AUDIO_ARGS[@]}" "$@"
