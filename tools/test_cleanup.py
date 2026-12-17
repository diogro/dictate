#!/usr/bin/env python3
"""Run sample transcripts through the Claude cleanup step and print the results."""
import logging
import sys
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
import dictate  # noqa: E402

SAMPLES = [
    ("en", "um so I'll meet you at three no wait four o'clock at the uh the library"),
    ("en", "send the report to John scratch that send it to Mary new line thanks"),
    ("en", "what time is the meeting tomorrow"),
    ("pt", "então eu vou chegar tipo umas oito quer dizer nove horas né"),
    ("pt", "manda o arquivo pro Pedro não espera pra Ana nova linha obrigado"),
    ("pt", "você pode me explicar como funciona isso"),
]

logging.basicConfig(level=logging.WARNING)
dictate.load_env_file()
if not dictate.has_claude_credentials():
    sys.exit(f"No API key: put ANTHROPIC_API_KEY=... in {dictate.ENV_FILE}")
model = sys.argv[1] if len(sys.argv) > 1 else "claude-haiku-5-5"
clean = dictate.Cleaner(model, "low")
for lang, raw in SAMPLES:
    t = time.time()
    out = clean(raw, lang)
    print(f"[{lang}] {time.time() - t:.2f}s\n  raw:   {raw}\n  clean: {out!r}\n")
