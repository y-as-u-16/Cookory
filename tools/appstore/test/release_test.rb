# ruby tools/appstore/test/release_test.rb
require 'minitest/autorun'
require 'stringio'
require_relative '../build_selector'
require_relative '../review_submitter'
require_relative '../release_status'
require_relative 'fake_release_store'

module ReleaseTestHelper
  BLOCKED_STATES = [
    'ACCEPTED', 'IN_REVIEW', 'PENDING_APPLE_RELEASE', 'PENDING_DEVELOPER_RELEASE', 'PROCESSING_FOR_DISTRIBUTION',
    'READY_FOR_DISTRIBUTION', 'REPLACED_WITH_NEW_VERSION', 'WAITING_FOR_EXPORT_COMPLIANCE', 'WAITING_FOR_REVIEW',
    'SOMETHING_NEW', nil
  ].freeze
  EDITABLE_STATES = %w[PREPARE_FOR_SUBMISSION DEVELOPER_REJECTED REJECTED METADATA_REJECTED INVALID_BINARY].freeze
  BAD_VERSIONS = ['', ' ', nil, '1.1', 'v1.1.0', '1.1.0 ', "1.1.0\n", '１.1.0', '$(id)'].freeze
  BAD_BUILDS = ['', ' ', nil, '0', '046', '4 6', "46\n", '46.1', '-46', '４６', 'latest', '$(id)'].freeze

  def setup
    @out = StringIO.new
    @store = FakeReleaseStore.new
  end

  def assert_stops(*messages, version: '1.1.0', build: '46')
    error = assert_raises(ReleaseTarget::Failed) { run_action(version, build) }
    messages.each { |message| assert_includes error.message, message }
    assert_empty @store.writes
  end
end

# 差し替えと提出のどちらも、同じ条件で止まる。
module SharedStopTests
  def test_stops_when_a_number_is_malformed
    ReleaseTestHelper::BAD_VERSIONS.each { |number| assert_stops('バージョン番号の形が違います', version: number) }
    ReleaseTestHelper::BAD_BUILDS.each { |number| assert_stops('ビルド番号の形が違います', build: number) }
  end

  def test_stops_when_the_version_is_missing
    assert_stops('1.2.0', '1.1.0 (PREPARE_FOR_SUBMISSION)', version: '1.2.0')
  end

  def test_stops_when_the_version_cannot_be_changed
    ReleaseTestHelper::BLOCKED_STATES.each do |state|
      @store.target.app_version_state = state
      assert_stops('1.1.0', state || '状態が不明')
    end
  end

  def test_stops_when_the_build_is_missing
    assert_stops('ビルド 47 がありません', build: '47')
  end

  def test_stops_when_the_build_is_not_ready
    ['PROCESSING', 'FAILED', 'INVALID', nil].each do |state|
      @store.builds_data.last.processing_state = state
      assert_stops('ビルド 46', state || '状態が不明')
    end
  end

  def test_stops_when_the_build_is_expired
    [true, nil].each do |expired|
      @store.builds_data.last.expired = expired
      assert_stops('期限')
    end
  end

  def test_stops_when_the_build_belongs_to_another_version
    @store.builds_data[-1] = @store.build('46', app_version: '1.2.0')
    assert_stops('1.2.0')
  end

  def test_writes_nothing_when_the_store_cannot_be_read
    %i[versions builds].each do |name|
      @store.fail_on = name
      assert_raises(RuntimeError) { run_action('1.1.0', '46') }
      assert_empty @store.writes
    end
  end
end

class BuildSelectorTest < Minitest::Test
  include ReleaseTestHelper
  include SharedStopTests

  def test_attaches_the_build_in_every_editable_state
    EDITABLE_STATES.each do |state|
      setup
      @store.target.app_version_state = state
      run_action('1.1.0', '46')
      assert_equal [[:select_build, 'v-1.1.0', 'b-1.1.0-46']], @store.writes
    end
  end

  def test_shows_the_build_before_and_after
    run_action('1.1.0', '46')
    assert_operator @out.string.index('差し替え前のビルド: 45'), :<, @out.string.index('差し替え後のビルド: 46')
  end

  def test_attaches_the_first_build
    @store.target.build = nil
    run_action('1.1.0', '46')
    assert_includes @out.string, '差し替え前のビルド: なし'
    assert_equal 1, @store.writes.size
  end

  def test_picks_the_build_of_the_version_when_another_version_has_the_same_number
    @store.builds_data.unshift(@store.build('46', app_version: '1.0.0'))
    run_action('1.1.0', '46')
    assert_equal [[:select_build, 'v-1.1.0', 'b-1.1.0-46']], @store.writes
  end

  def test_changes_nothing_when_the_build_is_already_attached
    @store.attach('46')
    run_action('1.1.0', '46')
    assert_empty @store.writes
    assert_includes @out.string, 'もう付いています'
  end

  def test_stops_while_the_version_waits_in_a_draft_submission
    @store.target.app_version_state = 'READY_FOR_REVIEW'
    assert_stops('READY_FOR_REVIEW')
  end

  def test_fails_when_the_change_is_not_reflected
    @store.ignore = :select_build
    error = assert_raises(ReleaseTarget::Failed) { run_action('1.1.0', '46') }
    assert_includes error.message, '45'
    refute_includes @out.string, '差し替え後'
  end

  def test_never_submits
    @store.reject!
    run_action('1.1.0', '46')
    assert_equal [:select_build], @store.writes.map(&:first)
  end

  private

  def run_action(version, build)
    BuildSelector.new(store: @store, out: @out).select(version, build)
  end
end

class ReviewSubmitterTest < Minitest::Test
  SUBMITTED_STATES = %w[WAITING_FOR_REVIEW IN_REVIEW].freeze

  include ReleaseTestHelper
  include SharedStopTests

  def setup
    super
    @store.attach('46')
  end

  def test_submits_for_the_first_time
    EDITABLE_STATES.each do |state|
      setup
      @store.target.app_version_state = state
      run_action('1.1.0', '46')
      assert_equal [[:create_submission], [:add_version, 's1', 'v-1.1.0'], [:submit, 's1']], @store.writes
      assert_includes @out.string, 'WAITING_FOR_REVIEW'
    end
  end

  def test_ignores_finished_submissions
    @store.add_submission('COMPLETE', ['APPROVED'])
    run_action('1.1.0', '46')
    assert_equal [:submit, 's2'], @store.writes.last
  end

  def test_stops_when_another_build_is_attached
    @store.attach('45')
    assert_stops('45', '46')
  end

  def test_stops_when_no_build_is_attached
    @store.target.build = nil
    assert_stops('なし', '46')
  end

  def test_stops_when_export_compliance_is_not_answered
    @store.builds_data.last.uses_non_exempt_encryption = nil
    assert_stops('暗号化')
  end

  def test_resubmits_the_rejected_submission_without_creating_another
    @store.reject!
    run_action('1.1.0', '46')
    assert_equal [[:resolve_item, 's1-i1'], [:submit, 's1']], @store.writes
    assert_equal 1, @store.submissions_data.size
  end

  def test_resubmits_when_the_item_is_already_resolved
    @store.reject!
    @store.items_by_submission['s1'].first.state = 'READY_FOR_REVIEW'
    @store.target.app_version_state = 'READY_FOR_REVIEW'
    run_action('1.1.0', '46')
    assert_equal [[:submit, 's1']], @store.writes
  end

  def test_ignores_items_removed_from_the_submission
    @store.reject!
    @store.items_by_submission['s1'].unshift(FakeReleaseStore::Item.new(id: 'old', state: 'REMOVED'))
    run_action('1.1.0', '46')
    assert_equal [[:resolve_item, 's1-i1'], [:submit, 's1']], @store.writes
  end

  def test_stops_when_a_submission_is_in_progress
    ['WAITING_FOR_REVIEW', 'IN_REVIEW', 'CANCELING', 'COMPLETING', 'SOMETHING_NEW', nil].each do |state|
      setup
      @store.add_submission(state, ['READY_FOR_REVIEW'])
      assert_stops('二重', state || '状態が不明')
    end
  end

  def test_stops_when_several_submissions_are_open
    @store.reject!
    @store.add_submission('READY_FOR_REVIEW')
    assert_stops('UNRESOLVED_ISSUES', 'READY_FOR_REVIEW')
  end

  def test_stops_when_the_open_submission_has_other_items
    %w[READY_FOR_REVIEW UNRESOLVED_ISSUES].each do |state|
      [nil, @store.versions_data.first].each do |other|
        setup
        @store.add_submission(state, ['REJECTED'], version: other)
        assert_stops('ほかの項目')
      end
    end
  end

  def test_stops_when_the_rejected_submission_no_longer_has_the_version
    [[], ['REMOVED']].each do |item_states|
      setup
      @store.add_submission('UNRESOLVED_ISSUES', item_states)
      assert_stops('1.1.0 が入っていません')
    end
  end

  def test_stops_when_the_item_state_is_unexpected
    ['ACCEPTED', 'APPROVED', 'SOMETHING_NEW', nil].each do |state|
      setup
      @store.add_submission('UNRESOLVED_ISSUES', [state])
      assert_stops(state || '状態が不明')
    end
  end

  def test_continues_after_each_failure_without_a_second_submission
    %i[create_submission add_version submit].each do |step|
      setup
      @store.fail_on = step
      assert_raises(RuntimeError) { run_action('1.1.0', '46') }
      refute_includes @store.writes.map(&:first), :submit
      @store.fail_on = nil
      run_action('1.1.0', '46')
      assert_equal 1, @store.submissions_data.size
      assert_equal 1, @store.items_by_submission['s1'].size
      assert_equal 1, @store.writes.count { |name,| name == :submit }
    end
  end

  def test_continues_after_each_failure_of_a_resubmission
    %i[resolve_item submit].each do |step|
      setup
      @store.reject!
      @store.fail_on = step
      assert_raises(RuntimeError) { run_action('1.1.0', '46') }
      @store.fail_on = nil
      run_action('1.1.0', '46')
      assert_equal [[:resolve_item, 's1-i1'], [:submit, 's1']], @store.writes
    end
  end

  def test_running_again_after_success_submits_nothing
    run_action('1.1.0', '46')
    @store.writes.clear
    assert_stops('WAITING_FOR_REVIEW')
  end

  def test_does_not_submit_when_the_build_changes_midway
    @store.before_final_check = ->(store) { store.attach('45') }
    error = assert_raises(ReleaseTarget::Failed) { run_action('1.1.0', '46') }
    assert_includes error.message, '45'
    refute_includes @store.writes.map(&:first), :submit
  end

  def test_keeps_checking_the_build_while_waiting
    checks = 0
    @store.before_final_check = lambda do |store|
      checks += 1
      store.target.app_version_state = checks == 1 ? 'PREPARE_FOR_SUBMISSION' : 'READY_FOR_REVIEW'
      store.attach('45') if checks == 2
    end
    error = assert_raises(ReleaseTarget::Failed) { run_action('1.1.0', '46') }
    assert_includes error.message, '45'
    refute_includes @store.writes.map(&:first), :submit
  end

  def test_waits_until_the_submission_is_accepted
    SUBMITTED_STATES.each do |accepted|
      setup
      states = ['READY_FOR_REVIEW', accepted]
      @store.before_submission_check = ->(store) { store.submissions_data.last.state = states.shift }
      run_action('1.1.0', '46')
      assert_includes @out.string, "提出しました: #{accepted}"
    end
  end

  def test_writes_nothing_when_the_submissions_cannot_be_read
    %i[submissions items].each do |name|
      setup
      @store.reject!
      @store.fail_on = name
      assert_raises(RuntimeError) { run_action('1.1.0', '46') }
      assert_empty @store.writes
    end
  end

  def test_submits_even_if_the_version_state_is_slow_to_change
    @store.before_final_check = ->(store) { store.target.app_version_state = 'PREPARE_FOR_SUBMISSION' }
    run_action('1.1.0', '46')
    assert_equal [:submit, 's1'], @store.writes.last
  end

  def test_fails_when_the_submission_is_not_reflected
    @store.ignore = :submit
    error = assert_raises(ReleaseTarget::Failed) { run_action('1.1.0', '46') }
    assert_includes error.message, '確かめられません'
    refute_includes @out.string, '提出しました'
  end

  def test_shows_what_will_be_submitted
    run_action('1.1.0', '46')
    assert_includes @out.string, 'AFTER_APPROVAL'
  end

  private

  def run_action(version, build)
    ReviewSubmitter.new(store: @store, out: @out, attempts: 2, interval: 0).submit(version, build)
  end
end

class ReleaseStatusTest < Minitest::Test
  include ReleaseTestHelper

  def test_shows_the_version_the_build_and_the_submission
    @store.reject!
    show
    assert_includes @out.string, '1.1.0 (REJECTED)、ビルド 45'
    assert_includes @out.string, '46 (VALID)'
    assert_includes @out.string, 'UNRESOLVED_ISSUES: 1.1.0 (REJECTED)'
    assert_empty @store.writes
  end

  def test_hides_builds_of_other_versions
    @store.builds_data << @store.build('9', app_version: '1.0.0')
    show
    refute_includes @out.string, '9 (VALID)'
  end

  def test_shows_an_expired_build
    @store.builds_data.first.expired = true
    show
    assert_includes @out.string, '45 (VALID、期限切れ)'
  end

  def test_shows_when_there_is_nothing_to_release
    @store.add_submission('COMPLETE', ['APPROVED'])
    @store.versions_data.pop
    show
    assert_includes @out.string, '公開前のバージョン: なし'
    assert_includes @out.string, '終わっていない提出: なし'
  end

  def test_shows_a_version_without_a_build
    @store.target.build = nil
    show
    assert_includes @out.string, 'ビルド なし'
  end

  def test_shows_items_other_than_the_version
    @store.add_submission('READY_FOR_REVIEW', ['READY_FOR_REVIEW'], version: nil)
    @store.add_submission('READY_FOR_REVIEW')
    show
    assert_includes @out.string, 'バージョン以外の項目 (READY_FOR_REVIEW)'
    assert_includes @out.string, 'READY_FOR_REVIEW: 項目なし'
  end

  private

  def show
    ReleaseStatus.new(store: @store, out: @out).show
  end
end
