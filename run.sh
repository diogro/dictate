#!/bin/sh
# Start the dictation daemon; logs go to ~/.cache/dictate.log
cd "$(dirname "$0")"
exec .venv/bin/python dictate.py "$@" >> "$HOME/.cache/dictate.log" 2>&1
