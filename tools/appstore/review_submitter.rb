require_relative 'release_target'

# 公開前のバージョンを審査に提出する。差し戻しのあとは、前の提出をそのまま送り直す。
#
# fastlane の submit_for_review は使わない。差し戻された提出が残っていると
# 「進行中」とみなして止まり、再提出できない。
class ReviewSubmitter
  Failed = ReleaseTarget::Failed

  # READY_FOR_REVIEW は、提出の途中で止まり、下書きに入ったままの状態。
  SUBMITTABLE_STATES = [*ReleaseTarget::EDITABLE_STATES, 'READY_FOR_REVIEW'].freeze
  FINISHED = 'COMPLETE'.freeze
  DRAFT = 'READY_FOR_REVIEW'.freeze
  REJECTED = 'UNRESOLVED_ISSUES'.freeze
  SUBMITTED_STATES = %w[WAITING_FOR_REVIEW IN_REVIEW].freeze
  REMOVED_ITEM = 'REMOVED'.freeze
  REJECTED_ITEM = 'REJECTED'.freeze
  READY_ITEM = 'READY_FOR_REVIEW'.freeze

  def initialize(store:, out: $stdout, attempts: 10, interval: 15)
    @store = store
    @out = out
    @attempts = attempts
    @interval = interval
  end

  def submit(version_number, build_number)
    ReleaseTarget.validate!(version_number, build_number)
    target = ReleaseTarget.new(store: @store)
    version = target.version(version_number, states: SUBMITTABLE_STATES)
    build = target.build(build_number, version_number)
    ensure_attached!(version, build)
    ensure_export_compliance!(build)
    submission = open_submission
    items = submission ? items_for(submission, version) : []

    @out.puts "提出するもの: #{ReleaseTarget.describe([version])}、ビルド #{build.version}、公開の方法 #{version.release_type}"
    submission = prepare(submission, items, version)
    wait_until_ready(version, build)
    @store.submit(submission.id)
    verify(submission.id)
  end

  private

  def ensure_attached!(version, build)
    return if version.build&.id == build.id

    raise Failed, "付いているビルドは #{ReleaseTarget.build_name(version.build)} で、#{build.version} ではありません。提出していません。"
  end

  def ensure_export_compliance!(build)
    return unless build.uses_non_exempt_encryption.nil?

    raise Failed, "ビルド #{build.version} は、暗号化についての質問に答えていません。App Store Connect の画面で答えてください。"
  end

  def open_submission
    open = @store.submissions.reject { |submission| submission.state == FINISHED }
    return if open.empty?
    return open.first if open.one? && [DRAFT, REJECTED].include?(open.first.state)

    states = open.map { |submission| ReleaseTarget.state_name(submission.state) }.join(', ')
    raise Failed, "終わっていない提出があります（#{states}）。二重に提出しないよう、止めました。"
  end

  def items_for(submission, version)
    items = @store.items(submission.id).reject { |item| item.state == REMOVED_ITEM }
    unless items.all? { |item| item.app_store_version&.id == version.id }
      raise Failed, "提出（#{submission.state}）に、ほかの項目が入っています。App Store Connect の画面で確かめてください。"
    end
    if items.empty? && submission.state == REJECTED
      raise Failed, "差し戻された提出に #{version.version_string} が入っていません。App Store Connect の画面で確かめてください。"
    end

    ensure_known_states!(items)
    items
  end

  def ensure_known_states!(items)
    unknown = items.map(&:state) - [REJECTED_ITEM, READY_ITEM]
    return if unknown.empty?

    states = unknown.map { |state| ReleaseTarget.state_name(state) }.join(', ')
    raise Failed, "提出の中の項目が、送れる状態ではありません（#{states}）。"
  end

  def prepare(submission, items, version)
    if submission.nil?
      submission = @store.create_submission
      @out.puts '新しい提出を作りました。'
    else
      @out.puts "残っている提出（#{submission.state}）を使います。"
    end
    if items.empty?
      @store.add_version(submission_id: submission.id, version_id: version.id)
      @out.puts "提出に #{version.version_string} を入れました。"
    end
    # 差し戻されていない項目に送ると、Apple がエラーを返す。
    items.select { |item| item.state == REJECTED_ITEM }.each do |item|
      @store.resolve_item(item.id)
      @out.puts '差し戻された項目を「解決済み」にしました。'
    end
    submission
  end

  # 状態が変わらなくても、fastlane と同じく提出を試す。早すぎれば Apple が断る。
  def wait_until_ready(version, build)
    @attempts.times do |count|
      latest = @store.version(version.id)
      ensure_attached!(latest, build)
      return if latest.app_version_state == DRAFT

      pause("バージョンの準備を待っています（#{ReleaseTarget.state_name(latest.app_version_state)}）", count)
    end
  end

  def verify(submission_id)
    state = nil
    @attempts.times do |count|
      state = @store.submission(submission_id).state
      return @out.puts("提出しました: #{state}") if SUBMITTED_STATES.include?(state)

      pause("提出の反映を待っています（#{ReleaseTarget.state_name(state)}）", count)
    end
    raise Failed, "提出を送りましたが、受け付けられたかを確かめられません（#{ReleaseTarget.state_name(state)}）。check で確かめてください。"
  end

  def pause(message, count)
    return if count == @attempts - 1

    @out.puts "  #{message}"
    sleep @interval
  end
end
