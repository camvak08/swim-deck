#!/bin/bash
# Turns a fresh Raspberry Pi OS (64-bit, with desktop) into a Swim Deck box. Safe to run again.
#
#   curl -fsSL https://camvak08.github.io/swim-deck/deckbox/install.sh -o install.sh
#   sudo bash install.sh
#
# sudo bash install.sh --seal    get a finished box ready to copy (wipes its sign-in, Wi-Fi and PIN), then shut down
set -euo pipefail
[ "$(id -u)" = 0 ] || { echo "Run it with sudo."; exit 1; }
USER_NAME="${SUDO_USER:-}"
if [ -z "$USER_NAME" ] || [ "$USER_NAME" = root ]; then echo "Run it with sudo from the box's normal user."; exit 1; fi
HOME_DIR=$(getent passwd "$USER_NAME" | cut -d: -f6)
ROOT=/opt/swimdeck
SITE="${SWIMDECK_SITE:-https://camvak08.github.io/swim-deck}"

if [ "${1:-}" = --seal ]; then
  read -r -p "This erases this box's sign-in, saved Wi-Fi and PIN, then shuts it down. Type SEAL to go on: " a
  [ "$a" = SEAL ] || exit 1
  systemctl stop swimdeck
  pkill -f /opt/swimdeck/bin/kiosk.sh || true
  pkill -f swimdeck-kiosk || true
  sleep 2
  rm -rf /var/lib/swimdeck/box.json "$HOME_DIR/.swimdeck-kiosk"
  # New SSH keys and a new machine id for every copy.
  rm -f /etc/ssh/ssh_host_*
  systemctl enable swimdeck-newkeys
  truncate -s 0 /etc/machine-id
  # Last, because this can drop an SSH session over Wi-Fi.
  systemd-run --on-active=5 systemctl poweroff
  nmcli -t -f UUID,TYPE connection show | awk -F: '$2=="802-11-wireless"{print $1}' | xargs -r -n1 nmcli connection delete
  exit 0
fi

echo "== Packages"
apt-get update -q
DEBIAN_FRONTEND=noninteractive apt-get install -y -q nodejs node-ws network-manager dnsmasq-base curl unattended-upgrades chromium
node -e "require('/usr/share/nodejs/ws')"

echo "== Swim Deck"
install -d "$ROOT/bin"
for f in kiosk.sh update.sh nightly.sh; do
  curl -fsSL "$SITE/deckbox/$f" -o "$ROOT/bin/$f.new"
  bash -n "$ROOT/bin/$f.new"
  chmod 755 "$ROOT/bin/$f.new"
  mv "$ROOT/bin/$f.new" "$ROOT/bin/$f"
done

cat > /etc/systemd/system/swimdeck.service <<UNIT
[Unit]
Description=Swim Deck box
After=NetworkManager.service
Wants=NetworkManager.service
StartLimitIntervalSec=0

[Service]
User=$USER_NAME
Environment=NODE_PATH=/usr/share/nodejs
WorkingDirectory=$ROOT
ExecStart=/usr/bin/node $ROOT/current/server.js
StateDirectory=swimdeck
AmbientCapabilities=CAP_NET_BIND_SERVICE
Restart=always
RestartSec=2

[Install]
WantedBy=multi-user.target
UNIT
cat > /etc/systemd/system/swimdeck-nightly.service <<UNIT
[Unit]
Description=Swim Deck nightly update and restart
[Service]
Type=oneshot
ExecStart=$ROOT/bin/nightly.sh
UNIT
cat > /etc/systemd/system/swimdeck-nightly.timer <<UNIT
[Unit]
Description=Swim Deck nightly update and restart
[Timer]
OnCalendar=*-*-* 03:30:00
[Install]
WantedBy=timers.target
UNIT
# Pools often cut the power overnight, so check soon after starting too.
cat > /etc/systemd/system/swimdeck-update.service <<UNIT
[Unit]
Description=Swim Deck update check
[Service]
Type=oneshot
ExecStart=$ROOT/bin/update.sh
UNIT
cat > /etc/systemd/system/swimdeck-update.timer <<UNIT
[Unit]
Description=Swim Deck update check after starting
[Timer]
OnBootSec=3min
[Install]
WantedBy=timers.target
UNIT
cat > /etc/systemd/system/swimdeck-newkeys.service <<UNIT
[Unit]
Description=New SSH keys for a copied Swim Deck box
Before=ssh.service
ConditionPathExists=!/etc/ssh/ssh_host_ed25519_key
[Service]
Type=oneshot
ExecStart=/usr/bin/ssh-keygen -A
[Install]
WantedBy=multi-user.target
UNIT

# Let the box server manage Wi-Fi, and nothing else.
install -d /etc/polkit-1/rules.d
cat > /etc/polkit-1/rules.d/50-swimdeck.rules <<RULE
polkit.addRule(function (action, subject) {
  if (subject.user == "$USER_NAME" && action.id.indexOf("org.freedesktop.NetworkManager.") == 0) return polkit.Result.YES;
});
RULE

# The browser: sound with no tap, never ask for a camera or mic, and the app may talk to the box server. The three names cover older and newer versions.
install -d /etc/chromium/policies/managed
cat > /etc/chromium/policies/managed/swimdeck.json <<JSON
{
  "AutoplayAllowed": true,
  "VideoCaptureAllowed": false,
  "AudioCaptureAllowed": false,
  "LocalNetworkAccessAllowedForUrls": ["https://camvak08.github.io"],
  "LoopbackNetworkAllowedForUrls": ["https://camvak08.github.io"],
  "LocalNetworkAllowedForUrls": ["https://camvak08.github.io"],
  "PasswordManagerEnabled": false,
  "TranslateEnabled": false,
  "DefaultNotificationsSetting": 2
}
JSON

echo "== Start on power up"
raspi-config nonint do_boot_behaviour B4
raspi-config nonint do_blanking 1
[ -n "$(raspi-config nonint get_wifi_country 2>/dev/null)" ] || raspi-config nonint do_wifi_country "${WIFI_COUNTRY:-US}"
install -d -o "$USER_NAME" -g "$USER_NAME" "$HOME_DIR/.config" "$HOME_DIR/.config/labwc"
AUTO="$HOME_DIR/.config/labwc/autostart"
touch "$AUTO"
grep -q swimdeck/bin/kiosk.sh "$AUTO" || echo "$ROOT/bin/kiosk.sh &" >> "$AUTO"
chown "$USER_NAME:$USER_NAME" "$AUTO"

echo "== Splash screen"
# Only for looks, so a problem here never stops the install.
THEME=/usr/share/plymouth/themes/pix
if [ -d "$THEME" ]; then
  { curl -fsSL "$SITE/deckbox/splash.png" -o "$ROOT/splash.png" &&
    install -m 644 "$ROOT/splash.png" "$THEME/splash.png" &&
    plymouth-set-default-theme --rebuild-initrd pix; } || echo "Couldn't set the splash screen. Everything else is fine."
fi

echo "== Look after itself"
# Restart if the whole computer freezes, and keep logs in memory to spare the drive.
install -d /etc/systemd/system.conf.d /etc/systemd/journald.conf.d
printf '[Manager]\nRuntimeWatchdogSec=15\n' > /etc/systemd/system.conf.d/swimdeck.conf
printf '[Journal]\nStorage=volatile\nRuntimeMaxUse=50M\n' > /etc/systemd/journald.conf.d/swimdeck.conf
# Charge the clock battery (off by default), and send a picture even when the TV is switched on later.
CONFIG=/boot/firmware/config.txt
CMDLINE=/boot/firmware/cmdline.txt
grep -q '^dtparam=rtc_bbat_vchg' "$CONFIG" || printf '\n[all]\ndtparam=rtc_bbat_vchg=3000000\n' >> "$CONFIG"
grep -q 'video=HDMI-A-1' "$CMDLINE" || sed -i '1s/$/ video=HDMI-A-1:1920x1080@60D/' "$CMDLINE"

echo "== Sound"
# The horn goes to the USB sound adapter (into the PA) whenever one is plugged in, and stays there
# when the HDMI cable or the TVs go off and on. Without an adapter it plays through HDMI.
install -d /etc/wireplumber/wireplumber.conf.d /etc/wireplumber/main.lua.d
cat > /etc/wireplumber/wireplumber.conf.d/51-swimdeck-sound.conf <<'CONF'
monitor.alsa.rules = [
  { matches = [ { node.name = "~alsa_output.usb-.*" } ]
    actions = { update-props = { priority.session = 2000, priority.driver = 2000 } } }
  { matches = [ { node.name = "~alsa_output.*hdmi.*" } ]
    actions = { update-props = { priority.session = 100, priority.driver = 100 } } }
]
CONF
# Older Raspberry Pi OS (WirePlumber 0.4) reads Lua instead.
cat > /etc/wireplumber/main.lua.d/51-swimdeck-sound.lua <<'LUA'
table.insert(alsa_monitor.rules, { matches = { { { "node.name", "matches", "alsa_output.usb-*" } } },
  apply_properties = { ["priority.session"] = 2000, ["priority.driver"] = 2000 } })
table.insert(alsa_monitor.rules, { matches = { { { "node.name", "matches", "alsa_output.*hdmi*" } } },
  apply_properties = { ["priority.session"] = 100, ["priority.driver"] = 100 } })
LUA
# A speaker picked by hand earlier would win over the rule above, so forget it.
rm -f "$HOME_DIR/.local/state/wireplumber/default-nodes"

echo "== Download"
systemctl daemon-reload
if ! SWIMDECK_BUNDLE="$SITE/deckbox.tar.gz" "$ROOT/bin/update.sh" --no-restart; then echo "Download failed. Check the internet and run this again."; exit 1; fi
systemctl enable swimdeck swimdeck-nightly.timer swimdeck-update.timer
systemctl restart swimdeck
curl -fs --retry 15 --retry-delay 1 --retry-connrefused http://127.0.0.1/api/health >/dev/null
echo
echo "Done. Restart with: sudo reboot"
