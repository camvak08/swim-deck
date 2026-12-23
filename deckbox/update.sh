#!/bin/bash
# Gets the newest box software and phone copy of the app. If the new one doesn't start, goes back.
# (The deck screen itself updates on its own, straight from the website.)
set -euo pipefail
ROOT=/opt/swimdeck
URL="${SWIMDECK_BUNDLE:-https://camvak08.github.io/swim-deck/deckbox.tar.gz}"

healthy() {
  for _ in $(seq 20); do
    curl -fs -m 2 http://127.0.0.1/api/health >/dev/null && return 0
    sleep 1
  done
  return 1
}
use() {
  ln -sfn "$1" "$ROOT/current.new"
  mv -T "$ROOT/current.new" "$ROOT/current"
}

# Never swap the server under a running practice.
if [ -L "$ROOT/current" ] && [ "$(curl -s -m 2 -o /dev/null -w '%{http_code}' http://127.0.0.1/api/idle || true)" = 409 ]; then
  echo "A workout is running. Next time."
  exit 0
fi

tmp=$(mktemp -d "$ROOT/.new.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
curl -fsSL --retry 3 -m 300 "$URL" -o "$tmp/b.tgz"
sum=$(sha256sum "$tmp/b.tgz" | cut -c1-16)
new="$ROOT/v-$sum"
old=$(readlink "$ROOT/current" 2>/dev/null || true)
if [ "$old" = "$new" ]; then echo "Already up to date."; exit 0; fi
if [ -e "$ROOT/bad-$sum" ]; then echo "This version failed here before. Skipping it."; exit 0; fi

mkdir "$tmp/x"
tar -xzf "$tmp/b.tgz" -C "$tmp/x" --no-same-owner
node --check "$tmp/x/server.js"
node --check "$tmp/x/net.js"
test -s "$tmp/x/app/index.html"
chmod -R a+rX "$tmp/x"
rm -rf "$new"
mv "$tmp/x" "$new"
sync
use "$new"

if [ "${1:-}" != --no-restart ]; then
  systemctl restart swimdeck
  if ! healthy; then
    echo "The new version didn't start. Going back."
    touch "$ROOT/bad-$sum"
    if [ -n "$old" ]; then use "$old"; systemctl restart swimdeck; fi
    exit 1
  fi
fi
# Keep the last one to fall back on, drop the rest.
for d in "$ROOT"/v-*; do [ "$d" = "$new" ] || [ "$d" = "$old" ] || rm -rf "$d"; done
echo "Updated to $sum."
