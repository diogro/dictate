#!/bin/sh
# Start dictate at login (XDG autostart: Cinnamon, GNOME, KDE, XFCE, ...)
set -e
DIR="$(cd "$(dirname "$0")" && pwd)"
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
