# 公開前のバージョンの状態を見る、ビルドを差し替える、審査に提出する。
#
#   bundle exec ruby tools/appstore/release.rb status                 調べるだけ
#   bundle exec ruby tools/appstore/release.rb select-build 1.2.0 46  ビルドを差し替える
#   bundle exec ruby tools/appstore/release.rb submit 1.2.0 46        審査に提出する
require_relative 'store_app'
require_relative 'store_gateway'
require_relative 'build_selector'
require_relative 'review_submitter'
require_relative 'release_status'

action, *numbers = ARGV
expected_numbers = { 'status' => 0, 'select-build' => 2, 'submit' => 2 }[action]
abort("使い方: #{$PROGRAM_NAME} status | select-build <バージョン番号> <ビルド番号> | submit <バージョン番号> <ビルド番号>") unless numbers.size == expected_numbers

$stdout.sync = true

begin
  # 鍵を使う前に、番号の間違いで止める。
  ReleaseTarget.validate!(*numbers) unless action == 'status'
  store = StoreGateway.new(app: StoreApp.find)
  case action
  when 'status' then ReleaseStatus.new(store: store).show
  when 'select-build' then BuildSelector.new(store: store).select(*numbers)
  when 'submit' then ReviewSubmitter.new(store: store).submit(*numbers)
  end
rescue ReleaseTarget::Failed => e
  abort("\n#{e.message}")
end

puts "\n完了しました。"
