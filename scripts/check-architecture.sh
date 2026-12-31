#!/usr/bin/env bash
#
# Enforces the dependency rules in docs/ARCHITECTURE.md.
# docs/ARCHITECTURE.md の依存方向ルールを機械的に検証する。
#
# A written rule that nothing checks is a rule that decays. This script is the
# executable half of the architecture document.
# 検証されない規約は必ず腐る。本スクリプトは設計書の実行可能な半身である。
#
# Usage: ./scripts/check-architecture.sh

set -uo pipefail

violations=0

fail() {
  echo "::error file=$1,line=$2::$3"
  violations=$((violations + 1))
}

# --- Rule 9 / 76: Domain must not import frameworks ------------------------
# Domain はフレームワークに依存してはならない（ARCHITECTURE.md 第9・76条）
FORBIDDEN_IN_DOMAIN='^import (SwiftUI|SwiftData|UIKit|PhotosUI|Supabase|StoreKit|Combine)$'

if [ -d Cookory/Domain ]; then
  while IFS=: read -r file line _; do
    [ -z "$file" ] && continue
    fail "$file" "$line" "Domain must not import UI/persistence frameworks (ARCHITECTURE.md #9, #76) / Domain 層はフレームワークを import できません"
  done < <(grep -rnE "$FORBIDDEN_IN_DOMAIN" Cookory/Domain --include='*.swift' 2>/dev/null)
fi

# --- Rule 10: Domain entities must not be SwiftData models -----------------
# Domain Entity に @Model を付けてはならない（ARCHITECTURE.md 第10条）
if [ -d Cookory/Domain ]; then
  while IFS=: read -r file line _; do
    [ -z "$file" ] && continue
    fail "$file" "$line" "Domain entities must not be @Model (ARCHITECTURE.md #10) / Domain Entity に @Model は使えません"
  done < <(grep -rn '@Model' Cookory/Domain --include='*.swift' 2>/dev/null)
fi

# --- Rule 7 / 28: Views must not query SwiftData directly ------------------
# View から SwiftData を直接触らない（ARCHITECTURE.md 第7・28条）
if [ -d Cookory/Features ]; then
  while IFS=: read -r file line _; do
    [ -z "$file" ] && continue
    fail "$file" "$line" "Features must not use @Query/ModelContext directly (ARCHITECTURE.md #7, #28) / Feature 層で SwiftData を直接操作しないでください"
  done < <(grep -rnE '@Query|ModelContext|FetchDescriptor' Cookory/Features --include='*.swift' 2>/dev/null)
fi

# --- Rule 5 / 74: No screen-scoped repositories ----------------------------
# 画面単位の Repository は禁止（ARCHITECTURE.md 第5・74条）
SCREEN_REPOS='(Home|Calendar|Cookbook|Memory|Search|Settings|Capture|Onboarding|DishDetail)Repository'

while IFS=: read -r file line _; do
  [ -z "$file" ] && continue
  fail "$file" "$line" "Repositories are per aggregate, not per screen (ARCHITECTURE.md #5, #74) / Repository は画面単位ではなく集約単位です"
done < <(grep -rnE "protocol +$SCREEN_REPOS" Cookory --include='*.swift' 2>/dev/null)

# --- Rule 9: Data and Domain must not depend on Features -------------------
# Data・Domain は Features に依存してはならない（ARCHITECTURE.md 第9条）
#
# Single-target builds need no import, so the compiler stays silent about this
# direction. Checking import lines alone misses it entirely.
# 単一ターゲットでは import が要らないため、コンパイラはこの逆流に沈黙する。
# import 文だけを見る検査では検出できない。
if [ -d Cookory/Features ]; then
  FEATURE_TYPES=$(grep -rhoE '^(struct|enum|final class|protocol) +[A-Za-z_][A-Za-z0-9_]*' \
    Cookory/Features --include='*.swift' 2>/dev/null | awk '{print $NF}' | sort -u | paste -sd'|' -)

  if [ -n "$FEATURE_TYPES" ]; then
    for layer in Data Domain; do
      [ -d "Cookory/$layer" ] || continue
      while IFS=: read -r file line _; do
        [ -z "$file" ] && continue
        fail "$file" "$line" "$layer must not reference types defined in Features (ARCHITECTURE.md #9) / $layer 層は Features 層の型を参照できません"
      done < <(grep -rnE "\b($FEATURE_TYPES)\b" "Cookory/$layer" --include='*.swift' 2>/dev/null)
    done
  fi
fi

# --- Rule: LocalImageStorage must not hold a FileManager -------------------
# LocalImageStorage は FileManager を保持してはならない
#
# save is nonisolated and runs concurrently; FileManager instance methods are
# not thread-safe, so a shared instance corrupts writes (PR #78). The race is
# probabilistic and does not surface in tests, so guard the shape instead.
# save は nonisolated で並行に走る。FileManager のインスタンスメソッドは
# スレッドセーフではなく、共有すると書き込みが壊れる（PR #78）。競合は確率的で
# テストでは再現しないため、形を検査して守る。
STORAGE=Cookory/Data/ImageStorage/LocalImageStorage.swift

if [ -f "$STORAGE" ]; then
  while IFS=: read -r file line _; do
    [ -z "$file" ] && continue
    fail "$file" "$line" "LocalImageStorage must create a FileManager per call, not hold one (PR #78) / FileManager は呼び出しごとに作ります。保持すると並行保存で書き込みが壊れます"
  done < <(grep -HnE '(var|let) +[A-Za-z_][A-Za-z0-9_]* *: *FileManager *=|(var|let) +[A-Za-z_][A-Za-z0-9_]* *= *FileManager\(\)' "$STORAGE" 2>/dev/null)
fi

# --- Rule: Demo code and photos must stay out of the shipped app -----------
# デモ用のコードと写真を配布用アプリに入れない（#88）
#
# DemoDataSeeder embeds #filePath, which would leak a local path from a
# Release binary, and anything placed under Cookory/ is bundled automatically.
# DemoDataSeeder は #filePath を埋め込むため、Release に残ると手元のパスが漏れる。
# また Cookory/ 配下に置いたファイルは自動でアプリに同梱される。
if [ -d Cookory/App/Demo ]; then
  while IFS= read -r file; do
    [ "$(head -n 1 "$file")" = '#if DEBUG' ] && [ "$(tail -n 1 "$file")" = '#endif' ] && continue
    fail "$file" 1 "Demo code must be wrapped in #if DEBUG ... #endif (#88) / デモ用のコードはファイル全体を #if DEBUG で囲んでください"
  done < <(find Cookory/App/Demo -name '*.swift')
fi

while IFS= read -r file; do
  fail "$file" 1 "Photos under Cookory/ are bundled into the app; keep demo photos in tools/appstore/demo-photos (#88) / Cookory/ 配下の写真はアプリに同梱されます。tools/appstore/demo-photos に置いてください"
done < <(find Cookory -path Cookory/Assets.xcassets/AppIcon.appiconset -prune -o -type f \
  \( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' -o -iname '*.webp' -o -iname '*.heic' \) -print)

# --- Rule: Photo pickers must use the shared library -----------------------
# 写真選びは photoLibrary: .shared() を指定する（#119）
#
# Without it itemIdentifier is always nil and duplicate detection silently
# stops working. Tests use stubs and cannot catch it.
# 省くと itemIdentifier が常に nil になり、二重取り込みの防止が黙って止まる。
# テストは代役を使うため気づけない。
while IFS= read -r file; do
  grep -qE "photoLibrary: *\.shared\(\)" "$file" && continue
  fail "$file" 1 "photosPicker must set photoLibrary: .shared() to detect duplicates (#119) / 二重取り込みを防ぐため photosPicker に photoLibrary: .shared() を指定してください"
done < <(grep -rlE '[pP]hotosPicker\(' Cookory --include='*.swift')

# --- Rule: Ad SDKs stay inside Cookory/App/Ads -----------------------------
# 広告の SDK に触れてよいのは Cookory/App/Ads だけ（#142、docs/ADS.md）
#
# Keeps the decision to show ads in one place, and keeps the SDK away from
# photos and records. Matches every import form (@preconcurrency, submodules).
# 出すかどうかの判断が画面に散らばるのを防ぎ、写真や記録を SDK から遠ざける。
AD_SDKS='GoogleMobileAds|UserMessagingPlatform|AppTrackingTransparency|AdSupport'

while IFS=: read -r file line _; do
  [ -z "$file" ] && continue
  fail "$file" "$line" "Ad SDKs may only be used in Cookory/App/Ads (docs/ADS.md) / 広告の SDK は Cookory/App/Ads の外で使えません"
done < <(grep -rnE "^[^/]*\bimport +([a-z]+ +)?($AD_SDKS)\b" Cookory --include='*.swift' 2>/dev/null \
  | grep -v '^Cookory/App/Ads/')

# --- Rule: Ads must not see the user's records -----------------------------
# 広告のコードから、写真や料理の記録を参照しない（#142、docs/ADS.md）
if [ -d Cookory/App/Ads ]; then
  RECORD_TYPES=$(grep -rhoE '^(nonisolated +)?(struct|enum|final class|protocol|actor) +[A-Za-z_][A-Za-z0-9_]*' \
    Cookory/Domain Cookory/Data Cookory/Features --include='*.swift' 2>/dev/null \
    | awk '{print $NF}' | sort -u | paste -sd'|' -)

  while IFS=: read -r file line _; do
    [ -z "$file" ] && continue
    fail "$file" "$line" "Ad code must not reference photos or records (docs/ADS.md) / 広告のコードから写真や記録を参照できません"
  done < <(grep -rnE "\b($RECORD_TYPES|DependencyContainer)\b" Cookory/App/Ads --include='*.swift' 2>/dev/null)
fi

# --- Rule: Ads must start regardless of the number of records --------------
# 広告の準備を、記録の件数で止めない（#155、docs/ADS.md）
#
# App Review rejected a build whose tracking prompt only appeared after the
# first record. The condition would live in RootView, which unit tests do not
# reach, so forbid reading records there.
# 1 件記録するまで追跡の許可画面が出ない版は、審査で指摘された。条件が入るとすれば
# RootView で、ユニットテストが届かないため、記録を読むこと自体を禁じる。
while IFS=: read -r file line _; do
  [ -z "$file" ] && continue
  fail "$file" "$line" "RootView must not read records; ads start with zero records too (#155) / RootView で記録を読まないでください。広告の準備は記録 0 件でも始めます"
done < <(grep -HnE "\b(mealRepository|dishRepository|fetchRecent)\b" Cookory/App/RootView.swift 2>/dev/null)

# --- Result ----------------------------------------------------------------
if [ "$violations" -gt 0 ]; then
  echo ""
  echo "Architecture check failed: $violations violation(s)."
  echo "アーキテクチャ検査に失敗しました: 違反 $violations 件"
  echo "See docs/ARCHITECTURE.md / 詳細は docs/ARCHITECTURE.md を参照してください"
  exit 1
fi

echo "Architecture check passed. / アーキテクチャ検査に合格しました。"
