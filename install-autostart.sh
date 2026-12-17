#!/bin/sh
# Start dictate at login.
#   Linux: XDG autostart entry (Cinnamon, GNOME, KDE, XFCE, ...)
#   macOS: LaunchAgent
set -e
DIR="$(cd "$(dirname "$0")" && pwd)"
# Same environment choice as run.sh: "gpu" if installed, else "default"
if [ -z "$DICTATE_ENV" ]; then
    if [ -x "$DIR/.pixi/envs/gpu/bin/python" ]; then DICTATE_ENV=gpu; else DICTATE_ENV=default; fi
fi
ENVPY="$DIR/.pixi/envs/$DICTATE_ENV/bin/python"

if [ "$(uname)" = "Darwin" ]; then
    LABEL=com.github.diogro.dictate
    PLIST="$HOME/Library/LaunchAgents/$LABEL.plist"
    mkdir -p "$HOME/Library/LaunchAgents" "$HOME/.cache"
    cat > "$PLIST" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key><string>$LABEL</string>
    <key>ProgramArguments</key>
    <array>
        <string>$ENVPY</string>
        <string>$DIR/dictate.py</string>
    </array>
    <key>WorkingDirectory</key><string>$DIR</string>
    <key>RunAtLoad</key><true/>
    <key>StandardOutPath</key><string>$HOME/.cache/dictate.log</string>
    <key>StandardErrorPath</key><string>$HOME/.cache/dictate.log</string>
</dict>
</plist>
PLIST
    launchctl bootout "gui/$(id -u)/$LABEL" 2>/dev/null || true
    launchctl bootstrap "gui/$(id -u)" "$PLIST"
    PY="$("$ENVPY" -c 'import os, sys; print(os.path.realpath(sys.executable))')"
    echo "Installed $PLIST"
    echo
    echo "Started at login by launchd, so macOS asks permission for Python itself,"
    echo "not your terminal. In System Settings > Privacy & Security, allow:"
    echo "  $PY"
    echo "under Accessibility, Input Monitoring and Microphone, then run:"
    echo "  launchctl kickstart -k gui/$(id -u)/$LABEL"
    exit 0
fi

mkdir -p "$HOME/.config/autostart"
cat > "$HOME/.config/autostart/dictate.desktop" <<DESKTOP
[Desktop Entry]
Type=Application
Name=Dictate
Comment=Hold Right Alt to dictate (Whisper + Claude)
Exec=$DIR/run.sh
Icon=audio-input-microphone
X-GNOME-Autostart-enabled=true
DESKTOP
echo "Installed $HOME/.config/autostart/dictate.desktop"
