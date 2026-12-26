# dictate

Push-to-talk dictation into any text field, in English or Portuguese, on
**Linux (X11)** and **macOS**.

**Hold Right Alt (Right Option on a Mac), speak, release.** The audio is
transcribed locally with Whisper (`large-v3-turbo`), optionally cleaned up by
Claude Haiku (punctuation, filler words, self-corrections, "new line" /
"nova linha"), and pasted into the focused window.

- Language is detected per dictation, choosing between English and Portuguese.
- Pressing another key while the hotkey is held cancels the recording, so
  AltGr / Option characters still work.
- Whisper runs on the GPU where it can: MLX on Apple Silicon, PyTorch on
  NVIDIA. Elsewhere it uses faster-whisper on the CPU.
- A personal word list teaches it names and uncommon words (see below).
- Desktop notifications show listening / transcribing / result (only the
  result on macOS).

## Setup

See [AGENTS.md](AGENTS.md) for the full install procedure (written so an AI
agent can follow it on a new machine). In short:

```sh
pixi install           # Linux CPU, macOS (MLX on Apple Silicon); needs https://pixi.sh 0.68+
pixi install -e gpu    # NVIDIA GPU on Linux: check the PyTorch build in pixi.toml first (see AGENTS.md)
```

Claude cleanup is used automatically when an API key is present. Put it in
`~/.config/dictate/env` (kept out of the repo):

```sh
bash -c 'umask 077; mkdir -p ~/.config/dictate && read -rs -p "API key: " k && printf "ANTHROPIC_API_KEY=%s\n" "$k" > ~/.config/dictate/env'
```

`ANTHROPIC_API_KEY` set in the environment, or an `ant auth login` profile,
also works.

Without credentials the raw Whisper transcript is pasted.

## Run

```sh
./run.sh                 # logs to ~/.cache/dictate.log
pixi run dictate -v       # foreground, verbose
```

On macOS, first allow your terminal under System Settings → Privacy & Security,
in both Accessibility and Input Monitoring, then quit and reopen it. Allow the
microphone when macOS asks on the first recording. If holding Right Option does
nothing, Input Monitoring is usually what's missing (details in AGENTS.md).

The log keeps the text of every dictation.

Start at login (XDG autostart on Linux, a LaunchAgent on macOS):

```sh
./install-autostart.sh
```

### Names and uncommon words

When dictate gets a name wrong, correct it in the text, select the corrected
word, then **hold Right Alt (Right Option) and tap Right Shift**. A notification
confirms it was added. The next dictation uses it, with no restart.

The list is `~/.config/dictate/words.txt`, one word or name per line, and can be
edited by hand. Whisper gets the newest words as a hint (about 600 characters'
worth). Claude cleanup gets the whole list, so every word in it is sent to the
API with each dictation. On macOS the word is read with Cmd+C and your previous
clipboard text is put back. If the app has nothing to copy, dictate uses a word
you copied in the last 30 seconds: that covers terminal programs that draw their
own selection, such as Claude Code, which copies when you release the mouse. On Linux it's read from the X11 selection.

### Options

| Flag | Default | |
|---|---|---|
| `--model` | `large-v3-turbo` | Whisper model; `small` or `medium` are faster on CPU |
| `--device` | `auto` | `mlx` (Apple Silicon), `cuda` (PyTorch, Linux) or `cpu` (faster-whisper int8) |
| `--language` | `auto` | force `en` or `pt` |
| `--cleanup` | `auto` | `claude` / `off` |
| `--claude-model` | `claude-haiku-5-5` | small and fast; `claude-opus-5-5` for harder cleanups |
| `--effort` | `low` | Claude effort level |
| `--output` | `paste` | clipboard + Ctrl+V (Ctrl+Shift+V in Linux terminals, Cmd+V on macOS), clipboard restored after; `type` simulates keystrokes, which dead keys on intl layouts garble |
| `--mic` | `$DICTATE_MIC`, else the system default | preferred microphones, in order (see below) |
| `--remote` | off | `HOST`: transcribe on another machine over ssh (see below); `--model` becomes the local fallback |
| `--remote-model` | `large-v3-turbo` | Whisper model on the remote host |
| `--remote-dir` | `projects/dictate` | dictate checkout on the remote host, relative to its home |

### Choosing the microphone

`--mic` takes part of a device name, or several separated by commas. The first
one connected is used, and the system default when none is. To make it
permanent, add a line to `~/.config/dictate/env`:

```sh
DICTATE_MIC=C920
```

On macOS dictate switches by itself when a microphone is plugged in or removed.
A MacBook's own microphone is off while the lid is closed, even if it is still
the default input: with an external display, set `DICTATE_MIC` to another one.
If dictate records only silence, a notification names the microphone it used.

### Transcribing on another machine

A laptop without a GPU can use one on another machine:

```sh
./run.sh --model small --remote myserver
```

dictate runs `ssh myserver` and starts `dictate.py --serve` in the remote
checkout, keeping the model loaded there. Audio and text travel over that ssh
session's stdin/stdout, so nothing listens on a port. The remote host needs the
repo at `--remote-dir`, `pixi install` (plus `-e gpu` for an NVIDIA GPU), and
`ssh myserver` must log in without a password prompt (a key, or an agent).

The connection is pinged every 20 s and reopened in the background when it
drops (after a suspend, for example). While it's down, dictations are
transcribed locally with `--model`. The server exits when the ssh session
closes or after 90 s without hearing from the client, freeing the GPU.

## Why several Whisper backends

Older NVIDIA cards such as the GTX TITAN X are Maxwell GPUs (compute 5.2). Current CTranslate2 wheels
(used by faster-whisper) no longer include kernels for it, so the GPU path
uses openai-whisper on PyTorch 2.6 cu124, which still supports sm_50+ and
matches the 550 driver's CUDA 12.4. Apple Silicon uses mlx-whisper on the
Metal GPU. The CPU fallback uses faster-whisper int8.
After an NVIDIA driver upgrade the GPU path keeps working; a PyTorch upgrade
past the releases that ship sm_50 kernels would break it.

## License

MIT, see [LICENSE](LICENSE).
