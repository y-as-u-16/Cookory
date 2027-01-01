require_relative 'release_target'
require_relative 'review_submitter'

# 公開前のバージョン、付けられるビルド、審査への提出を見せる。何も変えない。
class ReleaseStatus
  def initialize(store:, out: $stdout)
    @store = store
    @out = out
  end

  def show
    versions = ReleaseTarget.unpublished(@store.versions)
    @out.puts '公開前のバージョン: なし' if versions.empty?
    builds = versions.empty? ? [] : @store.builds
    versions.each { |version| show_version(version, builds) }
    show_submissions
  end

  private

  def show_version(version, builds)
    @out.puts "公開前のバージョン: #{ReleaseTarget.describe([version])}、ビルド #{ReleaseTarget.build_name(version.build)}"
    names = builds.select { |build| build.app_version == version.version_string }.map { |build| describe_build(build) }
    @out.puts "  #{version.version_string} のビルド: #{names.empty? ? 'なし' : names.join(', ')}"
  end

  def describe_build(build)
    "#{build.version} (#{ReleaseTarget.state_name(build.processing_state)}#{'、期限切れ' if build.expired})"
  end

  def show_submissions
    submissions = @store.submissions.reject { |submission| submission.state == ReviewSubmitter::FINISHED }
    return @out.puts('終わっていない提出: なし') if submissions.empty?

    @out.puts '終わっていない提出:'
    submissions.each do |submission|
      items = @store.items(submission.id).map { |item| describe_item(item) }
      @out.puts "  #{ReleaseTarget.state_name(submission.state)}: #{items.empty? ? '項目なし' : items.join(', ')}"
    end
  end

  def describe_item(item)
    "#{item.app_store_version&.version_string || 'バージョン以外の項目'} (#{ReleaseTarget.state_name(item.state)})"
  end
end
