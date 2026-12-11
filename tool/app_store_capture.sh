#!/usr/bin/env bash
# App Store screenshot + screen recording helper (iOS Simulator).
#
# Pehle app us simulator par chalao:
#   flutter run -d "<Simulator name>"
# Phir:
#   bash tool/app_store_capture.sh "<Simulator name>" [--record] [--out DIR]
#
# Examples:
#   bash tool/app_store_capture.sh "iPhone 17 Pro" --record
#   bash tool/app_store_capture.sh "iPad Pro 13-inch (M4)" --record
#
# Script har screenshot se pehle prompt karega. Aap app mein wo screen kholo
# (splash/login nahi), phir Enter dabao. "s" likho to skip.

set -euo pipefail

if [[ $# -lt 1 ]]; then
  echo "Usage: bash tool/app_store_capture.sh \"<Simulator name>\" [--record] [--out DIR]"
  exit 1
fi

DEVICE_NAME="$1"
shift

RECORD=0
OUT_ROOT="store_captures"
while [[ $# -gt 0 ]]; do
  case "$1" in
    --record) RECORD=1 ;;
    --out)
      OUT_ROOT="${2:?--out ke baad folder path do}"
      shift
      ;;
    *)
      echo "Unknown option: $1"
      exit 1
      ;;
  esac
  shift
done

UDID="$(xcrun simctl list devices available \
  | grep -F "$DEVICE_NAME (" \
  | head -n 1 \
  | grep -oE '[0-9A-F]{8}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{12}' || true)"

if [[ -z "$UDID" ]]; then
  echo "Simulator nahi mila: \"$DEVICE_NAME\""
  echo "Available names ke liye: xcrun simctl list devices available"
  exit 1
fi

OUT_DIR="$OUT_ROOT/${DEVICE_NAME// /_}"
mkdir -p "$OUT_DIR"

# Screens jo App Store ke liye chahiye. Naam aur description aap apne hisaab se badal sakte ho.
SHOTS=(
  "01_projects|Projects / home screen"
  "02_editor|Editor: video par text + sticker, timeline dikhe"
  "03_filter|Filter / Adjust panel khula ho"
  "04_export|Export sheet ya export done screen"
  "05_photo|Photo editor ya collage screen"
)

REC_PID=""

cleanup() {
  if [[ -n "$REC_PID" ]]; then
    kill -INT "$REC_PID" 2>/dev/null || true
    wait "$REC_PID" 2>/dev/null || true
    echo "Recording saved: $OUT_DIR/recording.mp4"
  fi
  xcrun simctl status_bar "$UDID" clear >/dev/null 2>&1 || true
}
trap cleanup EXIT

echo "Simulator boot ho raha hai: $DEVICE_NAME ($UDID)"
xcrun simctl boot "$UDID" 2>/dev/null || true
open -a Simulator --args -CurrentDeviceUDID "$UDID"
xcrun simctl bootstatus "$UDID" -b >/dev/null

# Clean status bar (9:41, full battery, full signal) - App Store style.
xcrun simctl status_bar "$UDID" override \
  --time "9:41" \
  --batteryState charged \
  --batteryLevel 100 \
  --cellularBars 4 \
  --wifiBars 3

if [[ "$RECORD" -eq 1 ]]; then
  xcrun simctl io "$UDID" recordVideo --codec=h264 --force "$OUT_DIR/recording.mp4" >/dev/null 2>&1 &
  REC_PID=$!
  echo "Recording shuru: sab steps karo, script end par recording band karega."
fi

for entry in "${SHOTS[@]}"; do
  name="${entry%%|*}"
  desc="${entry#*|}"
  read -r -p "[$name] $desc -> ready hone par Enter (s = skip): " answer
  if [[ "$answer" == "s" ]]; then
    echo "Skipped: $name"
    continue
  fi
  file="$OUT_DIR/$name.png"
  xcrun simctl io "$UDID" screenshot --type=png "$file"
  size="$(sips -g pixelWidth -g pixelHeight "$file" | awk '/pixel/ {print $2}' | paste -sd x -)"
  echo "Saved: $file ($size)"
done

echo ""
echo "Done. Output folder: $OUT_DIR"
echo "App Store sizes: iPhone 6.3\" = 1206x2622 | iPad 13\" = 2064x2752 | iPad 12.9\" (2nd gen) = 2048x2732"
