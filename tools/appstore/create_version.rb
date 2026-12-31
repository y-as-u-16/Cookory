# App Store Connect に、次に公開するバージョンを作る。審査には出さない。
#
#   bundle exec ruby tools/appstore/create_version.rb 1.2.0
require_relative 'store_app'
require_relative 'version_creator'

abort("使い方: #{$PROGRAM_NAME} <バージョン番号>") unless ARGV.size == 1

$stdout.sync = true

begin
  # 鍵を使う前に、番号の間違いで止める。
  VersionCreator.validate_number!(ARGV.first)
  VersionCreator.new(app: StoreApp.find, client: Spaceship::ConnectAPI).create(ARGV.first)
rescue VersionCreator::Failed => e
  abort("\n#{e.message}")
end

puts "\n完了しました。"
