#!/usr/bin/env bash
# Lightweight GPU previews, at most two at once: tools/gpu_preview.sh [options] -- command ...  (--help for the rules)
exec python3 "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/gpu_preview.py" "$@"
