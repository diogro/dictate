# AGENTS.md

Instructions for an AI coding agent installing or working on **dictate**, a
push-to-talk dictation daemon for **Linux (X11)** and **macOS**: hold Right Alt
(Right Option on a Mac), speak English or Portuguese, release; Whisper
transcribes locally, Claude Haiku optionally cleans up the text, and it is
pasted into the focused window.

When asked to "install this on this computer", follow **Install** in order and
run every check. Stop and tell the user when a step needs `sudo`, a secret, or
a click in System Settings: give them the exact command or setting.

## Install

### 1. Check the platform

```sh
uname -sm                      # Linux x86_64, Darwin arm64, Darwin x86_64
echo "$XDG_SESSION_TYPE"       # Linux only: must print x11
```

- **Linux** needs an X11 session: the app uses X11 APIs (global key listener,
  XTest, `xclip`, `_NET_ACTIVE_WINDOW`). Under Wayland, tell the user to log in
  with an X11 session (e.g. "Cinnamon", "GNOME on Xorg") and stop.
- **macOS**: Apple Silicon (`arm64`) transcribes on the GPU with MLX. Intel
  Macs fall back to the CPU, which is slower (see step 7).

### 2. System packages

**Linux** needs PortAudio (mic), `xclip` (paste), `notify-send`
(notifications) and Python ≥ 3.10 with `venv`:

```sh
command -v xclip notify-send
ldconfig -p | grep -q libportaudio.so.2 && echo portaudio ok
python3 -c 'import sys, venv, ensurepip; print(sys.version)'
```

Ask the user to install what's missing (needs sudo). Debian/Ubuntu:
`sudo apt install libportaudio2 xclip libnotify-bin python3-venv`. Fedora:
`sudo dnf install portaudio xclip libnotify python3`. Arch:
`sudo pacman -S portaudio xclip libnotify python`. If the system Python has no
`ensurepip`, any other Python ≥ 3.10 (miniforge, pyenv, uv) works.

**macOS** needs only Python ≥ 3.10 (`pbcopy`, `osascript` are built in, and
the `sounddevice` wheel bundles PortAudio). The `/usr/bin/python3` from the
Xcode command line tools is 3.9: too old. Check, in order:

```sh
python3 --version
command -v brew uv
```

If there is no Python ≥ 3.10, install one: `brew install python@3.12` (then
use `python3.12`) or `uv python install 3.12` (then `uv venv --python 3.12
.venv` in step 3).

### 3. Clone and create the venv

```sh
git clone https://github.com/diogro/dictate.git ~/projects/dictate
cd ~/projects/dictate
python3 -m venv .venv          # or python3.12 -m venv .venv
.venv/bin/pip install --upgrade pip
.venv/bin/pip install -r requirements.txt
```

`requirements.txt` uses platform markers: on Apple Silicon it also installs
`mlx-whisper`, on Linux `python-xlib`. That's a working setup on every platform
except NVIDIA GPUs, which need step 4.

On Apple Silicon, check MLX:

```sh
.venv/bin/python -c "import mlx.core as mx; print(mx.default_device())"   # Device(gpu, 0)
```

### 4. NVIDIA GPU (Linux only, optional but much faster)

Skip this without an NVIDIA GPU, on macOS, or if `nvidia-smi` fails.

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
.venv/bin/python -c "import torch; x=torch.randn(64,64,device='cuda'); print((x@x).sum().item())"
```

Check: `True`, the device capability (e.g. `(5, 2)` = `sm_52`, covered by
`sm_50`) is covered by the arch list, and the kernel runs. "no kernel image is
available" means the build doesn't support this GPU: pick another build.
Don't use faster-whisper on the GPU for Maxwell/Pascal: current CTranslate2
wheels have no kernels for them. After installing `openai-whisper`, check with
`pip list | grep torch` that it didn't replace the chosen `torch`.

### 5. Claude cleanup (optional)

Cleanup fixes punctuation, removes filler words, and applies spoken
self-corrections ("no wait", "scratch that", "quer dizer", "não, espera") and
"new line" / "nova linha". Without credentials the raw transcript is pasted.

The key goes in `~/.config/dictate/env` (same path on macOS), outside the
repo. **Never ask the user to paste the key into the chat**, and never print
the file. Have them run this in their own terminal, not through the agent:

```sh
mkdir -p ~/.config/dictate && chmod 700 ~/.config/dictate
read -rs -p "API key: " k && printf 'ANTHROPIC_API_KEY=%s\n' "$k" > ~/.config/dictate/env && chmod 600 ~/.config/dictate/env && unset k
```

(macOS's default shell is zsh, where `read -p` means something else: run
`bash` first, or use `read -rs "k?API key: "` in zsh.)

Check without revealing it:

```sh
ls -l ~/.config/dictate/env                                   # -rw-------
grep -c '^ANTHROPIC_API_KEY=sk-ant-' ~/.config/dictate/env    # 1
```

If the count is 0, the line is probably missing the `ANTHROPIC_API_KEY=`
prefix. Then test it (costs a fraction of a cent):

```sh
.venv/bin/python tools/test_cleanup.py
```

All six samples should come back cleaned: corrections applied, "new line" /
"nova linha" turned into line breaks, questions punctuated and not answered.
A 400 "credit balance is too low" means the key's Console organization needs
credits; it is not a code problem.

### 6. Keyboard and permissions

**Linux:** Right Alt is matched by keysym: `Alt_R`, `ISO_Level3_Shift` (AltGr
on intl layouts) or `Mode_switch`.

```sh
setxkbmap -query | grep -E 'layout|variant'
xmodmap -pke | grep -E 'keycode +108 '
```

If keycode 108 shows something else, find the Right Alt keysym with
`xev -event keyboard` and add it to `hotkey_vks` in `dictate.py`.

**macOS:** the hotkey is Right Option (virtual key 0x3D). macOS must allow the
app that runs dictate to listen to and send keys and to use the microphone.
When it is started from a terminal, that app is the terminal (Terminal,
iTerm2, ...). The user must enable it in **System Settings → Privacy &
Security** under:

- **Accessibility** (to paste with Cmd+V)
- **Input Monitoring** (to see Right Option)
- **Microphone** (macOS asks on the first recording; allow it)

Then quit and reopen the terminal. You can't grant these yourself: ask the
user, naming the app. If they are missing, the log says `macOS is blocking key
events` (or no `recording` line appears when Right Option is held).

### 7. Run and verify

```sh
./run.sh -v &        # logs to ~/.cache/dictate.log
sleep 30; tail -n 5 ~/.cache/dictate.log
```

Expect `loaded large-v3-turbo on ...` (`mlx/metal`, `cuda/...` or
`cpu/int8`), `cleanup: Claude (claude-haiku-5-5, effort low)` (or `off`), and
`ready: hold Right Alt to dictate` (Right Option on macOS). The first run
downloads the Whisper model (~1.5 GB).

Then ask the user to dictate one sentence into any text field and check the
log for `recording`, `language: ...`, `whisper ... ->` and `claude ...` lines.

On CPU only (Intel Macs, Linux without a usable GPU), `large-v3-turbo` takes
several seconds per dictation; if that is too slow, use `--model small` (or
`medium`): `./run.sh -v --model small`.

### 8. Start at login

```sh
./install-autostart.sh
```

- **Linux:** writes `~/.config/autostart/dictate.desktop`.
- **macOS:** installs a LaunchAgent (`~/Library/LaunchAgents/com.github.diogro.dictate.plist`)
  and starts it. Under launchd the permissions in step 6 belong to the venv's
  real Python binary, not the terminal: the script prints its path. Ask the
  user to add that binary under Accessibility, Input Monitoring and Microphone
  (the "+" button; Cmd+Shift+G to type the path), then restart it with the
  `launchctl kickstart` command the script prints. Stop any copy started from
  the terminal first: only one instance can run.

## Working on the code

- Everything is in `dictate.py`. `Transcriber` picks a backend: `MLXWhisper`
  (Apple Silicon), `TorchWhisper` (NVIDIA on Linux) or `FasterWhisperCPU`.
  `Cleaner` calls Claude, `Typer` pastes, `Dictate` handles keys and audio.
  Platform differences are behind `IS_MAC`.
- After changing `CLEANUP_SYSTEM`, run `tools/test_cleanup.py`. Keep its
  samples different from the prompt's examples so the test stays honest.
- Output is pasted, not typed: synthetic keystrokes are garbled by dead keys
  on layouts like US alt-intl. Linux uses Ctrl+V (Ctrl+Shift+V in terminals),
  macOS Cmd+V. The previous clipboard text is restored afterwards.
- On macOS, progress notifications are skipped (osascript can't replace them,
  so they would pile up); only results and errors are shown.
- Never commit `~/.config/dictate/env` or any key. `.venv/` is gitignored.
- Restart the daemon after code changes:
  `pkill -f 'python dictate.py'; setsid -f ./run.sh -v` (Linux) or
  `pkill -f 'python dictate.py'; nohup ./run.sh -v &` (macOS).
- `run.sh` retries up to 5 times when dictate fails (audio or GPU not ready
  at login). It doesn't retry on exit code 3 (another instance is running) or
  when the process is killed, so `pkill` stops it for good.
