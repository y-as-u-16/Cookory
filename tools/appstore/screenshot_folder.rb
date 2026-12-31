# App Store Connect へ送る fastlane/screenshots/ の画像。
class ScreenshotFolder
  class Invalid < StandardError; end

  LOCALES = %w[ja en-US].freeze
  WIDTH = 1320
  HEIGHT = 2868
  # App Store Connect が 1 言語・1 サイズに登録できる上限。
  MAX_PER_LOCALE = 10

  PNG_SIGNATURE = "\x89PNG\r\n\x1A\n".b.freeze
  PNG_COLOR_TYPES_WITH_ALPHA = [4, 6].freeze

  def initialize(root = File.expand_path('../../fastlane/screenshots', __dir__))
    @root = root
  end

  def paths(locale)
    images.select { |image| File.dirname(image) == locale }.map { |image| File.join(@root, image) }
  end

  def names(locale)
    paths(locale).map { |path| File.basename(path) }
  end

  def validate!
    problems = folder_problems + images.flat_map { |image| image_problems(image) }
    raise Invalid, problems.join("\n") unless problems.empty?
  end

  private

  def images
    Dir.glob('*/*.png', base: @root).sort
  end

  def folder_problems
    unknown = images.map { |image| File.dirname(image) }.uniq - LOCALES
    unknown.map { |dir| "対象外のフォルダに画像があります: #{dir}" } + count_problems + name_problems
  end

  def count_problems
    LOCALES.filter_map do |locale|
      count = names(locale).size
      "#{locale} の画像が #{count} 枚です（1〜#{MAX_PER_LOCALE} 枚にしてください）" unless (1..MAX_PER_LOCALE).cover?(count)
    end
  end

  def name_problems
    all = LOCALES.flat_map { |locale| names(locale) }.uniq
    LOCALES.flat_map { |locale| (all - names(locale)).map { |name| "画像がありません: #{locale}/#{name}" } }
  end

  def image_problems(image)
    header = File.binread(File.join(@root, image), 26).to_s
    return ["PNG ではありません: #{image}"] unless header.size == 26 && header.start_with?(PNG_SIGNATURE)

    width, height = header[16, 8].unpack('N2')
    problems = []
    problems << "大きさが #{width}×#{height} です（#{WIDTH}×#{HEIGHT} が必要）: #{image}" unless [width, height] == [WIDTH, HEIGHT]
    problems << "透明の情報（アルファ）が入っています: #{image}" if PNG_COLOR_TYPES_WITH_ALPHA.include?(header.getbyte(25))
    problems
  end
end
