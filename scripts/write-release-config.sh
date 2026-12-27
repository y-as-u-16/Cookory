#!/usr/bin/env bash
# 環境変数の本番 AdMob ID から Config/Release.xcconfig を作る。CD から呼ぶ。
# ID が間違っていてもビルドと配信は成功し、広告が出ないだけで気づけないため、ここで止める。
# 公開ログに残るため、値そのものは表示しない。
set -euo pipefail

cd "$(dirname "$0")/.."

OUTPUT='Config/Release.xcconfig'
TEST_PUBLISHER='ca-app-pub-3940256099942544'

fail() {
  echo "::error::$1"
  exit 1
}

require_id() {
  local name=$1 value=$2 separator=$3
  [ -n "$value" ] || fail "$name が未設定です。GitHub Secrets に登録してください。"
  [[ "$value" =~ ^ca-app-pub-[0-9]+${separator}[0-9]+$ ]] ||
    fail "$name の形が違います。区切りが ${separator} の ID を登録してください。"
  [ "${value%%"$separator"*}" != "$TEST_PUBLISHER" ] ||
    fail "$name が Google のテスト用 ID のままです。"
}

app_id=${ADMOB_APP_ID:-}
banner_unit_id=${ADMOB_BANNER_UNIT_ID:-}

require_id ADMOB_APP_ID "$app_id" '~'
require_id ADMOB_BANNER_UNIT_ID "$banner_unit_id" '/'

[ "${app_id%%'~'*}" = "${banner_unit_id%%/*}" ] ||
  fail "2つの AdMob ID が別々のアカウントのものです。"

printf 'ADMOB_APP_ID = %s\nADMOB_BANNER_UNIT_ID = %s\n' "$app_id" "$banner_unit_id" > "$OUTPUT"
echo "$OUTPUT を作成しました。"
