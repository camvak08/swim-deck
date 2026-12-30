#!/bin/bash
# Keeps the deck screen open, full screen. If the browser closes or crashes, it comes straight back.
PROFILE="$HOME/.swimdeck-kiosk"
BROWSER=$(command -v chromium || command -v chromium-browser)

# Wait for the box server, which decides between the app and the Wi-Fi setup screen.
until curl -fs -m 2 http://127.0.0.1/api/health >/dev/null; do sleep 1; done

while true; do
  # After a power cut, don't ask about restoring pages.
  sed -i 's/"exited_cleanly":false/"exited_cleanly":true/; s/"exit_type":"[^"]*"/"exit_type":"Normal"/' \
    "$PROFILE/Default/Preferences" 2>/dev/null
  rm -f "$PROFILE"/Singleton*
  "$BROWSER" \
    --user-data-dir="$PROFILE" \
    --kiosk \
    --password-store=basic \
    --autoplay-policy=no-user-gesture-required \
    --no-first-run \
    --noerrdialogs \
    --disable-infobars \
    --disable-session-crashed-bubble \
    --disable-features=Translate,WebRtcPipeWireCamera \
    --overscroll-history-navigation=0 \
    http://127.0.0.1/start
  sleep 3
done
