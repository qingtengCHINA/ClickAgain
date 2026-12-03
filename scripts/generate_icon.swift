// [INPUT]: 依赖 Foundation 与 AppKit（CoreGraphics）图形绘制能力
// [OUTPUT]: 生成 Assets.xcassets 中的 macOS AppIcon 全套分辨率 PNG 与 Contents.json
// [POS]: 构建辅助脚本，负责离线产出应用图标与 AccentColor 资源目录
// [PROTOCOL]: Update this header on change, then check GEMINI.md

import AppKit
import Foundation

// ============================================================================
// 图标绘制核心：深蓝渐变 macOS 圆角图标 + 窗口向下收纳至 Dock 的视觉隐喻
// ============================================================================

func renderIcon(pixelSize: Int) -> Data {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: pixelSize,
        pixelsHigh: pixelSize,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    )!

    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

    let s = CGFloat(pixelSize)
    let inset = s * 0.085
    let canvas = NSRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
    let cornerRadius = canvas.width * 0.225

    // 背景渐变圆角矩形
    let bgPath = NSBezierPath(roundedRect: canvas, xRadius: cornerRadius, yRadius: cornerRadius)
    let gradient = NSGradient(colors: [
        NSColor(calibratedRed: 0.11, green: 0.19, blue: 0.36, alpha: 1.0),
        NSColor(calibratedRed: 0.16, green: 0.42, blue: 0.86, alpha: 1.0),
        NSColor(calibratedRed: 0.25, green: 0.65, blue: 0.96, alpha: 1.0),
    ])!
    gradient.draw(in: bgPath, angle: 65)

    // 微弱内描边高光
    NSColor.white.withAlphaComponent(0.22).setStroke()
    bgPath.lineWidth = max(1, s * 0.012)
    bgPath.stroke()

    // 上方窗口卡片（代表当前活跃窗口）
    let winW = canvas.width * 0.56
    let winH = canvas.height * 0.34
    let winRect = NSRect(
        x: canvas.midX - winW / 2,
        y: canvas.minY + canvas.height * 0.48,
        width: winW,
        height: winH
    )
    let winPath = NSBezierPath(roundedRect: winRect, xRadius: s * 0.045, yRadius: s * 0.045)
    NSColor.white.withAlphaComponent(0.95).setFill()
    winPath.fill()

    // 窗口红黄绿三点（突出黄色最小化圆点）
    let dotR = s * 0.022
    let dotY = winRect.maxY - s * 0.055
    let dotStartX = winRect.minX + s * 0.055
    let dotColors: [NSColor] = [
        NSColor(calibratedRed: 0.96, green: 0.38, blue: 0.35, alpha: 0.85),
        NSColor(calibratedRed: 0.99, green: 0.74, blue: 0.18, alpha: 1.0),
        NSColor(calibratedRed: 0.20, green: 0.78, blue: 0.38, alpha: 0.85),
    ]
    for (idx, color) in dotColors.enumerated() {
        let cx = dotStartX + CGFloat(idx) * dotR * 2.9
        let dotRect = NSRect(x: cx - dotR, y: dotY - dotR, width: dotR * 2, height: dotR * 2)
        color.setFill()
        NSBezierPath(ovalIn: dotRect).fill()
    }

    // 向下收起箭头（居中于窗口下方）
    let arrowPath = NSBezierPath()
    let arrowTopY = winRect.minY - s * 0.035
    let arrowBotY = canvas.minY + canvas.height * 0.275
    let arrowHalfW = s * 0.085
    arrowPath.move(to: NSPoint(x: canvas.midX, y: arrowTopY))
    arrowPath.line(to: NSPoint(x: canvas.midX, y: arrowBotY))
    arrowPath.move(to: NSPoint(x: canvas.midX - arrowHalfW, y: arrowBotY + arrowHalfW * 0.85))
    arrowPath.line(to: NSPoint(x: canvas.midX, y: arrowBotY))
    arrowPath.line(to: NSPoint(x: canvas.midX + arrowHalfW, y: arrowBotY + arrowHalfW * 0.85))
    arrowPath.lineWidth = max(2, s * 0.045)
    arrowPath.lineCapStyle = .round
    arrowPath.lineJoinStyle = .round
    NSColor.white.withAlphaComponent(0.95).setStroke()
    arrowPath.stroke()

    // 底部 Dock 托盘条
    let dockW = canvas.width * 0.74
    let dockH = canvas.height * 0.145
    let dockRect = NSRect(
        x: canvas.midX - dockW / 2,
        y: canvas.minY + canvas.height * 0.085,
        width: dockW,
        height: dockH
    )
    let dockPath = NSBezierPath(roundedRect: dockRect, xRadius: dockH * 0.45, yRadius: dockH * 0.45)
    NSColor.white.withAlphaComponent(0.28).setFill()
    dockPath.fill()
    NSColor.white.withAlphaComponent(0.45).setStroke()
    dockPath.lineWidth = max(1, s * 0.008)
    dockPath.stroke()

    // Dock 中的三个小图标块（中间高亮）
    let tileS = dockH * 0.62
    let tileSpacing = dockW * 0.22
    for offset in [-1, 0, 1] {
        let tx = canvas.midX + CGFloat(offset) * tileSpacing - tileS / 2
        let ty = dockRect.midY - tileS / 2
        let tileRect = NSRect(x: tx, y: ty, width: tileS, height: tileS)
        let alpha: CGFloat = offset == 0 ? 0.98 : 0.48
        NSColor.white.withAlphaComponent(alpha).setFill()
        NSBezierPath(roundedRect: tileRect, xRadius: tileS * 0.26, yRadius: tileS * 0.26).fill()
    }

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

// ============================================================================
// 写出 Assets.xcassets 目录
// ============================================================================

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let assetsDir = root.appendingPathComponent("ClickAgain/Resources/Assets.xcassets")
let appIconDir = assetsDir.appendingPathComponent("AppIcon.appiconset")
let accentDir = assetsDir.appendingPathComponent("AccentColor.colorset")

try FileManager.default.createDirectory(at: appIconDir, withIntermediateDirectories: true)
try FileManager.default.createDirectory(at: accentDir, withIntermediateDirectories: true)

let rootContents = """
{
  "info" : {
    "author" : "xcode",
    "version" : 1
  }
}
"""
try rootContents.write(to: assetsDir.appendingPathComponent("Contents.json"), atomically: true, encoding: .utf8)

let accentContents = """
{
  "colors" : [
    {
      "color" : {
        "color-space" : "srgb",
        "components" : {
          "alpha" : "1.000",
          "blue" : "0.941",
          "green" : "0.490",
          "red" : "0.145"
        }
      },
      "idiom" : "universal"
    }
  ],
  "info" : {
    "author" : "xcode",
    "version" : 1
  }
}
"""
try accentContents.write(to: accentDir.appendingPathComponent("Contents.json"), atomically: true, encoding: .utf8)

let specs: [(size: Int, scale: Int)] = [
    (16, 1), (16, 2),
    (32, 1), (32, 2),
    (128, 1), (128, 2),
    (256, 1), (256, 2),
    (512, 1), (512, 2),
]

var imagesJSON: [String] = []
for spec in specs {
    let pixels = spec.size * spec.scale
    let filename = "icon_\(spec.size)x\(spec.size)@\(spec.scale)x.png"
    let data = renderIcon(pixelSize: pixels)
    try data.write(to: appIconDir.appendingPathComponent(filename))
    imagesJSON.append("""
    {
      "filename" : "\(filename)",
      "idiom" : "mac",
      "scale" : "\(spec.scale)x",
      "size" : "\(spec.size)x\(spec.size)"
    }
    """)
}

let appIconContents = """
{
  "images" : [
\(imagesJSON.joined(separator: ",\n"))
  ],
  "info" : {
    "author" : "xcode",
    "version" : 1
  }
}
"""
try appIconContents.write(to: appIconDir.appendingPathComponent("Contents.json"), atomically: true, encoding: .utf8)
print("Generated AppIcon assets successfully.")
