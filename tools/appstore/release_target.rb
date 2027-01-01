require_relative 'version_creator'

# 公開前のバージョンと、そこに付けるビルドを探す。読むだけで、何も変えない。
class ReleaseTarget
  class Failed < StandardError; end

  BUILD_FORMAT = /\A[1-9][0-9]*\z/
  # ここに無い状態は、知らない状態も含めて止める。
  EDITABLE_STATES = %w[
    PREPARE_FOR_SUBMISSION DEVELOPER_REJECTED REJECTED METADATA_REJECTED INVALID_BINARY
  ].freeze

  def self.validate!(version_number, build_number)
    unless VersionCreator::NUMBER_FORMAT.match?(version_number.to_s)
      raise Failed, "バージョン番号の形が違います: #{version_number.to_s.inspect}（1.2.0 のように、数字 3 つを . でつないでください）"
    end
    return if BUILD_FORMAT.match?(build_number.to_s)

    raise Failed, "ビルド番号の形が違います: #{build_number.to_s.inspect}（46 のように、数字だけで入れてください）"
  end

  def self.unpublished(versions)
    versions.reject { |version| VersionCreator::PUBLISHED_STATES.include?(version.app_version_state) }
  end

  def self.describe(versions)
    return 'なし' if versions.empty?

    versions.map { |version| "#{version.version_string} (#{state_name(version.app_version_state)})" }.join(', ')
  end

  def self.state_name(state) = state || '状態が不明'

  def self.build_name(build) = build&.version || 'なし'

  def initialize(store:)
    @store = store
  end

  def version(number, states:)
    versions = @store.versions
    found = versions.find { |version| version.version_string == number }
    if found.nil?
      raise Failed, "バージョン #{number} がありません。公開前のバージョン: #{self.class.describe(self.class.unpublished(versions))}"
    end
    return found if states.include?(found.app_version_state)

    raise Failed, "いまの状態では変えられません: #{self.class.describe([found])}"
  end

  def build(number, version_number)
    builds = @store.builds(number: number)
    raise Failed, "ビルド #{number} がありません。" if builds.empty?

    found = builds.find { |build| build.app_version == version_number }
    if found.nil?
      raise Failed, "ビルド #{number} は #{version_number} のものではありません（#{builds.map(&:app_version).join(', ')}）。"
    end

    ensure_usable!(found)
    found
  end

  private

  def ensure_usable!(build)
    unless build.processing_state == 'VALID'
      raise Failed, "ビルド #{build.version} は、まだ使えません（#{self.class.state_name(build.processing_state)}）。"
    end
    return if build.expired == false

    raise Failed, "ビルド #{build.version} は期限が切れているか、期限を確かめられません。"
  end
end
