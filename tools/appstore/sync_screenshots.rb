# App Store Connect のスクリーンショットを fastlane/screenshots/ の内容に置き換える。
#
# fastlane の deliver は使わない。overwrite_screenshots がアップロード直後に
# 「反映されていない」と誤判定してリトライし、毎回二重に登録してしまうため。
#
#   bundle exec ruby tools/appstore/sync_screenshots.rb          置き換える
#   bundle exec ruby tools/appstore/sync_screenshots.rb --check  調べるだけ
require 'spaceship'
require_relative 'screenshot_sync'

APP_IDENTIFIER = 'com.egi-engineer.Cookory'.freeze

abort("使い方: #{$PROGRAM_NAME} [--check]") unless [[], ['--check']].include?(ARGV)

$stdout.sync = true

begin
  folder = ScreenshotFolder.new
  # 鍵を使う前に、画像の不足で止める。
  folder.validate!

  Spaceship::ConnectAPI.token = Spaceship::ConnectAPI::Token.create(
    key_id: ENV.fetch('APP_STORE_CONNECT_KEY_ID'),
    issuer_id: ENV.fetch('APP_STORE_CONNECT_ISSUER_ID'),
    key: ENV.fetch('APP_STORE_CONNECT_API_KEY')
  )
  app = Spaceship::ConnectAPI::App.find(APP_IDENTIFIER)
  abort("アプリが見つかりません: #{APP_IDENTIFIER}") if app.nil?

  sync = ScreenshotSync.new(app: app, folder: folder)
  ARGV.include?('--check') ? sync.check : sync.run
rescue ScreenshotFolder::Invalid, ScreenshotSync::Failed => e
  abort("\n#{e.message}")
end

puts "\n完了しました。"
