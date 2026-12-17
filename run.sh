#!/bin/sh
# Start the dictation daemon; logs go to ~/.cache/dictate.log
#
# Runs the pixi environment's Python directly, so it works at login without
# pixi on PATH. Uses the "gpu" environment if it is installed
# (`pixi install -e gpu`), else "default". Override with DICTATE_ENV=<name>.
#
# At login, audio (PipeWire/PulseAudio) or the GPU may not be ready yet, so
# retry a few times if it fails. Exit codes that mean "don't retry":
#   0 normal exit, 3 already running, 130/143 stopped with Ctrl+C or kill.
cd "$(dirname "$0")"
if [ -z "$DICTATE_ENV" ]; then
    if [ -x .pixi/envs/gpu/bin/python ]; then DICTATE_ENV=gpu; else DICTATE_ENV=default; fi
fi
PY=".pixi/envs/$DICTATE_ENV/bin/python"
mkdir -p "$HOME/.cache"
LOG="$HOME/.cache/dictate.log"
if [ ! -x "$PY" ]; then
    echo "run.sh: $PY not found; run 'pixi install' first" | tee -a "$LOG" >&2
    exit 1
fi
attempt=1
while :; do
    "$PY" dictate.py "$@" >> "$LOG" 2>&1
    code=$?
    case $code in 0|3|130|143) exit $code ;; esac
    [ $attempt -ge 5 ] && { echo "run.sh: giving up after $attempt attempts (exit $code)" >> "$LOG"; exit $code; }
    echo "run.sh: dictate exited with $code, retrying in $((attempt * 5))s" >> "$LOG"
    sleep $((attempt * 5))
    attempt=$((attempt + 1))
done
