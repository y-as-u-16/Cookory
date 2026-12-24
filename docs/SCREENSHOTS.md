# App Store 掲載画像の作り方

## 1. スクリーンショットを撮る

デモデータは `-seedDemoData` でアプリが自前で投入する（`DemoDataSeeder`）。
実データがある端末では投入しないため、**シミュレータを消してから撮る**。
料理名とメモは、アプリの表示言語に合わせて日本語か英語になる。

```bash
# 日本語
xcrun simctl shutdown <device-id>; xcrun simctl erase <device-id>
xcodebuild test -project Cookory.xcodeproj -scheme Cookory \
  -destination 'platform=iOS Simulator,id=<device-id>' \
  -only-testing:CookoryUITests/ScreenshotTests \
  -testLanguage ja -testRegion JP -resultBundlePath /tmp/shots-ja.xcresult

# 英語。消し直さないと日本語のデモデータが残る
xcrun simctl shutdown <device-id>; xcrun simctl erase <device-id>
xcodebuild test -project Cookory.xcodeproj -scheme Cookory \
  -destination 'platform=iOS Simulator,id=<device-id>' \
  -only-testing:CookoryUITests/ScreenshotTests \
  -testLanguage en -testRegion US -resultBundlePath /tmp/shots-en.xcresult
```

xcresult から PNG を取り出して名前を戻す:

```bash
xcrun xcresulttool export attachments \
  --path /tmp/shots-ja.xcresult --output-path /tmp/ex-ja

mkdir -p /tmp/shots-ja && cd /tmp/ex-ja
for f in *.png; do
  NAME=$(grep -A5 "\"$f\"" manifest.json | grep -oE '[0-9]{2}-[a-z-]+' | head -1)
  [ -n "$NAME" ] && cp "$f" "/tmp/shots-ja/$NAME.png"
done
```

## 2. キャッチコピーを合成する

```bash
swift tools/appstore/compose-screenshots.swift /tmp/shots-ja fastlane/screenshots/ja ja
swift tools/appstore/compose-screenshots.swift /tmp/shots-en fastlane/screenshots/en-US en
```

出力は 1320×2868（App Store 6.9インチ必須サイズ）、アルファ無し。
App Store Connect はアルファ付き PNG を拒否するため、書き出し前に落としている。

## デモデータの料理写真

写真は `tools/appstore/demo-photos/` に置く。どれも ChatGPT で生成した画像で、
実際に撮影した写真ではない。

**写真はアプリに同梱しない。** Debug ビルドが Mac 上のファイルを直接読むため、
シミュレータでだけ動く（実機では投入に失敗する）。`Cookory/` 配下に写真を置くと
自動で同梱されるので、`scripts/check-architecture.sh` が検出して落とす。

どの写真をどの記録に使うかは `Cookory/App/Demo/DemoEntry.swift` が持つ。

### 写真を足す・差し替える

1. 下のプロンプトを元に ChatGPT で生成し、PNG を保存する
2. JPEG に変換する。生成元の証明情報（C2PA）などのメタデータも落ちる

   ```bash
   sips -s format jpeg -s formatOptions 80 <元の画像>.png \
     --out tools/appstore/demo-photos/<名前>.jpg
   ```

3. `DemoEntry.all` の `photoNames` に名前を書く。過不足があるとテストが落ちる

git は消した画像も履歴に残すため、差し替えるたびにリポジトリが大きくなる。
何度も作り直すときは、確定した 1 枚だけをコミットする。

### 使ったプロンプト

2026-12-24 に、1 つの会話の中で上から順に生成した。別カットは直前の画像を
手がかりにするため、同じ会話で続けて頼む。

共通の指定（別カットの `karaage-3-b`・`karaage-3-c`・`keema-curry-b` を除く。
唐揚げの 3 回分は、言い回しが少し違う）:

> 斜め上からの近めの構図で料理が画面の7割ほどを占め、小さなサムネイルでも（料理名）と
> 分かるように。明るい木のテーブル、（光）、家でスマホで撮った本物らしい雰囲気。
> 文字、ロゴ、人物、手は入れない。

| ファイル | 料理ごとの指定 | 光 |
|---|---|---|
| `karaage-3-a` | 白い丸皿に、カリッと濃いきつね色に揚がった唐揚げを6〜7個、こんもり盛り、レタスとくし切りレモンを添える。片栗粉の白っぽい衣が少し残る、手作りらしい不揃いな形。レストランの広告のような演出や過度なぼかしはしない | 夕食どきの自然な室内光 |
| `karaage-3-b` | この写真とまったく同じ皿・同じ唐揚げ・同じ食卓を、別の角度から撮った2枚目の写真。真上から見下ろした構図で、皿全体が入る。唐揚げの数や色、レタスとレモンは同じ | 同じ室内光 |
| `karaage-3-c` | 同じ皿・同じ唐揚げ・同じ食卓の3枚目の写真。低めの斜め横から寄った構図で、手前の1個だけ半分に割って、中まで火の通った白くジューシーな鶏肉の断面が見える。奥に残りの唐揚げとレタス、レモン | 同じ室内光 |
| `karaage-2` | 同じ人が2週間ほど前に作った別の回の唐揚げ。皿は薄いグレーの丸皿に変え、唐揚げは5個。醤油の下味が濃くて全体に茶色が濃く、衣は薄めで少しべたっとしている。千切りキャベツを添え、レモンはなし。まずまずの出来で、おいしそうではある | 夜の室内光 |
| `karaage-1` | 同じ人が1か月半ほど前、まだ慣れていない頃に作った唐揚げ。青い縁の丸皿に、唐揚げが5個。大きさがばらばらで、揚げ色は薄い黄土色とこげ茶のむらがあり、衣がところどころはがれている。盛り付けも素朴で、付け合わせはミニトマト2個だけ。失敗というほどではなく、ちゃんと食べられそうな家庭料理 | 少し暗めの夜の室内光 |
| `keema-curry-a` | 浅めの白い丸い深皿に、ごはんと汁気の少ないひき肉のキーマカレー、中央に卵黄を1個のせ、刻んだパセリを少し散らす | 昼の窓からの自然光 |
| `keema-curry-b` | このキーマカレーとまったく同じ皿・同じ食卓の別カット。低めの斜め横から寄った構図で、卵黄が少し崩れてとろりと流れ、ひき肉の粒がよく見える。皿の横に木のスプーンを1本置く | 同じ昼の自然光 |
| `nikujaga` | 藍色の和風の深鉢に、大きめのじゃがいも、人参、薄切りの牛肉、玉ねぎ、結びしらたき、絹さやえんどう。煮汁がしみてつやがある | 夕食どきの室内光 |
| `salmon-foil` | 白い皿の上でアルミホイルを開いたところ。中に身の厚いピンク色の鮭の切り身、しめじとえのき、玉ねぎ、溶けかけの小さなバター、小ねぎ | 夕食どきの室内光 |
| `dashimaki` | 素朴な長方形の和皿に、切り分けただし巻き玉子が5切れ。渦巻きの断面が見え、巻きが少し崩れて形が不揃いで、薄い焼き色がある。大根おろしを少し添える | 朝の窓からの自然光 |
| `tonjiru` | 木の汁椀に、豚バラ肉、大きめに切った大根・人参・ごぼう、こんにゃく、豆腐が具だくさんに入った味噌の汁物。刻んだ小ねぎを散らす | 夕食どきの室内光 |
| `hamburg-steak` | 白い丸皿に、手ごねらしい少しいびつな厚めのハンバーグ1個、つやのある手作りデミグラスソース、付け合わせにブロッコリーと人参のグラッセ、粉ふきいも | 夕食どきの室内光 |
| `buri-daikon` | 土ものの茶色い和風の浅鉢に、照りのあるぶりの切り身2切れと、煮汁がしみて飴色になった厚い輪切りの大根3切れ、針しょうがを少しのせる | 夕食どきの室内光 |

どれも「正方形（1:1）」を指定し、文字・ロゴ・人物・手を入れないよう頼んだ。

## 素材の置き場所

| 対象 | 場所 | git |
|---|---|---|
| 掲載テキスト | `fastlane/metadata/` | 追跡する |
| スクリーンショット | `fastlane/screenshots/` | 除外（サイズが大きい） |
| デモデータの料理写真 | `tools/appstore/demo-photos/` | 追跡する |
| 審査担当者向け連絡先 | `fastlane/metadata/review_information/` | **除外（個人情報）** |

**パブリックリポジトリのため、氏名・電話番号・メールアドレスは追跡しない。**
`review_information/` に置いた内容は App Store Connect の画面から手で入れる。

## 撮影時の落とし穴

### デモデータが入らない

`DemoDataSeeder` は既に記録があると何もしない。前回の撮影データが残っていると
古い画像のまま撮れてしまうため、必ず `simctl erase` してから撮る。

写真が 1 枚でも読めないと、何も投入せずにエラー画面になる。どの写真かは、
端末を起動したままログで確かめる:

```bash
xcrun simctl spawn <device-id> log show --last 5m \
  --predicate 'subsystem == "Cookory"'
```

### 遷移したつもりで遷移していない

図鑑から詳細画面へのタップは、遷移先にしか無い要素（`dishCookCount`）で
確認している。戻るボタンやナビゲーションバーは図鑑にも存在するため、
それらで確認すると失敗を検出できない。

### シミュレータが不安定

`Application failed preflight checks` や `server died` は端末側の問題で、
コードの誤りではない。`simctl erase` してから再実行する。

## ASC の画面でしか設定できないもの

fastlane では入らないため、初回は手で設定する。

- プライマリカテゴリ（フード＆ドリンク）
- コンテンツ配信権
- アプリのプライバシー（データを収集していません）
- 価格（無料）と配信国
- 年齢制限の質問票（すべて「なし」→ 4+）
- DSA トレーダーステータス（個人開発なら非トレーダー）
- 審査担当者向けの連絡先
- ビルドの選択

## 3. App Store Connect へ登録する

### 認証情報

```bash
export APP_STORE_CONNECT_KEY_ID="..."
export APP_STORE_CONNECT_ISSUER_ID="..."
export APP_STORE_CONNECT_API_KEY="$(cat /path/to/AuthKey_XXXX.p8)"
```

### 掲載テキスト

```bash
bundle exec fastlane upload_text_only
```

### スクリーンショット

```bash
bundle exec ruby tools/appstore/sync_screenshots.rb
```

**fastlane の `deliver` でスクショを送らないこと。** `overwrite_screenshots` は
削除直後にアップロードを始めるため、ASC 側の反映が間に合わず「アップロード
されていない」と誤判定してリトライし、毎回二重に登録される。

`sync_screenshots.rb` は 削除 → 0 枚になるまで待機 → アップロード → 検証 を
順に行うため、この問題が起きない。
