# dictate

Push-to-talk dictation into any text field on X11, in English or Portuguese.

**Hold Right Alt, speak, release.** The audio is transcribed locally with
Whisper (`large-v3-turbo`), optionally cleaned up by Claude (punctuation,
filler words, self-corrections, "new line" / "nova linha"), and typed into the
focused window.

- Language is detected per dictation, choosing between English and Portuguese.
- Pressing another key while Right Alt is held cancels the recording, so AltGr
  characters (alt-intl layout) still work.
- Desktop notifications show listening / transcribing / result.

## Setup

See [AGENTS.md](AGENTS.md) for the full install procedure (written so an AI
agent can follow it on a new machine). In short:

```sh
python3 -m venv .venv          # Python ≥ 3.10 with venv
.venv/bin/pip install -r requirements.txt            # CPU
# NVIDIA GPU: install a PyTorch build for your card first (see AGENTS.md), then
.venv/bin/pip install -r requirements-gpu.txt
```

Claude cleanup is used automatically when an API key is present. Put it in
`~/.config/dictate/env` (kept out of the repo):

```sh
mkdir -p ~/.config/dictate && chmod 700 ~/.config/dictate
read -rs -p "API key: " k && printf 'ANTHROPIC_API_KEY=%s\n' "$k" > ~/.config/dictate/env && chmod 600 ~/.config/dictate/env && unset k
```

`ANTHROPIC_API_KEY` set in the environment, or an `ant auth login` profile,
also works.

Without credentials the raw Whisper transcript is pasted.

## Run

```sh
./run.sh                 # logs to ~/.cache/dictate.log
.venv/bin/python dictate.py -v   # foreground, verbose
```

Start at login:

```sh
./install-autostart.sh
```

### Options

| Flag | Default | |
|---|---|---|
| `--model` | `large-v3-turbo` | Whisper model; `small` or `medium` are faster on CPU |
| `--device` | `auto` | `cuda` (PyTorch) or `cpu` (faster-whisper int8) |
| `--language` | `auto` | force `en` or `pt` |
| `--cleanup` | `auto` | `claude` / `off` |
| `--claude-model` | `claude-haiku-5-5` | small and fast; `claude-opus-5-5` for harder cleanups |
| `--effort` | `low` | Claude effort level |
| `--output` | `paste` | clipboard + Ctrl+V (Ctrl+Shift+V in terminals), clipboard restored after; `type` simulates keystrokes, which dead keys on intl layouts garble |
| `--mic` | system default | input device name or index |

## Why two Whisper backends

Older NVIDIA cards such as the GTX TITAN X are Maxwell GPUs (compute 5.2). Current CTranslate2 wheels
(used by faster-whisper) no longer include kernels for it, so the GPU path
uses openai-whisper on PyTorch 2.6 cu124, which still supports sm_50+ and
matches the 550 driver's CUDA 12.4. The CPU fallback uses faster-whisper int8.
After an NVIDIA driver upgrade the GPU path keeps working; a PyTorch upgrade
past the releases that ship sm_50 kernels would break it.

## License

MIT, see [LICENSE](LICENSE).
