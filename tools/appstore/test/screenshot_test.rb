# ruby tools/appstore/test/screenshot_test.rb
require 'minitest/autorun'
require 'stringio'
require 'tmpdir'
require_relative '../screenshot_sync'

module ScreenshotFixtures
  NAMES = %w[01-a.png 02-b.png].freeze

  def setup
    @root = Dir.mktmpdir
    ScreenshotFolder::LOCALES.each { |locale| NAMES.each { |name| write_png(locale, name) } }
    @folder = ScreenshotFolder.new(@root)
  end

  def teardown
    FileUtils.remove_entry(@root)
  end

  def write_png(locale, name, width: 1320, height: 2868, color: 2)
    dir = File.join(@root, locale)
    FileUtils.mkdir_p(dir)
    header = ScreenshotFolder::PNG_SIGNATURE + [13].pack('N') + 'IHDR' + [width, height, 8, color].pack('NNCC')
    File.binwrite(File.join(dir, name), header)
  end

  def remove_png(locale, name)
    File.delete(File.join(@root, locale, name))
  end
end

class ScreenshotFolderTest < Minitest::Test
  include ScreenshotFixtures

  def test_accepts_usable_images
    @folder.validate!
  end

  def test_accepts_the_images_in_the_repository
    ScreenshotFolder.new.validate!
  end

  def test_rejects_an_image_missing_in_one_locale
    remove_png('en-US', '02-b.png')
    assert_invalid('画像がありません: en-US/02-b.png')
  end

  def test_rejects_an_empty_folder
    FileUtils.rm(Dir.glob(File.join(@root, '*/*.png')))
    assert_invalid('ja の画像が 0 枚')
  end

  def test_rejects_more_images_than_the_store_accepts
    (3..11).each { |n| ScreenshotFolder::LOCALES.each { |locale| write_png(locale, format('%02d.png', n)) } }
    assert_invalid('ja の画像が 11 枚')
  end

  def test_rejects_an_unknown_locale
    write_png('fr-FR', '01-a.png')
    assert_invalid('対象外のフォルダに画像があります: fr-FR')
  end

  def test_rejects_a_file_that_is_not_a_png
    File.write(File.join(@root, 'ja', '01-a.png'), 'not a png, but longer than the header')
    assert_invalid('PNG ではありません: ja/01-a.png')
  end

  def test_rejects_the_wrong_size
    write_png('ja', '01-a.png', width: 100)
    assert_invalid('大きさが 100×2868')
  end

  def test_rejects_an_image_with_alpha
    write_png('ja', '01-a.png', color: 6)
    assert_invalid('アルファ')
  end

  private

  def assert_invalid(message)
    error = assert_raises(ScreenshotFolder::Invalid) { @folder.validate! }
    assert_includes error.message, message
  end
end

# App Store Connect の代わり。spaceship と同じ名前のメソッドだけを持つ。
class FakeStore
  Shot = Struct.new(:file_name, :state, :set) do
    def delete!
      set.store.log << "delete #{file_name}"
      set.shots.delete_if { |shot| shot.equal?(self) } unless set.store.stuck
    end

    def complete? = state == 'COMPLETE'
    def error? = state == 'FAILED'
    def error_messages = ['IMAGE_BROKEN']
  end

  class ShotSet
    attr_reader :store, :screenshot_display_type, :shots

    def initialize(store, names: [], display_type: ScreenshotSync::DISPLAY_TYPE)
      @store = store
      @screenshot_display_type = display_type
      @shots = names.map { |name| Shot.new(name, 'COMPLETE', self) }
    end

    # 本物と同じく、取得した時点の一覧を返す。
    def app_screenshots = shots.dup

    # 本物と同じく、途中で失敗すると処理前の画像が残る。
    def upload_screenshot(path:, wait_for_processing:)
      failed = store.fail_after&.zero?
      store.fail_after -= 1 if store.fail_after&.positive?
      store.log << "upload #{File.basename(path)}"
      shot = Shot.new(File.basename(path), failed ? 'AWAITING_UPLOAD' : store.upload_state, self)
      store.reverse ? shots.unshift(shot) : shots.push(shot)
      raise 'network error' if failed
    end
  end

  Localization = Struct.new(:store, :locale, :sets) do
    def get_app_screenshot_sets = sets

    def create_app_screenshot_set(attributes:)
      ShotSet.new(store, display_type: attributes.fetch(:screenshotDisplayType)).tap { |set| sets << set }
    end
  end

  Version = Struct.new(:version_string, :app_version_state, :get_app_store_version_localizations)

  OTHER_TYPE = 'APP_IPHONE_55'.freeze

  attr_reader :log, :locales
  attr_accessor :state, :stuck, :reverse, :fail_after, :upload_state

  def initialize(locales: ScreenshotFolder::LOCALES, state: 'REJECTED')
    @log = []
    @state = state
    @upload_state = 'COMPLETE'
    @locales = locales.map do |locale|
      Localization.new(self, locale, [ShotSet.new(self, names: ['other.png'], display_type: OTHER_TYPE),
                                      ShotSet.new(self, names: ['old.png'])])
    end
  end

  def get_edit_app_store_version(platform:)
    Version.new('1.1.0', state, locales) if state
  end

  def names(display_type = ScreenshotSync::DISPLAY_TYPE)
    locales.to_h do |loc|
      [loc.locale, loc.sets.find { |set| set.screenshot_display_type == display_type }.shots.map(&:file_name)]
    end
  end
end

class ScreenshotSyncTest < Minitest::Test
  include ScreenshotFixtures

  def test_replaces_the_images_in_order
    store = FakeStore.new
    sync(store).run
    assert_equal({ 'ja' => NAMES, 'en-US' => NAMES }, store.names)
    assert_equal({ 'ja' => ['other.png'], 'en-US' => ['other.png'] }, store.names(FakeStore::OTHER_TYPE))
  end

  def test_creates_the_set_when_there_is_none
    store = FakeStore.new
    store.locales.each { |loc| loc.sets.pop }
    sync(store).run
    assert_equal({ 'ja' => NAMES, 'en-US' => NAMES }, store.names)
  end

  def test_check_changes_nothing
    store = FakeStore.new
    sync(store).check
    assert_empty store.log
  end

  def test_deletes_nothing_when_an_image_is_missing
    remove_png('en-US', '02-b.png')
    assert_untouched(FakeStore.new, ScreenshotFolder::Invalid)
  end

  def test_deletes_nothing_when_the_version_is_not_editable
    assert_untouched(FakeStore.new(state: 'WAITING_FOR_REVIEW'))
    assert_untouched(FakeStore.new(state: nil))
  end

  def test_deletes_nothing_when_a_locale_is_missing
    assert_untouched(FakeStore.new(locales: ['ja']))
  end

  def test_uploads_nothing_until_the_deletion_is_reflected
    store = FakeStore.new
    store.stuck = true
    assert_raises(ScreenshotSync::Failed) { sync(store).run }
    refute(store.log.any? { |line| line.start_with?('upload') })
  end

  def test_can_be_run_again_after_a_failed_upload
    store = FakeStore.new
    store.fail_after = 3
    assert_raises(RuntimeError) { sync(store).run }
    assert_equal({ 'ja' => NAMES, 'en-US' => NAMES }, store.names)
    refute store.locales.last.sets.last.shots.last.complete?

    store.fail_after = nil
    sync(store).run
    assert store.locales.last.sets.last.shots.all?(&:complete?)
    assert_equal({ 'ja' => NAMES, 'en-US' => NAMES }, store.names)
  end

  def test_fails_when_the_registered_order_is_wrong
    store = FakeStore.new
    store.reverse = true
    error = assert_raises(ScreenshotSync::Failed) { sync(store).run }
    assert_includes error.message, '枚数か順番が違います'
  end

  def test_fails_while_an_image_is_still_processing
    store = FakeStore.new
    store.upload_state = 'UPLOAD_COMPLETE'
    error = assert_raises(ScreenshotSync::Failed) { sync(store).run }
    assert_includes error.message, '処理が終わっていない'
  end

  def test_fails_when_apple_cannot_process_an_image
    store = FakeStore.new
    store.upload_state = 'FAILED'
    error = assert_raises(ScreenshotSync::Failed) { sync(store).run }
    assert_includes error.message, 'IMAGE_BROKEN'
  end

  private

  def sync(store)
    ScreenshotSync.new(app: store, folder: @folder, out: StringIO.new, timeout: 0, interval: 0)
  end

  def assert_untouched(store, error = ScreenshotSync::Failed)
    before = store.names
    assert_raises(error) { sync(store).run }
    assert_empty store.log
    assert_equal before, store.names
  end
end
