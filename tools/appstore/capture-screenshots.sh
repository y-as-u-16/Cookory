#!/usr/bin/env bash
#
# 掲載画像の元になる画面を撮る。端末の中身をすべて消してから撮影する。
#
# Usage: tools/appstore/capture-screenshots.sh <device-udid> <ja|en> <out-dir>

set -euo pipefail

# ほかのアプリのデータが入った端末を消さないよう、名前がこれで始まる端末だけを使う。
readonly DEVICE_NAME_PREFIX="Cookory-StorePhotos"
readonly SCREENS=(home meal-detail calendar cookbook dish-history)

if [ $# -ne 3 ]; then
  echo "usage: $0 <device-udid> <ja|en> <out-dir>" >&2
  exit 64
fi
readonly udid="$1" language="$2"

case "$language" in
  ja) region="JP" ;;
  en) region="US" ;;
  *) echo "言語は ja か en で指定する: $language" >&2; exit 64 ;;
esac

device_name="$(xcrun simctl list devices -j \
  | jq -r --arg udid "$udid" '.devices[][] | select(.udid == $udid) | .name')"
if [[ "$device_name" != "$DEVICE_NAME_PREFIX"* ]]; then
  echo "撮影専用の端末ではないため中止する: ${device_name:-見つからない}" >&2
  exit 1
fi

mkdir -p "$3"
out_dir="$(cd "$3" && pwd)"
readonly out_dir
# 撮影に失敗したとき、前回の画像を今回のものと取り違えないようにする。
for screen in "${SCREENS[@]}"; do rm -f "$out_dir/$screen.png"; done

cd "$(dirname "$0")/../.."
work_dir="$(mktemp -d)"
trap 'rm -rf "$work_dir"' EXIT

xcrun simctl shutdown "$udid" 2>/dev/null || true
xcrun simctl erase "$udid"
xcrun simctl bootstatus "$udid" -b >/dev/null
xcrun simctl ui "$udid" appearance light
xcrun simctl status_bar "$udid" override \
  --time "9:41" --dataNetwork wifi --wifiMode active --wifiBars 3 \
  --cellularMode active --cellularBars 4 --operatorName "" \
  --batteryState discharging --batteryLevel 100

# 並列テストは端末の複製で動き、上で整えたステータスバーが効かない。
xcodebuild test -quiet -project Cookory.xcodeproj -scheme Cookory \
  -destination "platform=iOS Simulator,id=$udid" \
  -parallel-testing-enabled NO \
  -only-testing:CookoryUITests/ScreenshotTests \
  -testLanguage "$language" -testRegion "$region" \
  -resultBundlePath "$work_dir/shots.xcresult" \
  ${DERIVED_DATA:+-derivedDataPath "$DERIVED_DATA"}

xcrun xcresulttool export attachments \
  --path "$work_dir/shots.xcresult" --output-path "$work_dir/attachments"

# 書き出された名前は「<添付の名前>_<番号>_<UUID>.png」。
jq -r '.[].attachments[] | [.exportedFileName, .suggestedHumanReadableName] | @tsv' \
  "$work_dir/attachments/manifest.json" \
  | while IFS=$'\t' read -r file label; do
      [[ "$label" == *.png ]] || continue
      cp "$work_dir/attachments/$file" "$out_dir/${label%%_*}.png"
      echo "wrote $out_dir/${label%%_*}.png"
    done

for screen in "${SCREENS[@]}"; do
  if [ ! -s "$out_dir/$screen.png" ]; then
    echo "撮れていない画面がある: $screen" >&2
    exit 1
  fi
done
xcrun simctl shutdown "$udid"
