#!/bin/bash
# One-time setup for the deck computer (Linux Mint / XFCE).
# Installs a startup script that forces every connected screen to 1920x1080 at 60 Hz and
# mirrors them, for old iMacs and HDMI matrices that don't report their resolution.
# Run once:  curl -fsSL https://raw.githubusercontent.com/camvak08/swim-deck/main/scripts/fix-display.sh | bash
set -e

cat > "$HOME/fix-display.sh" <<'EOF'
#!/bin/bash
sleep 10
MODE="1920x1080_60"
OUTS=$(xrandr | awk '/ connected/{print $1}')
FIRST=$(echo "$OUTS" | head -n1)
xrandr --newmode "$MODE" 148.50 1920 2008 2052 2200 1080 1084 1089 1125 +hsync +vsync 2>/dev/null || true
for o in $OUTS; do
  xrandr --addmode "$o" "$MODE" 2>/dev/null || true
  if [ "$o" = "$FIRST" ]; then
    xrandr --output "$o" --mode "$MODE" --pos 0x0
  else
    xrandr --output "$o" --mode "$MODE" --same-as "$FIRST"
  fi
done
EOF
chmod +x "$HOME/fix-display.sh"

mkdir -p "$HOME/.config/autostart"
cat > "$HOME/.config/autostart/fix-display.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=Fix display
Exec=$HOME/fix-display.sh
X-GNOME-Autostart-enabled=true
EOF

echo "Installed. Applying now (takes about 10 seconds)..."
"$HOME/fix-display.sh" || true
echo "Done. It will also run at every login."
