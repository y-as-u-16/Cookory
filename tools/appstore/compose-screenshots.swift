import AppKit
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

// App Store 掲載画像を合成する。
//
//   swift tools/appstore/compose-screenshots.swift <撮った画面の場所> <出力先> <ja|en>

/// App Store の 6.9 インチ用のサイズ。撮った画面もこのサイズでなければならない。
let canvas = NSSize(width: 1320, height: 2868)

// MARK: - 掲載する内容

struct Copy {
    let title: String
    let subtitle: String
}

enum Theme {
    case vermilion, yellow, peach, green, cream
}

/// 角丸の正方形に切って端末の外に置く料理写真。位置は左上が原点の中心座標。
struct PhotoTile {
    let photo: String
    let center: NSPoint
    let side: CGFloat
}

struct Shot {
    let screen: String
    let theme: Theme
    let ja: Copy
    let en: Copy
    var photoTiles: [PhotoTile] = []
}

/// 並び順がそのまま掲載順になる。
let shots = [
    Shot(
        screen: "cookbook", theme: .vermilion,
        ja: Copy(title: "作った料理が、\n図鑑になる。", subtitle: "写真で残す、わが家の料理記録"),
        en: Copy(title: "Your cooking,\ncollected.", subtitle: "A photo log of every dish you make"),
        photoTiles: [
            PhotoTile(photo: "keema-curry-a", center: NSPoint(x: 45, y: 680), side: 310),
            PhotoTile(photo: "karaage-3-a", center: NSPoint(x: 1275, y: 600), side: 330),
        ]
    ),
    Shot(
        screen: "dish-history", theme: .yellow,
        ja: Copy(title: "同じ料理が、\n前よりうまくなる。", subtitle: "1回目からの道のりが見える"),
        en: Copy(title: "See every dish\nget better.", subtitle: "Follow it from your very first try")
    ),
    Shot(
        screen: "home", theme: .peach,
        ja: Copy(title: "撮るだけ。\n数秒で記録。", subtitle: "料理名もメモも、あとからでいい"),
        en: Copy(title: "Snap it.\nSaved in seconds.", subtitle: "Add the name and notes later")
    ),
    Shot(
        screen: "meal-detail", theme: .green,
        ja: Copy(title: "評価とコツを、\n次の一皿へ。", subtitle: "うまくいった理由を忘れない"),
        en: Copy(title: "Rate it. Note it.\nNail it next time.", subtitle: "Never forget what made it work")
    ),
    Shot(
        screen: "calendar", theme: .cream,
        ja: Copy(title: "いつ何を作ったか、\nひと目で。", subtitle: "写真が並ぶカレンダー"),
        en: Copy(title: "Your month\nin meals.", subtitle: "A calendar made of your photos")
    ),
]

// MARK: - 色と文字

func color(_ hex: UInt32) -> NSColor {
    NSColor(
        srgbRed: CGFloat(hex >> 16 & 0xFF) / 255,
        green: CGFloat(hex >> 8 & 0xFF) / 255,
        blue: CGFloat(hex & 0xFF) / 255, alpha: 1
    )
}

extension Theme {
    /// 朱色はアプリのボタン、ほかは図鑑カードの色に寄せる。
    var gradient: (top: NSColor, bottom: NSColor) {
        switch self {
        case .vermilion: (color(0xDE6540), color(0xB83E22))
        case .yellow: (color(0xFFE08A), color(0xF7C65B))
        case .peach: (color(0xFFD0BC), color(0xF6AE93))
        case .green: (color(0xDCE8A8), color(0xBFD488))
        case .cream: (color(0xFBEBDD), color(0xF1D3BC))
        }
    }

    var ink: NSColor {
        self == .vermilion ? .white : color(0x231815)
    }
}

/// アプリと同じく、英数字は SF Rounded、日本語は丸ゴシックで出す。
func roundedFont(size: CGFloat, weight: NSFont.Weight) -> NSFont {
    let system = NSFont.systemFont(ofSize: size, weight: weight).fontDescriptor
    let descriptor = (system.withDesign(.rounded) ?? system).addingAttributes([
        .cascadeList: [NSFontDescriptor(name: "HiraMaruProN-W4", size: size)],
    ])
    return NSFont(descriptor: descriptor, size: size) ?? .systemFont(ofSize: size, weight: weight)
}

func text(
    _ string: String, size: CGFloat, weight: NSFont.Weight, ink: NSColor, stroke: CGFloat = 0
) -> NSAttributedString {
    let paragraph = NSMutableParagraphStyle()
    paragraph.alignment = .center
    paragraph.lineSpacing = size * 0.1
    return NSAttributedString(string: string, attributes: [
        .font: roundedFont(size: size, weight: weight),
        .foregroundColor: ink,
        .strokeColor: ink,
        // 丸ゴシックは細いウェイトしか無いため、縁取りで太らせる。太くしすぎると「鑑」などがつぶれる。
        .strokeWidth: -stroke,
        .paragraphStyle: paragraph,
    ])
}

// MARK: - 描画

struct Failure: Error, CustomStringConvertible {
    let description: String
}

func loadImage(_ path: String) throws -> CGImage {
    guard let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil),
          let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
        throw Failure(description: "画像を読めない: \(path)")
    }
    return image
}

/// 左上を原点にした枠を、AppKit の左下原点に直す。
func flipped(_ rect: NSRect) -> NSRect {
    NSRect(x: rect.minX, y: canvas.height - rect.maxY, width: rect.width, height: rect.height)
}

/// 描いた文字の下端を返す。
func drawText(_ string: NSAttributedString, top: CGFloat) -> CGFloat {
    let margin: CGFloat = 60
    let width = canvas.width - margin * 2
    let height = ceil(string.boundingRect(
        with: NSSize(width: width, height: 1000), options: .usesLineFragmentOrigin
    ).height)
    string.draw(
        with: flipped(NSRect(x: margin, y: top, width: width, height: height)),
        options: .usesLineFragmentOrigin
    )
    return top + height
}

func fill(_ path: NSBezierPath, _ fillColor: NSColor, shadowBlur: CGFloat, shadowOpacity: CGFloat) {
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowOffset = NSSize(width: 0, height: -shadowBlur * 0.4)
    shadow.shadowBlurRadius = shadowBlur
    shadow.shadowColor = color(0x5A2010).withAlphaComponent(shadowOpacity)
    shadow.set()
    fillColor.setFill()
    path.fill()
    NSGraphicsContext.restoreGraphicsState()
}

func draw(_ image: CGImage, in rect: NSRect, clippedBy path: NSBezierPath) {
    NSGraphicsContext.saveGraphicsState()
    path.addClip()
    NSImage(cgImage: image, size: rect.size)
        .draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1)
    NSGraphicsContext.restoreGraphicsState()
}

/// 端末は下を画面の外へ逃がす。全体を収めると、中の文字が小さくて読めない。
func drawDevice(_ screen: CGImage, top: CGFloat) {
    let screenWidth: CGFloat = 1060
    let bezel: CGFloat = 22
    let screenRadius: CGFloat = 150
    let screenHeight = screenWidth * canvas.height / canvas.width
    let screenRect = flipped(NSRect(
        x: (canvas.width - screenWidth) / 2, y: top + bezel, width: screenWidth, height: screenHeight
    ))
    let bodyRect = screenRect.insetBy(dx: -bezel, dy: -bezel)
    fill(
        NSBezierPath(roundedRect: bodyRect, xRadius: screenRadius + bezel, yRadius: screenRadius + bezel),
        color(0x1C1412), shadowBlur: 70, shadowOpacity: 0.45
    )
    draw(
        screen, in: screenRect,
        clippedBy: NSBezierPath(roundedRect: screenRect, xRadius: screenRadius, yRadius: screenRadius)
    )
}

func drawPhoto(_ tile: PhotoTile, photo: CGImage) {
    let radius = tile.side * 0.16
    let border: CGFloat = 12
    let rect = flipped(NSRect(
        x: tile.center.x - tile.side / 2, y: tile.center.y - tile.side / 2,
        width: tile.side, height: tile.side
    ))
    fill(NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius), .white, shadowBlur: 40, shadowOpacity: 0.4)
    let inner = rect.insetBy(dx: border, dy: border)
    draw(photo, in: inner, clippedBy: NSBezierPath(
        roundedRect: inner, xRadius: radius - border, yRadius: radius - border
    ))
}

/// App Store Connect はアルファ付きの PNG を拒否するため、アルファを持たない場所へ直接描く。
func compose(_ shot: Shot, language: String, screen: CGImage, photos: [CGImage]) throws -> CGImage {
    guard let space = CGColorSpace(name: CGColorSpace.sRGB),
          let context = CGContext(
              data: nil, width: Int(canvas.width), height: Int(canvas.height),
              bitsPerComponent: 8, bytesPerRow: 0, space: space,
              bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
          ) else { throw Failure(description: "描画先を作れない") }
    context.interpolationQuality = .high

    NSGraphicsContext.saveGraphicsState()
    defer { NSGraphicsContext.restoreGraphicsState() }
    NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)

    NSGradient(starting: shot.theme.gradient.top, ending: shot.theme.gradient.bottom)?
        .draw(in: NSRect(origin: .zero, size: canvas), angle: -90)

    let isJapanese = language == "ja"
    let copy = isJapanese ? shot.ja : shot.en
    let ink = shot.theme.ink
    let titleBottom = drawText(
        text(copy.title, size: 124, weight: .heavy, ink: ink, stroke: isJapanese ? 2.5 : 0), top: 120
    )
    let subtitleBottom = drawText(
        text(copy.subtitle, size: 52, weight: .semibold, ink: ink),
        top: titleBottom + 30
    )
    drawDevice(screen, top: subtitleBottom + 70)
    for (tile, photo) in zip(shot.photoTiles, photos) { drawPhoto(tile, photo: photo) }

    guard let image = context.makeImage() else { throw Failure(description: "画像にできない") }
    return image
}

func write(_ image: CGImage, to path: String) throws {
    guard let destination = CGImageDestinationCreateWithURL(
        URL(fileURLWithPath: path) as CFURL, UTType.png.identifier as CFString, 1, nil
    ) else { throw Failure(description: "書き出し先を作れない: \(path)") }
    CGImageDestinationAddImage(destination, image, nil)
    guard CGImageDestinationFinalize(destination) else {
        throw Failure(description: "書き出せない: \(path)")
    }
}

// MARK: - 実行

func run() throws {
    let args = CommandLine.arguments
    guard args.count == 4, ["ja", "en"].contains(args[3]) else {
        throw Failure(description: "usage: compose-screenshots.swift <撮った画面の場所> <出力先> <ja|en>")
    }
    let (sourceDir, outputDir, language) = (args[1], args[2], args[3])
    let photosDir = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().appendingPathComponent("demo-photos").path

    let outputs = shots.enumerated().map { index, shot in
        String(format: "%02d-%@.png", index + 1, shot.screen)
    }
    try FileManager.default.createDirectory(atPath: outputDir, withIntermediateDirectories: true)
    // 登録用のスクリプトは中の PNG をすべて送る。古い画像が混ざったまま掲載されるのを防ぐ。
    let leftovers = try FileManager.default.contentsOfDirectory(atPath: outputDir)
        .filter { !$0.hasPrefix(".") && $0.lowercased().hasSuffix(".png") && !outputs.contains($0) }
    guard leftovers.isEmpty else {
        throw Failure(
            description: "出力先に別の画像がある。先に移すこと: \(leftovers.sorted().joined(separator: ", "))"
        )
    }

    // 途中で失敗したときに新旧の画像が混ざらないよう、全部できてから書き出す。
    let images = try shots.map { shot in
        let screen = try loadImage("\(sourceDir)/\(shot.screen).png")
        guard screen.width == Int(canvas.width), screen.height == Int(canvas.height) else {
            throw Failure(description: "\(shot.screen) のサイズが違う: \(screen.width)×\(screen.height)")
        }
        let photos = try shot.photoTiles.map { try loadImage("\(photosDir)/\($0.photo).jpg") }
        return try compose(shot, language: language, screen: screen, photos: photos)
    }
    for (image, output) in zip(images, outputs) {
        try write(image, to: "\(outputDir)/\(output)")
        print("wrote \(outputDir)/\(output)")
    }
}

do {
    try run()
} catch {
    FileHandle.standardError.write(Data("\(error)\n".utf8))
    exit(1)
}
