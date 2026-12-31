require_relative 'screenshot_folder'

# App Store Connect のスクリーンショットを、手元の画像に置き換える。
class ScreenshotSync
  class Failed < StandardError; end

  DISPLAY_TYPE = 'APP_IPHONE_67'.freeze
  # 審査待ち（WAITING_FOR_REVIEW）は、バージョンは取れるが画像を変えられない。
  EDITABLE_STATES = %w[
    PREPARE_FOR_SUBMISSION DEVELOPER_REJECTED REJECTED METADATA_REJECTED INVALID_BINARY
  ].freeze

  def initialize(app:, folder:, out: $stdout, timeout: 600, interval: 10)
    @app = app
    @folder = folder
    @out = out
    @timeout = timeout
    @interval = interval
  end

  # 何も変えない。送れる状態かどうかだけを調べる。
  def check
    @folder.validate!
    version = editable_version
    @out.puts "バージョン: #{version.version_string} (#{version.app_version_state})"
    registered = registered_names
    ScreenshotFolder::LOCALES.each do |locale|
      @out.puts "  [#{locale}] 登録済み #{registered[locale].size} 枚: #{registered[locale].join(', ')}"
      @out.puts "  [#{locale}] 送る画像 #{@folder.names(locale).size} 枚: #{@folder.names(locale).join(', ')}"
    end
  end

  def run
    check
    @out.puts "\n1. 既存のスクリーンショットを削除"
    delete_all
    @out.puts "\n2. 削除の反映を待つ"
    wait_until_empty
    @out.puts "\n3. アップロード"
    upload_all
    @out.puts "\n4. 検証"
    verify
  end

  private

  def editable_version
    version = @app.get_edit_app_store_version(platform: 'IOS')
    raise Failed, '編集できるバージョンがありません。App Store Connect でバージョンを作成してください。' if version.nil?
    return version if EDITABLE_STATES.include?(version.app_version_state)

    raise Failed, "いまの状態（#{version.app_version_state}）では画像を変えられません。"
  end

  # 毎回取り直す。取得済みのオブジェクトには、削除や追加が反映されない。
  def localizations
    found = editable_version.get_app_store_version_localizations.to_h { |loc| [loc.locale, loc] }
    missing = ScreenshotFolder::LOCALES - found.keys
    raise Failed, "App Store Connect に言語がありません: #{missing.join(', ')}" unless missing.empty?

    found.slice(*ScreenshotFolder::LOCALES)
  end

  def screenshot_set(localization)
    localization.get_app_screenshot_sets.find { |set| set.screenshot_display_type == DISPLAY_TYPE }
  end

  def registered_screenshots
    localizations.transform_values { |loc| screenshot_set(loc)&.app_screenshots || [] }
  end

  def registered_names
    registered_screenshots.transform_values { |shots| shots.map(&:file_name) }
  end

  def delete_all
    registered_screenshots.each do |locale, shots|
      shots.each(&:delete!)
      @out.puts "  [#{locale}] 削除 #{shots.size} 件"
    end
  end

  # 削除は即座に反映されない。残ったまま送ると二重に登録される。
  def wait_until_empty
    wait_for('削除の反映') do
      remaining = registered_names.values.sum(&:size)
      "残り #{remaining} 件" unless remaining.zero?
    end
  end

  def upload_all
    localizations.each do |locale, loc|
      set = screenshot_set(loc) ||
            loc.create_app_screenshot_set(attributes: { screenshotDisplayType: DISPLAY_TYPE })
      @folder.paths(locale).each do |path|
        # Apple 側の処理は verify で待つ。spaceship の待ちには時間の上限が無い。
        set.upload_screenshot(path: path, wait_for_processing: false)
        @out.puts "  [#{locale}] #{File.basename(path)} OK"
      end
    end
  end

  def verify
    wait_for('登録の反映') do
      problems = mismatches
      problems.join(' / ') unless problems.empty?
    end
    ScreenshotFolder::LOCALES.each do |locale|
      @out.puts "  [#{locale}] #{@folder.names(locale).size} 枚・順番どおり"
    end
  end

  def mismatches
    registered_screenshots.filter_map do |locale, shots|
      expected = @folder.names(locale)
      actual = shots.map(&:file_name)
      failed = shots.select(&:error?)
      raise Failed, "#{locale} の画像を Apple が処理できませんでした: #{failed.flat_map(&:error_messages).join(', ')}" if failed.any?
      next "#{locale} の枚数か順番が違います（#{actual.join(', ')}）" unless actual == expected

      "#{locale} に処理が終わっていない画像があります" unless shots.all?(&:complete?)
    end
  end

  def wait_for(label)
    deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + @timeout
    loop do
      problem = yield
      return if problem.nil?
      if Process.clock_gettime(Process::CLOCK_MONOTONIC) > deadline
        raise Failed, "#{label}を #{@timeout} 秒待ちましたが終わりません: #{problem}"
      end

      @out.puts "  #{label}を待っています（#{problem}）"
      sleep @interval
    end
  end
end
