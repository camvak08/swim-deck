#!/bin/bash
# 3:30 every morning: newest browser on Sundays, newest box software, then a fresh start.
[ "$(date +%u)" = 7 ] && { apt-get update -q && DEBIAN_FRONTEND=noninteractive apt-get install -y -q --only-upgrade chromium; }
/opt/swimdeck/bin/update.sh || true
code=$(curl -s -m 3 -o /dev/null -w '%{http_code}' http://127.0.0.1/api/idle || true)
if [ "$code" = 409 ]; then echo "A workout is running, so no restart tonight."; else systemctl reboot; fi
