// [INPUT]: 依赖 SwiftUI 与 Foundation (URL)
// [OUTPUT]: 提供可点击跳转至 https://qingtengstudio.com/ 的“QingTengStudio开发出品”署名组件 StudioAttributionView
// [POS]: UI/Components 模块的品牌署名复用组件，供 MenuBarPopoverView 与 SettingsView 关于页共同引用
// [PROTOCOL]: Update this header on change, then check GEMINI.md

import SwiftUI

struct StudioAttributionView: View {
    static let studioURL = URL(string: "https://qingtengstudio.com/")!

    var font: Font = .caption
    @State private var isHovering = false

    var body: some View {
        HStack(spacing: 1) {
            Link(destination: Self.studioURL) {
                Text("QingTengStudio")
                    .fontWeight(.medium)
                    .underline(isHovering)
            }
            .help("访问 https://qingtengstudio.com/")
            .onHover { hovering in
                isHovering = hovering
            }

            Text("开发出品")
                .foregroundStyle(.secondary)
        }
        .font(font)
    }
}
