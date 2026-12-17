#!/bin/sh
# Start the dictation daemon; logs go to ~/.cache/dictate.log
#
# At login, audio (PipeWire/PulseAudio) or the GPU may not be ready yet, so
# retry a few times if it fails. Exit codes that mean "don't retry":
#   0 normal exit, 3 already running, 130/143 stopped with Ctrl+C or kill.
cd "$(dirname "$0")"
mkdir -p "$HOME/.cache"
LOG="$HOME/.cache/dictate.log"
attempt=1
while :; do
    .venv/bin/python dictate.py "$@" >> "$LOG" 2>&1
    code=$?
    case $code in 0|3|130|143) exit $code ;; esac
    [ $attempt -ge 5 ] && { echo "run.sh: giving up after $attempt attempts (exit $code)" >> "$LOG"; exit $code; }
    echo "run.sh: dictate exited with $code, retrying in $((attempt * 5))s" >> "$LOG"
    sleep $((attempt * 5))
    attempt=$((attempt + 1))
done
