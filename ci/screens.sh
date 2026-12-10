#!/usr/bin/env bash
# Installs the built app on a simulator and takes one screenshot per route; FAILS when the app is not running after a
# route opened (a crash), or when the simulator wrote a crash report of the app.
#   UDID=<id> (else iPhone, or DEVICE=ipad) ROUTES=ci/routes-ipad.txt OUT=shots-ipad bash ci/screens.sh
set -euo pipefail
APP=$(find build/Build/Products/Debug-iphonesimulator -maxdepth 1 -name '*.app' | head -1)
BID=com.pharmjeed.ilmminalkitab
UDID=${UDID:-$(bash ci/sim.sh "${DEVICE:-iphone}")}
echo "simulator $UDID"
xcrun simctl list devices | grep -B30 "$UDID" | grep -E "^-- |$UDID" | tail -2
prepare () {
  xcrun simctl boot "$UDID" || true
  xcrun simctl bootstatus "$UDID" -b
  xcrun simctl ui "$UDID" appearance dark
  xcrun simctl status_bar "$UDID" override --time "9:41" --batteryState charged --batteryLevel 100 || true
  xcrun simctl install "$UDID" "$APP"
  sleep 20   # let the simulator settle after booting
}
prepare
# a simulator that refuses to open the app at all is erased and booted again, once
if ! xcrun simctl launch "$UDID" "$BID" -onboarded YES > launch.err 2>&1; then
  sleep 30
  if ! xcrun simctl launch "$UDID" "$BID" -onboarded YES > launch.err 2>&1; then
    echo "the simulator refuses to open the app ($(tail -1 launch.err)): erasing it and booting again"
    xcrun simctl shutdown "$UDID" || true
    xcrun simctl erase "$UDID"
    prepare
  fi
fi
OUT=${OUT:-shots}
ROUTES=${ROUTES:-ci/routes.txt}
mkdir -p "$OUT"
REPORTS=~/Library/Logs/DiagnosticReports
before=$(ls "$REPORTS" 2>/dev/null | grep -c "IlmMinAlKitab" || true)
failed=()
# the simulator's apps are processes of this Mac: is the app's process alive?
running () { pgrep -f "IlmMinAlKitab.app/IlmMinAlKitab" >/dev/null; }
# routes.txt line: name|launch arguments[|seconds to wait before the screenshot, default 5]
shot () {
  local name=$1 wait=$2; shift 2
  xcrun simctl terminate "$UDID" "$BID" >/dev/null 2>&1 || true
  # a freshly booted simulator may refuse the first launches («Waiting on System App»): retry
  local n=0
  until xcrun simctl launch "$UDID" "$BID" "$@" > launch.err 2>&1; do
    n=$((n + 1)); [ "$n" -ge 4 ] && { echo "::error::could not launch the app for $name: $(tail -3 launch.err | tr '
' ' ')"; failed+=("$name"); return 0; }
    sleep 15
  done
  sleep "$wait"
  xcrun simctl io "$UDID" screenshot "$OUT/$name.png" >/dev/null
  if running; then echo "shot $name"; else echo "CRASH $name"; failed+=("$name"); fi
}
while IFS='|' read -r name args wait; do
  [ -z "$name" ] && continue
  # shellcheck disable=SC2086
  shot "$name" "${wait:-${WAIT:-5}}" $args
done < "$ROUTES"
# crash reports of the app (if any), so a blank screenshot can be explained
mkdir -p "$OUT/crashes"
cp "$REPORTS"/*IlmMinAlKitab* "$OUT/crashes/" 2>/dev/null || true
after=$(ls "$REPORTS" 2>/dev/null | grep -c "IlmMinAlKitab" || true)
if [ "${#failed[@]}" -gt 0 ] || [ "$after" -gt "$before" ]; then
  echo "::error::the app stopped on: ${failed[*]:-} (crash reports: $((after - before)))"
  exit 1
fi
echo "all routes opened, no crash"
