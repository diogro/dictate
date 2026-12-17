# AGENTS.md

Instructions for an AI coding agent installing or working on **dictate**, a
push-to-talk dictation daemon for Linux/X11: hold Right Alt, speak English or
Portuguese, release; Whisper transcribes locally, Claude Haiku optionally cleans
up the text, and it is pasted into the focused window.

When asked to "install this on this computer", follow **Install** in order and
run every check. Stop and tell the user when a step needs `sudo` or a secret:
give them the exact command to run themselves.

## Install

### 1. Check the session is X11

```sh
echo "$XDG_SESSION_TYPE"      # must print x11
```

The app uses X11 APIs (global key listener, XTest, `xclip`, `_NET_ACTIVE_WINDOW`).
It does not work under Wayland. If the session is `wayland`, tell the user to
log in with an X11 session (e.g. "Cinnamon", "GNOME on Xorg") and stop.

### 2. System packages

Needed: PortAudio (mic capture), `xclip` (paste), `notify-send` (notifications),
and Python ≥ 3.10 with `venv`.

```sh
command -v xclip notify-send
ldconfig -p | grep -q libportaudio.so.2 && echo portaudio ok
python3 -c 'import sys, venv, ensurepip; print(sys.version)'
```

Whatever is missing, ask the user to install it (needs sudo). Debian/Ubuntu:

```sh
sudo apt install libportaudio2 xclip libnotify-bin python3-venv
```

Fedora: `sudo dnf install portaudio xclip libnotify python3`. Arch:
`sudo pacman -S portaudio xclip libnotify python`.

If the system Python has no `ensurepip` and the user can't install
`python3-venv`, any other Python ≥ 3.10 (miniforge, pyenv, uv) works for the
venv.

### 3. Clone and create the venv

```sh
git clone https://github.com/diogro/dictate.git ~/projects/dictate
cd ~/projects/dictate
python3 -m venv .venv
.venv/bin/pip install --upgrade pip
.venv/bin/pip install -r requirements.txt
```

This alone gives a working CPU setup.

### 4. GPU (NVIDIA only, optional but much faster)

Skip this section without an NVIDIA GPU, or if `nvidia-smi` fails.

```sh
nvidia-smi --query-gpu=name,compute_cap,driver_version --format=csv
nvidia-smi | grep -o 'CUDA Version: [0-9.]*'
```

The GPU path runs openai-whisper on PyTorch. Choose a PyTorch build that
(a) was compiled for this GPU's compute capability and (b) uses a CUDA version
no newer than the driver's "CUDA Version":

- **Maxwell or Pascal (compute 5.x or 6.x)**, e.g. GTX TITAN X, GTX 9xx/10xx:
  recent PyTorch builds dropped these. Use `torch==2.6.0` from the `cu124`
  index (needs a driver reporting CUDA ≥ 12.4, i.e. driver 550+):
  ```sh
  .venv/bin/pip install torch==2.6.0 --index-url https://download.pytorch.org/whl/cu124
  ```
- **Newer GPUs (compute ≥ 7.5)**: the current PyTorch build for the matching
  CUDA index from https://pytorch.org/get-started/locally/ (for example `cu126`
  or `cu128`, not newer than the driver's CUDA version).

Then:

```sh
.venv/bin/pip install -r requirements-gpu.txt
.venv/bin/python -c "import torch; print(torch.cuda.is_available(), torch.cuda.get_device_capability(0), torch.cuda.get_arch_list())"
```

Check: `True`, and the device capability (e.g. `(5, 2)` means `sm_52`, covered
by `sm_50`) is covered by an entry in the arch list. Also run a tiny kernel:
`.venv/bin/python -c "import torch; x=torch.randn(64,64,device='cuda'); print((x@x).sum().item())"`.
If it raises "no kernel image is available", the build doesn't support this
GPU: pick another build.

Don't try to use faster-whisper on the GPU for Maxwell/Pascal: current
CTranslate2 wheels have no kernels for them (that is why there are two
backends). Installing `openai-whisper` must not pull in a different `torch`:
check `pip list | grep torch` after.

### 5. Claude cleanup (optional)

Cleanup fixes punctuation, removes filler words, and applies spoken
self-corrections ("no wait", "scratch that", "quer dizer", "não, espera") and
"new line" / "nova linha". Without credentials the raw transcript is pasted.

The key goes in `~/.config/dictate/env`, outside the repo. **Never ask the
user to paste the key into the chat**, and never print the file. Have them run
this in their own terminal (not through the agent):

```sh
mkdir -p ~/.config/dictate && chmod 700 ~/.config/dictate
read -rs -p "API key: " k && printf 'ANTHROPIC_API_KEY=%s\n' "$k" > ~/.config/dictate/env && chmod 600 ~/.config/dictate/env && unset k
```

Check without revealing it:

```sh
stat -c '%A' ~/.config/dictate/env                       # -rw-------
grep -c '^ANTHROPIC_API_KEY=sk-ant-' ~/.config/dictate/env   # 1
```

If the count is 0, the line is probably missing the `ANTHROPIC_API_KEY=` prefix.

Then test it (costs a fraction of a cent):

```sh
.venv/bin/python tools/test_cleanup.py
```

All six samples should come back cleaned: corrections applied, "new line" /
"nova linha" turned into line breaks, questions punctuated and not answered.
A 400 "credit balance is too low" means the key's Console organization needs
credits; it is not a code problem.

### 6. Check the keyboard

```sh
setxkbmap -query | grep -E 'layout|variant'
xmodmap -pke | grep -E 'keycode +108 '
```

Right Alt is matched by keysym: `Alt_R`, `ISO_Level3_Shift` (AltGr on intl
layouts) or `Mode_switch`. If keycode 108 shows something else, find the
user's Right Alt keysym with `xev -event keyboard` and add it to
`hotkey_vks` in `dictate.py`.

### 7. Run and verify

```sh
./run.sh -v &        # logs to ~/.cache/dictate.log
sleep 30; tail -n 5 ~/.cache/dictate.log
```

Expect `loaded large-v3-turbo on cuda/...` (or `cpu/int8`), `cleanup: Claude
(claude-haiku-5-5, effort low)` (or `off`), and `ready: hold Right Alt to
dictate`. The first run downloads the Whisper model (~1.5 GB).

Then ask the user to dictate one sentence into any text field and check the
log for `recording`, `language: ...`, `whisper ... ->` and `claude ...` lines.

On CPU only, `large-v3-turbo` takes several seconds per dictation; if that is
too slow, add `--model small` (or `medium`) to the `Exec` line in `run.sh`.

### 8. Start at login

```sh
./install-autostart.sh
```

This writes `~/.config/autostart/dictate.desktop` pointing at this checkout.

## Working on the code

- Everything is in `dictate.py`: `Transcriber` (picks `TorchWhisper` on GPU or
  `FasterWhisperCPU`), `Cleaner` (Claude), `Typer` (paste), `Dictate` (keys
  and audio).
- After changing `CLEANUP_SYSTEM`, run `tools/test_cleanup.py`. Keep its
  samples different from the prompt's examples so the test stays honest.
- Output is pasted (clipboard + Ctrl+V, or Ctrl+Shift+V in terminals) because
  synthetic keystrokes are garbled by dead keys on layouts like US alt-intl.
  The previous clipboard text is restored afterwards.
- Never commit `~/.config/dictate/env` or any key. `.venv/` is gitignored.
- Restart the daemon after code changes:
  `pkill -f 'python dictate.py'; ./run.sh -v &`.
