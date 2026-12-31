# App Store Connect に、次に公開するバージョンを作る。
#
# spaceship の ensure_version! は使わない。公開前のバージョンがあると、
# 新しく作らずに、そのバージョンの番号を書き換えてしまう。
class VersionCreator
  class Failed < StandardError; end

  PLATFORM = 'IOS'.freeze
  NUMBER_FORMAT = /\A(0|[1-9][0-9]*)(\.(0|[1-9][0-9]*)){2}\z/
  # ここに無い状態は、知らない状態も含めて「公開前」とみなして止める。
  PUBLISHED_STATES = %w[READY_FOR_DISTRIBUTION REPLACED_WITH_NEW_VERSION].freeze
  # fastlane/Deliverfile の automatic_release(true) と同じ。
  RELEASE_TYPE = 'AFTER_APPROVAL'.freeze

  def self.validate_number!(number)
    return if NUMBER_FORMAT.match?(number.to_s)

    raise Failed, "バージョン番号の形が違います: #{number.to_s.inspect}（1.2.0 のように、数字 3 つを . でつないでください）"
  end

  def initialize(app:, client:, out: $stdout)
    @app = app
    @client = client
    @out = out
  end

  def create(number)
    self.class.validate_number!(number)
    published, unpublished = versions.partition { |version| PUBLISHED_STATES.include?(version.app_version_state) }
    latest = published.max_by { |version| Gem::Version.new(version.version_string) }
    @out.puts "公開済み: #{describe([latest].compact)}"
    @out.puts "公開前: #{describe(unpublished)}"
    ensure_creatable!(number, latest, unpublished)

    created = post(number)
    @out.puts "作成しました: #{describe([created])}"
    ensure_automatic_release!(created)
  end

  private

  def versions
    @app.get_app_store_versions(filter: { platform: PLATFORM }, includes: nil)
  end

  def describe(versions)
    return 'なし' if versions.empty?

    versions.map { |version| "#{version.version_string} (#{version.app_version_state || '状態が不明'})" }.join(', ')
  end

  def ensure_creatable!(number, latest, unpublished)
    unless unpublished.empty?
      raise Failed, "まだ公開されていないバージョンがあるため、作れません: #{describe(unpublished)}"
    end
    return if latest.nil? || Gem::Version.new(number) > Gem::Version.new(latest.version_string)

    raise Failed, "#{number} は、公開済みの #{latest.version_string} より大きくありません。"
  end

  def post(number)
    attributes = { versionString: number, platform: PLATFORM, releaseType: RELEASE_TYPE }
    @client.post_app_store_version(app_id: @app.id, attributes: attributes).first
  end

  def ensure_automatic_release!(version)
    return if version.release_type == RELEASE_TYPE

    raise Failed, "バージョンはできましたが、公開の方法が自動になっていません（#{version.release_type}）。" \
                  'App Store Connect の画面で直してください。'
  end
end
