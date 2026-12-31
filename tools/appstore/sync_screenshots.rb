# App Store Connect のスクリーンショットを fastlane/screenshots/ の内容に置き換える。
#
# fastlane の deliver は使わない。overwrite_screenshots がアップロード直後に
# 「反映されていない」と誤判定してリトライし、毎回二重に登録してしまうため。
#
#   bundle exec ruby tools/appstore/sync_screenshots.rb          置き換える
#   bundle exec ruby tools/appstore/sync_screenshots.rb --check  調べるだけ
require_relative 'screenshot_sync'
require_relative 'store_app'

abort("使い方: #{$PROGRAM_NAME} [--check]") unless [[], ['--check']].include?(ARGV)

$stdout.sync = true

begin
  folder = ScreenshotFolder.new
  # 鍵を使う前に、画像の不足で止める。
  folder.validate!

  sync = ScreenshotSync.new(app: StoreApp.find, folder: folder)
  ARGV.include?('--check') ? sync.check : sync.run
rescue ScreenshotFolder::Invalid, ScreenshotSync::Failed => e
  abort("\n#{e.message}")
end

puts "\n完了しました。"
