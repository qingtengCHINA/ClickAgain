// [INPUT]: 依赖 Foundation、AppKit、CoreGraphics 与 ImageIO (144 DPI Retina PNG 输出)
// [OUTPUT]: 生成 660x420pt (@2x 1320x840px, 144 DPI) 极简高级 macOS DMG 安装器背景图
// [POS]: scripts 模块的 DMG 视觉资产生成器，由 package_dmg.sh 调用
// [PROTOCOL]: Update this header on change, then check GEMINI.md

import AppKit
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

// ============================================================================
// 画布与坐标常量（逻辑点坐标系，原点位于左上角，与 Finder 坐标完全一致）
// ============================================================================

let logicalWidth: CGFloat = 660
let logicalHeight: CGFloat = 420
let scale: CGFloat = 2
let pixelWidth = Int(logicalWidth * scale)
let pixelHeight = Int(logicalHeight * scale)

let leftIconCenter = CGPoint(x: 185, y: 205)
let rightIconCenter = CGPoint(x: 475, y: 205)
let pedestalSize = CGSize(width: 168, height: 174)
let pedestalTopY: CGFloat = 132
let pedestalRadius: CGFloat = 28

let versionText: String = {
    if CommandLine.arguments.count > 2, !CommandLine.arguments[2].isEmpty {
        return "v\(CommandLine.arguments[2])"
    }
    return "v1.0.0"
}()

let outputPath: String = {
    if CommandLine.arguments.count > 1, !CommandLine.arguments[1].isEmpty {
        return CommandLine.arguments[1]
    }
    return "build/dmg-background.png"
}()

// ============================================================================
// 绘图辅助工具
// ============================================================================

func rgba(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1.0) -> CGColor {
    CGColor(
        colorSpace: CGColorSpaceCreateDeviceRGB(),
        components: [r / 255.0, g / 255.0, b / 255.0, a]
    )!
}

func nsRGBA(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1.0) -> NSColor {
    NSColor(calibratedRed: r / 255.0, green: g / 255.0, blue: b / 255.0, alpha: a)
}

func roundedRectPath(_ rect: CGRect, radius: CGFloat) -> CGPath {
    CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)
}

// ============================================================================
// 离屏 2x Retina CGContext 渲染（翻转坐标系以便直接使用左上角坐标）
// ============================================================================

let colorSpace = CGColorSpaceCreateDeviceRGB()
guard let ctx = CGContext(
    data: nil,
    width: pixelWidth,
    height: pixelHeight,
    bitsPerComponent: 8,
    bytesPerRow: 0,
    space: colorSpace,
    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
) else {
    fatalError("无法创建 CGContext")
}

// 缩放至 @2x 并翻转为左上角原点
ctx.translateBy(x: 0, y: CGFloat(pixelHeight))
ctx.scaleBy(x: scale, y: -scale)
ctx.setAllowsAntialiasing(true)
ctx.setShouldAntialias(true)
ctx.setAllowsFontSmoothing(true)
ctx.setShouldSmoothFonts(true)

// 1. 瓷白微蓝极简背景渐变
let bgGradient = CGGradient(
    colorsSpace: colorSpace,
    colors: [
        rgba(252, 253, 255, 1.0),
        rgba(246, 248, 252, 1.0),
        rgba(239, 243, 250, 1.0),
    ] as CFArray,
    locations: [0.0, 0.55, 1.0]
)!
ctx.drawLinearGradient(
    bgGradient,
    start: CGPoint(x: logicalWidth / 2, y: 0),
    end: CGPoint(x: logicalWidth / 2, y: logicalHeight),
    options: []
)

// 2. 极柔和的中心蓝雾环境光晕
let ambientGlow = CGGradient(
    colorsSpace: colorSpace,
    colors: [
        rgba(37, 99, 235, 0.085),
        rgba(56, 189, 248, 0.035),
        rgba(37, 99, 235, 0.0),
    ] as CFArray,
    locations: [0.0, 0.48, 1.0]
)!
ctx.drawRadialGradient(
    ambientGlow,
    startCenter: CGPoint(x: logicalWidth / 2, y: 205),
    startRadius: 12,
    endCenter: CGPoint(x: logicalWidth / 2, y: 205),
    endRadius: 310,
    options: []
)

// 3. 顶部微光细边线（模拟精致玻璃卡片顶沿高光）
ctx.setFillColor(rgba(255, 255, 255, 0.85))
ctx.fill(CGRect(x: 0, y: 0, width: logicalWidth, height: 1))

// 4. 左侧应用展台卡片（承托 ClickAgain.app）
let leftPedestalRect = CGRect(
    x: leftIconCenter.x - pedestalSize.width / 2,
    y: pedestalTopY,
    width: pedestalSize.width,
    height: pedestalSize.height
)
let leftPath = roundedRectPath(leftPedestalRect, radius: pedestalRadius)

ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -10), blur: 28, color: rgba(15, 23, 42, 0.065))
ctx.addPath(leftPath)
ctx.setFillColor(rgba(255, 255, 255, 0.86))
ctx.fillPath()
ctx.restoreGState()

ctx.saveGState()
ctx.addPath(leftPath)
ctx.setStrokeColor(rgba(15, 23, 42, 0.065))
ctx.setLineWidth(1.0)
ctx.strokePath()
ctx.restoreGState()

// 内沿高光描边
let leftInnerPath = roundedRectPath(leftPedestalRect.insetBy(dx: 1, dy: 1), radius: pedestalRadius - 1)
ctx.saveGState()
ctx.addPath(leftInnerPath)
ctx.setStrokeColor(rgba(255, 255, 255, 0.92))
ctx.setLineWidth(1.0)
ctx.strokePath()
ctx.restoreGState()

// 5. 右侧目标拖放槽（承托 Applications 文件夹）
let rightPedestalRect = CGRect(
    x: rightIconCenter.x - pedestalSize.width / 2,
    y: pedestalTopY,
    width: pedestalSize.width,
    height: pedestalSize.height
)
let rightPath = roundedRectPath(rightPedestalRect, radius: pedestalRadius)

ctx.saveGState()
ctx.addPath(rightPath)
ctx.setFillColor(rgba(37, 99, 235, 0.032))
ctx.fillPath()
ctx.restoreGState()

ctx.saveGState()
ctx.addPath(rightPath)
ctx.setStrokeColor(rgba(37, 99, 235, 0.28))
ctx.setLineWidth(1.35)
ctx.setLineCap(.round)
ctx.setLineDash(phase: 0, lengths: [6.0, 5.5])
ctx.strokePath()
ctx.restoreGState()

// 6. 中央流体引导轨 + 悬浮玻璃箭头圆章
let railY = leftIconCenter.y
let railStartX = leftPedestalRect.maxX + 12
let railEndX = rightPedestalRect.minX - 12
let railGradient = CGGradient(
    colorsSpace: colorSpace,
    colors: [
        rgba(37, 99, 235, 0.0),
        rgba(37, 99, 235, 0.24),
        rgba(37, 99, 235, 0.24),
        rgba(37, 99, 235, 0.0),
    ] as CFArray,
    locations: [0.0, 0.28, 0.72, 1.0]
)!
ctx.saveGState()
ctx.clip(to: CGRect(x: railStartX, y: railY - 0.75, width: railEndX - railStartX, height: 1.5))
ctx.drawLinearGradient(
    railGradient,
    start: CGPoint(x: railStartX, y: railY),
    end: CGPoint(x: railEndX, y: railY),
    options: []
)
ctx.restoreGState()

let badgeDiameter: CGFloat = 46
let badgeCenter = CGPoint(x: logicalWidth / 2, y: railY)
let badgeRect = CGRect(
    x: badgeCenter.x - badgeDiameter / 2,
    y: badgeCenter.y - badgeDiameter / 2,
    width: badgeDiameter,
    height: badgeDiameter
)

ctx.saveGState()
ctx.setShadow(offset: CGSize(width: 0, height: -5), blur: 16, color: rgba(37, 99, 235, 0.16))
ctx.setFillColor(rgba(255, 255, 255, 0.98))
ctx.fillEllipse(in: badgeRect)
ctx.restoreGState()

ctx.saveGState()
ctx.setStrokeColor(rgba(37, 99, 235, 0.15))
ctx.setLineWidth(1.0)
ctx.strokeEllipse(in: badgeRect)
ctx.restoreGState()

// 精绘右向箭头
ctx.saveGState()
ctx.setStrokeColor(rgba(37, 99, 235, 0.95))
ctx.setLineWidth(2.2)
ctx.setLineCap(.round)
ctx.setLineJoin(.round)
ctx.move(to: CGPoint(x: badgeCenter.x - 8, y: badgeCenter.y))
ctx.addLine(to: CGPoint(x: badgeCenter.x + 7.5, y: badgeCenter.y))
ctx.move(to: CGPoint(x: badgeCenter.x + 2, y: badgeCenter.y - 5.5))
ctx.addLine(to: CGPoint(x: badgeCenter.x + 8, y: badgeCenter.y))
ctx.addLine(to: CGPoint(x: badgeCenter.x + 2, y: badgeCenter.y + 5.5))
ctx.strokePath()
ctx.restoreGState()

// ============================================================================
// 文字排版（使用 NSGraphicsContext 绑定到同一个翻转 CGContext）
// ============================================================================

let nsCtx = NSGraphicsContext(cgContext: ctx, flipped: true)
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = nsCtx

// 顶部主标题 + 版本胶囊
let titleFont = NSFont.systemFont(ofSize: 25, weight: .semibold)
let titleAttrs: [NSAttributedString.Key: Any] = [
    .font: titleFont,
    .foregroundColor: nsRGBA(15, 23, 42, 0.96),
    .kern: -0.4,
]
let titleStr = NSAttributedString(string: "ClickAgain", attributes: titleAttrs)
let titleSize = titleStr.size()

let pillFont = NSFont.systemFont(ofSize: 11, weight: .medium)
let pillAttrs: [NSAttributedString.Key: Any] = [
    .font: pillFont,
    .foregroundColor: nsRGBA(37, 99, 235, 0.95),
    .kern: 0.2,
]
let pillStr = NSAttributedString(string: versionText, attributes: pillAttrs)
let pillTextSize = pillStr.size()
let pillW = pillTextSize.width + 16
let pillH: CGFloat = 21

let headerGap: CGFloat = 9
let headerTotalW = titleSize.width + headerGap + pillW
let headerStartX = (logicalWidth - headerTotalW) / 2
let titleY: CGFloat = 40

titleStr.draw(at: CGPoint(x: headerStartX, y: titleY))

let pillRect = CGRect(
    x: headerStartX + titleSize.width + headerGap,
    y: titleY + (titleSize.height - pillH) / 2 + 1,
    width: pillW,
    height: pillH
)
let pillPath = roundedRectPath(pillRect, radius: pillH / 2)
ctx.saveGState()
ctx.addPath(pillPath)
ctx.setFillColor(rgba(37, 99, 235, 0.09))
ctx.fillPath()
ctx.addPath(pillPath)
ctx.setStrokeColor(rgba(37, 99, 235, 0.20))
ctx.setLineWidth(0.75)
ctx.strokePath()
ctx.restoreGState()

pillStr.draw(at: CGPoint(
    x: pillRect.minX + (pillW - pillTextSize.width) / 2,
    y: pillRect.minY + (pillH - pillTextSize.height) / 2 - 0.5
))

// 副标题引导语
let subtitleAttrs: [NSAttributedString.Key: Any] = [
    .font: NSFont.systemFont(ofSize: 13, weight: .regular),
    .foregroundColor: nsRGBA(100, 116, 139, 0.95),
    .kern: 0.2,
]
let subtitleStr = NSAttributedString(string: "将应用图标拖入右侧「应用程序」完成安装", attributes: subtitleAttrs)
let subtitleSize = subtitleStr.size()
subtitleStr.draw(at: CGPoint(
    x: (logicalWidth - subtitleSize.width) / 2,
    y: 78
))

// 箭头下方微标
let dragHintAttrs: [NSAttributedString.Key: Any] = [
    .font: NSFont.systemFont(ofSize: 10.5, weight: .medium),
    .foregroundColor: nsRGBA(148, 163, 184, 0.95),
    .kern: 0.6,
]
let dragHintStr = NSAttributedString(string: "拖放安装", attributes: dragHintAttrs)
let dragHintSize = dragHintStr.size()
dragHintStr.draw(at: CGPoint(
    x: (logicalWidth - dragHintSize.width) / 2,
    y: badgeRect.maxY + 10
))

// 底部极简分割线与品牌署名
let dividerWidth: CGFloat = 120
ctx.setFillColor(rgba(15, 23, 42, 0.07))
ctx.fill(CGRect(x: (logicalWidth - dividerWidth) / 2, y: 348, width: dividerWidth, height: 1))

let footerAttrs: [NSAttributedString.Key: Any] = [
    .font: NSFont.systemFont(ofSize: 11, weight: .regular),
    .foregroundColor: nsRGBA(148, 163, 184, 0.95),
    .kern: 0.4,
]
let footerStr = NSAttributedString(string: "QingTengStudio 开发出品  ·  qingtengstudio.com", attributes: footerAttrs)
let footerSize = footerStr.size()
footerStr.draw(at: CGPoint(
    x: (logicalWidth - footerSize.width) / 2,
    y: 365
))

NSGraphicsContext.restoreGraphicsState()

// ============================================================================
// 写出带 144 DPI 元数据的 Retina PNG（确保 macOS Finder 以 660x420pt 高清渲染）
// ============================================================================

guard let cgImage = ctx.makeImage() else {
    fatalError("无法导出 CGImage")
}

let outURL = URL(fileURLWithPath: outputPath)
try FileManager.default.createDirectory(
    at: outURL.deletingLastPathComponent(),
    withIntermediateDirectories: true
)

guard let destination = CGImageDestinationCreateWithURL(
    outURL as CFURL,
    UTType.png.identifier as CFString,
    1,
    nil
) else {
    fatalError("无法创建 PNG 目标文件")
}

let pngProperties: [CFString: Any] = [
    kCGImagePropertyDPIWidth: 144,
    kCGImagePropertyDPIHeight: 144,
]
CGImageDestinationAddImage(destination, cgImage, pngProperties as CFDictionary)
guard CGImageDestinationFinalize(destination) else {
    fatalError("写入 PNG 失败")
}

print("已生成 Retina DMG 背景图：\(outURL.path) (\(pixelWidth)x\(pixelHeight) @2x 144DPI)")
