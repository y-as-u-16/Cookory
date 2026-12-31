# ruby tools/appstore/test/version_test.rb
require 'minitest/autorun'
require 'stringio'
require_relative '../version_creator'

# App Store Connect の代わり。spaceship と同じ名前のメソッドだけを持つ。
class FakeVersionStore
  Version = Struct.new(:version_string, :app_version_state, :release_type)

  # 本物と同じく、一覧は app から、作成は client から呼ぶ。
  App = Struct.new(:store) do
    def id = 'app-id'

    def get_app_store_versions(filter:, includes:)
      raise "iOS 以外の版が混ざります: #{filter}" unless filter == { platform: 'IOS' }
      raise 'network error' if store.fail_on == :list

      store.versions.dup
    end
  end

  Client = Struct.new(:store) do
    def post_app_store_version(app_id:, attributes:)
      raise 'network error' if store.fail_on == :post

      store.posts << [app_id, attributes]
      release_type = store.ignore_release_type ? store.created_release_type : attributes.fetch(:releaseType)
      store.versions << Version.new(attributes.fetch(:versionString), 'PREPARE_FOR_SUBMISSION', release_type)
      [store.versions.last]
    end
  end

  attr_reader :versions, :posts, :app, :client, :ignore_release_type, :created_release_type
  attr_accessor :fail_on

  def initialize(versions)
    @versions = versions.map { |number, state| Version.new(number, state, 'MANUAL') }
    @posts = []
    @app = App.new(self)
    @client = Client.new(self)
  end

  def created_release_type=(type)
    @ignore_release_type = true
    @created_release_type = type
  end
end

class VersionCreatorTest < Minitest::Test
  # 過去の版にも、公開中と同じ READY_FOR_DISTRIBUTION が返る。
  PUBLISHED = [
    ['1.9.0', 'READY_FOR_DISTRIBUTION'],
    ['1.10.0', 'READY_FOR_DISTRIBUTION'],
    ['1.0.3', 'REPLACED_WITH_NEW_VERSION']
  ].freeze

  BLOCKING_STATES = %w[
    ACCEPTED DEVELOPER_REJECTED IN_REVIEW INVALID_BINARY METADATA_REJECTED PENDING_APPLE_RELEASE
    PENDING_DEVELOPER_RELEASE PREPARE_FOR_SUBMISSION PROCESSING_FOR_DISTRIBUTION READY_FOR_REVIEW
    REJECTED WAITING_FOR_EXPORT_COMPLIANCE WAITING_FOR_REVIEW
  ].freeze

  def setup
    @out = StringIO.new
  end

  def test_creates_a_version_released_automatically_after_approval
    store = FakeVersionStore.new(PUBLISHED)
    create(store, '1.11.0')
    assert_equal [['app-id', { versionString: '1.11.0', platform: 'IOS', releaseType: 'AFTER_APPROVAL' }]], store.posts
  end

  def test_creates_the_first_version
    store = FakeVersionStore.new([])
    create(store, '1.0.0')
    assert_equal 1, store.posts.size
    assert_includes @out.string, '公開済み: なし'
  end

  def test_accepts_a_two_digit_first_part
    store = FakeVersionStore.new(PUBLISHED)
    create(store, '10.0.0')
    assert_equal 1, store.posts.size
  end

  def test_shows_the_current_versions_before_creating
    create(FakeVersionStore.new(PUBLISHED), '1.11.0')
    assert_operator @out.string.index('公開済み: 1.10.0'), :<, @out.string.index('作成しました')
    assert_includes @out.string, '公開前: なし'
  end

  def test_stops_when_another_version_is_not_published_yet
    BLOCKING_STATES.each { |state| assert_stops_for_state(state) }
  end

  def test_shows_every_unpublished_version
    store = FakeVersionStore.new(PUBLISHED + [['1.11.0', 'IN_REVIEW'], ['1.12.0', 'REJECTED']])
    error = assert_raises(VersionCreator::Failed) { create(store, '1.13.0') }
    [error.message, @out.string].each { |text| assert_includes text, '1.11.0 (IN_REVIEW), 1.12.0 (REJECTED)' }
  end

  def test_creates_nothing_when_the_versions_cannot_be_read
    store = FakeVersionStore.new(PUBLISHED)
    store.fail_on = :list
    assert_raises(RuntimeError) { create(store, '1.11.0') }
    assert_empty store.posts
  end

  def test_does_not_report_success_when_the_creation_fails
    store = FakeVersionStore.new(PUBLISHED)
    store.fail_on = :post
    assert_raises(RuntimeError) { create(store, '1.11.0') }
    refute_includes @out.string, '作成しました'
  end

  def test_stops_when_the_state_is_unknown
    assert_stops_for_state('SOMETHING_NEW')
    assert_stops_for_state(nil)
  end

  def test_stops_when_the_number_is_malformed
    ['', ' ', nil, '1', '1.11', '1.11.0.1', 'v1.11.0', '1.11.0 ', "1.11.0\n", '1.011.0', '01.11.0', '１.11.0', '1.11.0-beta', '-1.11.0',
     '$(id)'].each do |number|
      store = FakeVersionStore.new(PUBLISHED)
      assert_raises(VersionCreator::Failed, "#{number.inspect} で止まりません") { create(store, number) }
      assert_empty store.posts
    end
  end

  def test_stops_when_the_number_is_not_newer_than_the_published_one
    %w[1.10.0 1.9.1 1.2.0 0.9.0].each do |number|
      store = FakeVersionStore.new(PUBLISHED)
      error = assert_raises(VersionCreator::Failed) { create(store, number) }
      assert_includes error.message, '1.10.0'
      assert_empty store.posts
    end
  end

  def test_treats_a_missing_last_part_as_zero
    store = FakeVersionStore.new([['1.1', 'READY_FOR_DISTRIBUTION']])
    assert_raises(VersionCreator::Failed) { create(store, '1.1.0') }
    assert_empty store.posts
  end

  def test_fails_when_the_created_version_is_not_released_automatically
    ['MANUAL', nil].each do |release_type|
      store = FakeVersionStore.new(PUBLISHED)
      store.created_release_type = release_type
      error = assert_raises(VersionCreator::Failed) { create(store, '1.11.0') }
      assert_includes error.message, '公開の方法が自動になっていません'
    end
  end

  private

  def create(store, number)
    VersionCreator.new(app: store.app, client: store.client, out: @out).create(number)
  end

  def assert_stops_for_state(state)
    store = FakeVersionStore.new(PUBLISHED + [['1.11.0', state]])
    before = store.versions.map(&:to_a)
    error = assert_raises(VersionCreator::Failed, "#{state.inspect} で止まりません") { create(store, '1.12.0') }
    assert_includes error.message, '1.11.0'
    assert_includes @out.string, '公開前: 1.11.0'
    assert_empty store.posts
    assert_equal before, store.versions.map(&:to_a)
  end
end
