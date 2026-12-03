// [INPUT]: 依赖 SwiftUI 与 Core/DockClickModels (EngineStatus)
// [OUTPUT]: 提供可复用的引擎运行状态徽章组件 StatusBadgeView
// [POS]: UI/Components 模块的基础视觉组件，被 MenuBarPopoverView 与 SettingsView 复用
// [PROTOCOL]: Update this header on change, then check GEMINI.md

import SwiftUI

struct StatusBadgeView: View {
    let status: EngineStatus

    private var tintColor: Color {
        switch status {
        case .running:
            .green
        case .waitingForPermission:
            .orange
        case .stopped:
            .secondary
        case .failed:
            .red
        }
    }

    var body: some View {
        HStack(spacing: 5) {
            Circle()
                .fill(tintColor)
                .frame(width: 7, height: 7)
            Text(status.label)
                .font(.caption.weight(.medium))
                .foregroundStyle(tintColor)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(tintColor.opacity(0.12), in: Capsule())
    }
}
