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

Every platform needs [pixi](https://pixi.sh), which installs Python and all
Python packages into `.pixi/` inside the repo. Check with `command -v pixi`;
if it's missing: `curl -fsSL https://pixi.sh/install.sh | sh` (no sudo), then
open a new shell. `pixi.lock` needs pixi 0.68 or newer (`pixi --version`). An
older one stops with "The lock file version is 7, but only up to including
version 6 is supported": run `pixi self-update`, or update it with the package
manager that installed it.

**Linux** also needs PortAudio (mic), `xclip` (paste) and `notify-send`
(notifications) from the system:

```sh
command -v xclip notify-send
ldconfig -p | grep -q libportaudio.so.2 && echo portaudio ok
```

Ask the user to install what's missing (needs sudo). Debian/Ubuntu:
`sudo apt install libportaudio2 xclip libnotify-bin`. Fedora:
`sudo dnf install portaudio xclip libnotify`. Arch:
`sudo pacman -S portaudio xclip libnotify`.

PortAudio must be the **system** one. Don't add `portaudio` (or anything that
pulls in `alsa-lib`) from conda-forge to `pixi.toml`: conda's `alsa-lib`
doesn't load the system's PipeWire/PulseAudio ALSA plugins, so the mic only
opens as raw `hw:0,0`, which usually rejects 16 kHz ("Invalid sample rate").
The same happens when the environment's Python is a conda Python that has
`alsa-lib` installed, e.g. a miniforge base environment.

**macOS** needs nothing else: `pbcopy` and `osascript` are built in, and the
`sounddevice` wheel bundles PortAudio. Allow about 4 GB of disk: 2 GB for
`.pixi/` and 1.5 GB for the Whisper model.

### 3. Clone and install

```sh
git clone https://github.com/diogro/dictate.git ~/projects/dictate
cd ~/projects/dictate
pixi install
```

`pixi.toml` takes Python 3.12 from conda-forge and the rest from PyPI, by
platform: `python-xlib` on Linux, `mlx-whisper` on Apple Silicon. That's a
working setup on every platform except NVIDIA GPUs, which need step 4.

On Linux, check that the mic opens at 16 kHz through the system ALSA:

```sh
pixi run python -c "import sounddevice as sd; sd.check_input_settings(samplerate=16000, channels=1); print('ok', sd.query_devices(kind='input')['name'])"
```

On Apple Silicon, check MLX:

```sh
pixi run python -c "import mlx.core as mx; print(mx.default_device())"   # Device(gpu, 0)
```

### 4. NVIDIA GPU (Linux only, optional but much faster)

Skip this without an NVIDIA GPU, on macOS, or if `nvidia-smi` fails.

```sh
nvidia-smi --query-gpu=name,compute_cap,driver_version --format=csv
nvidia-smi | grep -o 'CUDA Version: [0-9.]*'
```

The GPU path runs openai-whisper on PyTorch, in pixi's `gpu` environment
(the `gpu` feature in `pixi.toml`). It needs a PyTorch build that (a) was
compiled for this GPU's compute capability and (b) uses a CUDA version no newer
than the driver's "CUDA Version":

- **Maxwell or Pascal (compute 5.x or 6.x)**, e.g. GTX TITAN X, GTX 9xx/10xx:
  recent PyTorch builds dropped these. `pixi.toml` already pins
  `torch==2.6.0` from the `cu124` index, which needs a driver reporting
  CUDA ≥ 12.4, i.e. driver 550+.
- **Newer GPUs (compute ≥ 7.5)**: change `torch` under
  `[feature.gpu.pypi-dependencies]` to the current build and CUDA index from
  https://pytorch.org/get-started/locally/ (for example `cu126` or `cu128`,
  not newer than the driver's CUDA version), then `pixi lock`.

Then:

```sh
pixi install -e gpu
pixi run -e gpu python -c "import torch; print(torch.cuda.is_available(), torch.cuda.get_device_capability(0), torch.cuda.get_arch_list())"
pixi run -e gpu python -c "import torch; x=torch.randn(64,64,device='cuda'); print((x@x).sum().item())"
```

Check: `True`, the device capability (e.g. `(5, 2)` = `sm_52`, covered by
`sm_50`) is covered by the arch list, and the kernel runs. "no kernel image is
available" means the build doesn't support this GPU: pick another build.
Don't use faster-whisper on the GPU for Maxwell/Pascal: current CTranslate2
wheels have no kernels for them. `run.sh` uses the `gpu` environment
automatically once it is installed.

### 5. Claude cleanup (optional)

Cleanup fixes punctuation, removes filler words, and applies spoken
self-corrections ("no wait", "scratch that", "quer dizer", "não, espera") and
"new line" / "nova linha". Without credentials the raw transcript is pasted.

The key goes in `~/.config/dictate/env` (same path on macOS), outside the
repo. **Never ask the user to paste the key into the chat**, and never print
the file. Have them run this in their own terminal, not through the agent:

```sh
bash -c 'umask 077; mkdir -p ~/.config/dictate && read -rs -p "API key: " k && printf "ANTHROPIC_API_KEY=%s\n" "$k" > ~/.config/dictate/env'
```

(`bash -c` makes it work from any shell: `read -p` means something else in zsh
and fish.)

Check without revealing it:

```sh
ls -l ~/.config/dictate/env                                   # -rw-------
grep -c '^ANTHROPIC_API_KEY=sk-ant-' ~/.config/dictate/env    # 1
```

If the count is 0, the line is probably missing the `ANTHROPIC_API_KEY=`
prefix. Then test it (costs a fraction of a cent):

```sh
pixi run test-cleanup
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
Which app that is depends on how dictate starts, so first ask the user whether
they want it to start at login:

- **Started from a terminal:** the terminal itself (Terminal, iTerm2, ...).
- **Started at login (step 8):** the pixi environment's Python. Permissions
  given to the terminal don't carry over.

The user must enable that app in **System Settings → Privacy & Security**
under:

- **Accessibility** (to paste with Cmd+V)
- **Input Monitoring** (to see Right Option)
- **Microphone** (macOS asks on the first recording; allow it)

Accessibility and Input Monitoring are separate lists, and both are needed.
You can't grant these yourself: ask the user, naming the app. You can open the
two pages for them:

```sh
open "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"
open "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent"
```

For the terminal, the user then has to quit it completely (Cmd+Q) and reopen
it. If you are running in that terminal, this ends your session: tell the user
how to resume it (`claude --continue` in Claude Code) and give them the step 7
commands before they quit.

Check both permissions from the terminal that will run dictate:

```sh
pixi run python -c "
import ctypes
F = '/System/Library/Frameworks/'
a = ctypes.CDLL(F + 'ApplicationServices.framework/ApplicationServices')
a.AXIsProcessTrusted.restype = ctypes.c_bool
i = ctypes.CDLL(F + 'IOKit.framework/IOKit')
print('Accessibility:', a.AXIsProcessTrusted())
print('Input Monitoring:', i.IOHIDCheckAccess(1) == 0)
"
```

Both must be `True`. The log can't replace this check: without Accessibility it
says `macOS is blocking key events`, but when only Input Monitoring is missing
it says `ready` with no error, and holding Right Option does nothing.

### 7. Run and verify

```sh
nohup ./run.sh > /dev/null 2>&1 &        # logs to ~/.cache/dictate.log
sleep 30; tail -n 5 ~/.cache/dictate.log
```

Expect `loaded large-v3-turbo on ...` (`mlx/metal`, `cuda/...` or
`cpu/int8`), `cleanup: Claude (claude-haiku-5-5, effort low)` (or `off`), and
`ready: hold Right Alt to dictate` (Right Option on macOS). The first run
downloads the Whisper model (~1.5 GB), which can take several minutes: run the
`tail` again until `ready` appears. Later starts take a few seconds.

Then ask the user to dictate one sentence into any text field and check the
log for `recording`, `language: ...`, `whisper ... ->` and (with cleanup on)
`claude ...` lines. Tell the user that the log keeps the text of every
dictation.

If it seems not to be running:

- There is no window or menu bar icon, and macOS shows no notification while
  recording. Check with `pgrep -lf dictate.py`.
- `dictate is already running` in the log means a second copy was started and
  quit. The first one is still up.
- `ready` but no `recording` line on macOS: Input Monitoring is missing, or
  dictate wasn't restarted after it was granted (step 6).
- `only silence from ...` in the log: that microphone is off or muted. A
  MacBook's own mic is off while the lid is closed. Set `DICTATE_MIC` (see the
  README).
- Another dictation app may be using the same hotkey.

On an M1 Pro, clips of 2 to 7 s take about 1.4 s, so Apple Silicon doesn't
need `--remote`.

On CPU only (Intel Macs, Linux without a usable GPU), `large-v3-turbo` takes
several seconds per dictation; if that is too slow, use `--model small` (or
`medium`): `./run.sh -v --model small`. If the user has ssh access to a machine
with a GPU, `--remote HOST` is faster still (see the README): install dictate
there too (steps 3 and 4, no audio or X11 needed), check that
`ssh -o BatchMode=yes HOST true` works, then run
`./run.sh -v --model small --remote HOST` and look for `remote: HOST ready` in
the log.

### 8. Start at login

```sh
./install-autostart.sh
```

- **Linux:** writes `~/.config/autostart/dictate.desktop`.
- **macOS:** installs a LaunchAgent (`~/Library/LaunchAgents/com.github.diogro.dictate.plist`)
  and starts it. Under launchd the permissions in step 6 belong to the pixi
  environment's real Python binary, not the terminal: the script prints its path. Ask the
  user to add that binary under Accessibility and Input Monitoring (the "+"
  button; Cmd+Shift+G to type the path), then restart it with the
  `launchctl kickstart` command the script prints. The Microphone list has no
  "+" button: Python appears there once macOS has asked on the first recording.
  Stop any copy started from the terminal first: only one instance can run.

## Working on the code

- Everything is in `dictate.py`. `Transcriber` picks a backend: `MLXWhisper`
  (Apple Silicon), `TorchWhisper` (NVIDIA on Linux) or `FasterWhisperCPU`.
  `Cleaner` calls Claude, `Typer` pastes, `Dictate` handles keys and audio.
  Platform differences are behind `IS_MAC`.
- The word list (`WORDS_FILE`, `~/.config/dictate/words.txt`) is read for every
  dictation, and goes to Whisper as `initial_prompt` and to Claude as
  `<known_words>`. It is personal: keep it out of the repo. Hotkey + Right Shift
  adds the selected text once both keys are up. Right Shift was chosen because
  it types nothing: hotkey + letter would replace the selection.
- `--remote HOST` wraps the local `Transcriber` in `RemoteTranscriber`, which
  runs `ssh HOST ... dictate.py --serve` and speaks a small length-prefixed
  protocol (JSON header + 16-bit PCM) over the session's stdin/stdout. `serve()`
  moves stray stdout to stderr so library prints can't corrupt replies.
  `sounddevice` and `pynput` are imported in `main()`, not at module level, so
  `--serve` runs on headless machines.
- `TorchWhisper` uses fp16 on compute capability 7.0+ (about 3x faster) and
  float32 on Maxwell/Pascal.
- After changing `CLEANUP_SYSTEM`, run `tools/test_cleanup.py`. Keep its
  samples different from the prompt's examples so the test stays honest.
- Output is pasted, not typed: synthetic keystrokes are garbled by dead keys
  on layouts like US alt-intl. Linux uses Ctrl+V (Ctrl+Shift+V in terminals),
  macOS Cmd+V. The previous clipboard text is restored afterwards.
- On macOS, progress notifications are skipped (osascript can't replace them,
  so they would pile up); only results and errors are shown.
- Never commit `~/.config/dictate/env` or any key. `.pixi/` is gitignored;
  `pixi.lock` is committed: run `pixi lock` after changing `pixi.toml`.
- Restart the daemon after code changes:
  `pkill -f 'python dictate.py'; setsid -f ./run.sh -v` (Linux) or
  `pkill -f 'python dictate.py'; sleep 2; nohup ./run.sh -v > /dev/null 2>&1 &`
  (macOS; without the `sleep` the new copy can find the old one still running).
- `run.sh` retries up to 5 times when dictate fails (audio or GPU not ready
  at login). It doesn't retry on exit code 3 (another instance is running) or
  when the process is killed, so `pkill` stops it for good.
