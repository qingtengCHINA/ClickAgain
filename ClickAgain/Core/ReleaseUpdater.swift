// [INPUT]: 依赖 Foundation (URLSession, Process, FileManager) 与 AppKit (NSWorkspace, NSApplication)
// [OUTPUT]: 提供 SemanticVersion 版本比较、GitHub Release 模型、更新状态枚举与一键自动更新引擎 ReleaseUpdater
// [POS]: Core 模块的在线更新子系统，由 AppState 调度并驱动状态栏与设置页的实时检查和一键更新
// [PROTOCOL]: Update this header on change, then check GEMINI.md

import AppKit
import Foundation
import os

// ============================================================================
// 语义化版本号值类型（纯逻辑，支持单元测试）
// ============================================================================

struct SemanticVersion: Comparable, Equatable, Hashable, Sendable, CustomStringConvertible {
    let major: Int
    let minor: Int
    let patch: Int

    var description: String {
        "\(major).\(minor).\(patch)"
    }

    init(major: Int, minor: Int, patch: Int) {
        self.major = max(0, major)
        self.minor = max(0, minor)
        self.patch = max(0, patch)
    }

    /// 解析形如 "v1.0.1"、"1.0.1"、"1.2" 或 "v1.0.2-beta.1" 的版本字符串。
    init?(parsing raw: String) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        let withoutPrefix = trimmed.hasPrefix("v") || trimmed.hasPrefix("V")
            ? String(trimmed.dropFirst())
            : trimmed
        let corePart = withoutPrefix.split(separator: "-", maxSplits: 1).first.map(String.init) ?? withoutPrefix
        let components = corePart.split(separator: ".").compactMap { Int($0) }
        guard !components.isEmpty, components.count <= 3 else { return nil }

        self.major = components[0]
        self.minor = components.count > 1 ? components[1] : 0
        self.patch = components.count > 2 ? components[2] : 0
    }

    static func < (lhs: SemanticVersion, rhs: SemanticVersion) -> Bool {
        if lhs.major != rhs.major { return lhs.major < rhs.major }
        if lhs.minor != rhs.minor { return lhs.minor < rhs.minor }
        return lhs.patch < rhs.patch
    }
}

// ============================================================================
// GitHub Release API 数据模型
// ============================================================================

struct GitHubRelease: Codable, Sendable, Equatable {
    struct Asset: Codable, Sendable, Equatable {
        let name: String
        let browserDownloadURL: URL
        let size: Int64

        enum CodingKeys: String, CodingKey {
            case name
            case browserDownloadURL = "browser_download_url"
            case size
        }
    }

    let tagName: String
    let name: String?
    let body: String?
    let htmlURL: URL
    let publishedAt: Date?
    let assets: [Asset]

    enum CodingKeys: String, CodingKey {
        case tagName = "tag_name"
        case name
        case body
        case htmlURL = "html_url"
        case publishedAt = "published_at"
        case assets
    }

    var semanticVersion: SemanticVersion? {
        SemanticVersion(parsing: tagName)
    }

    /// 优先挑选扩展名为 `.dmg` 的安装包资产。
    var preferredDMGAsset: Asset? {
        assets.first { $0.name.lowercased().hasSuffix(".dmg") }
    }
}

// ============================================================================
// 对外暴露的更新状态与更新信息模型
// ============================================================================

struct ReleaseUpdateInfo: Sendable, Equatable {
    let version: SemanticVersion
    let tagName: String
    let title: String
    let releaseNotes: String
    let releasePageURL: URL
    let dmgDownloadURL: URL?
    let dmgAssetName: String?
    let dmgSizeBytes: Int64?

    var formattedSize: String? {
        guard let dmgSizeBytes, dmgSizeBytes > 0 else { return nil }
        return ByteCountFormatter.string(fromByteCount: dmgSizeBytes, countStyle: .file)
    }
}

enum UpdateStatus: Sendable, Equatable {
    case idle
    case checking
    case upToDate(latestVersion: String, checkedAt: Date)
    case updateAvailable(ReleaseUpdateInfo)
    case downloading(progress: Double, targetVersion: String)
    case installing(targetVersion: String)
    case failed(String)

    var isBusy: Bool {
        switch self {
        case .checking, .downloading, .installing:
            true
        default:
            false
        }
    }

    var availableUpdate: ReleaseUpdateInfo? {
        if case .updateAvailable(let info) = self {
            return info
        }
        return nil
    }
}

enum UpdateError: LocalizedError, Sendable {
    case invalidHTTPResponse(Int)
    case invalidVersionTag(String)
    case missingDMGAsset
    case mountFailed(String)
    case appBundleNotFoundInDMG
    case bundleIdentifierMismatch(expected: String, actual: String?)
    case stagingFailed(String)

    var errorDescription: String? {
        switch self {
        case .invalidHTTPResponse(let code):
            code == 403
                ? "GitHub API 访问频率受限，请稍后再试"
                : "获取版本信息失败（HTTP \(code)）"
        case .invalidVersionTag(let tag):
            "无法解析远程版本号：\(tag)"
        case .missingDMGAsset:
            "最新 Release 尚未附带 DMG 安装包，请前往 GitHub 页面手动下载"
        case .mountFailed(let detail):
            "挂载更新镜像失败：\(detail)"
        case .appBundleNotFoundInDMG:
            "更新镜像中未找到 ClickAgain.app"
        case .bundleIdentifierMismatch(let expected, let actual):
            "安装包签名标识不匹配（期望 \(expected)，实际 \(actual ?? "未知")）"
        case .stagingFailed(let detail):
            "准备更新文件失败：\(detail)"
        }
    }
}

// ============================================================================
// GitHub Release 实时检查与一键自动更新执行器
// ============================================================================

@MainActor
final class ReleaseUpdater {
    static let repositoryOwner = "qingtengCHINA"
    static let repositoryName = "ClickAgain"
    static let latestReleaseAPIURL = URL(
        string: "https://api.github.com/repos/\(repositoryOwner)/\(repositoryName)/releases/latest"
    )!
    static let releasesPageURL = URL(
        string: "https://github.com/\(repositoryOwner)/\(repositoryName)/releases"
    )!

    private static let logger = Logger(subsystem: "com.clickagain.app", category: "ReleaseUpdater")

    let currentVersionString: String
    let currentVersion: SemanticVersion
    let expectedBundleIdentifier: String

    init(
        currentVersionString: String = (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) ?? "1.0.1",
        expectedBundleIdentifier: String = Bundle.main.bundleIdentifier ?? "com.clickagain.app"
    ) {
        self.currentVersionString = currentVersionString
        self.currentVersion = SemanticVersion(parsing: currentVersionString) ?? SemanticVersion(major: 1, minor: 0, patch: 0)
        self.expectedBundleIdentifier = expectedBundleIdentifier
    }

    // ------------------------------------------------------------------------
    // 纯判定辅助（供单元测试验证）
    // ------------------------------------------------------------------------

    static func decodeRelease(from data: Data) throws -> GitHubRelease {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode(GitHubRelease.self, from: data)
    }

    static func evaluate(
        release: GitHubRelease,
        currentVersion: SemanticVersion
    ) throws -> ReleaseUpdateInfo? {
        guard let remoteVersion = release.semanticVersion else {
            throw UpdateError.invalidVersionTag(release.tagName)
        }
        guard remoteVersion > currentVersion else {
            return nil
        }

        let dmgAsset = release.preferredDMGAsset
        return ReleaseUpdateInfo(
            version: remoteVersion,
            tagName: release.tagName,
            title: release.name?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty == false
                ? release.name!
                : "ClickAgain \(release.tagName)",
            releaseNotes: release.body?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "",
            releasePageURL: release.htmlURL,
            dmgDownloadURL: dmgAsset?.browserDownloadURL,
            dmgAssetName: dmgAsset?.name,
            dmgSizeBytes: dmgAsset?.size
        )
    }

    // ------------------------------------------------------------------------
    // 实时请求 GitHub Latest Release
    // ------------------------------------------------------------------------

    func fetchLatestRelease() async throws -> GitHubRelease {
        var request = URLRequest(url: Self.latestReleaseAPIURL)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.timeoutInterval = 15
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("2022-11-28", forHTTPHeaderField: "X-GitHub-Api-Version")
        request.setValue("ClickAgain/\(currentVersionString)", forHTTPHeaderField: "User-Agent")

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw UpdateError.invalidHTTPResponse(-1)
        }
        guard (200...299).contains(httpResponse.statusCode) else {
            throw UpdateError.invalidHTTPResponse(httpResponse.statusCode)
        }
        return try Self.decodeRelease(from: data)
    }

    // ------------------------------------------------------------------------
    // 一键下载、挂载校验、原子替换并自动重启
    // ------------------------------------------------------------------------

    func downloadAndInstall(
        update: ReleaseUpdateInfo,
        onProgress: @MainActor @escaping (Double) -> Void,
        onStageInstalling: @MainActor @escaping () -> Void
    ) async throws {
        guard let dmgURL = update.dmgDownloadURL else {
            throw UpdateError.missingDMGAsset
        }

        let workDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("ClickAgainUpdate-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: workDir, withIntermediateDirectories: true)

        let dmgFileURL = workDir.appendingPathComponent(update.dmgAssetName ?? "ClickAgain-\(update.version).dmg")

        // 1. 流式下载 DMG 并实时回报进度
        try await streamDownload(from: dmgURL, to: dmgFileURL, expectedBytes: update.dmgSizeBytes, onProgress: onProgress)

        onStageInstalling()

        // 2. 静默挂载 DMG，校验 Bundle ID，并复制新版 .app 至本地暂存目录
        let stagedAppURL = try await Self.extractVerifiedApp(
            fromDMG: dmgFileURL,
            workDir: workDir,
            expectedBundleIdentifier: expectedBundleIdentifier
        )

        // 3. 计算安装目标路径（若当前正在只读 DMG 卷中运行，则自动安装至 /Applications）
        let currentAppURL = Bundle.main.bundleURL
        let destinationAppURL = resolveInstallDestination(currentBundleURL: currentAppURL)

        guard isParentDirectoryWritable(for: destinationAppURL) else {
            // 极端非管理员无权写入 /Applications 时，退回直接打开已下载的 DMG 方便手动拖拽
            NSWorkspace.shared.open(dmgFileURL)
            Self.logger.warning("目标安装目录无写入权限，已直接打开下载好的 DMG")
            return
        }

        // 4. 启动脱离父进程的替换重启脚本，然后优雅退出当前版本
        try launchSwapAndRelaunchScript(
            stagedAppURL: stagedAppURL,
            destinationAppURL: destinationAppURL,
            workDir: workDir,
            oldPID: ProcessInfo.processInfo.processIdentifier
        )

        Self.logger.info("已启动自动替换脚本，即将重启至 \(update.version.description, privacy: .public)")
        NSApplication.shared.terminate(nil)
    }

    // ------------------------------------------------------------------------
    // 内部下载、挂载提取与原子替换实现
    // ------------------------------------------------------------------------

    private func streamDownload(
        from remoteURL: URL,
        to localURL: URL,
        expectedBytes: Int64?,
        onProgress: @MainActor @escaping (Double) -> Void
    ) async throws {
        var request = URLRequest(url: remoteURL)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.timeoutInterval = 120
        request.setValue("ClickAgain/\(currentVersionString)", forHTTPHeaderField: "User-Agent")

        let (asyncBytes, response) = try await URLSession.shared.bytes(for: request)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw UpdateError.invalidHTTPResponse(-1)
        }
        guard (200...299).contains(httpResponse.statusCode) else {
            throw UpdateError.invalidHTTPResponse(httpResponse.statusCode)
        }

        let totalLength = httpResponse.expectedContentLength > 0
            ? httpResponse.expectedContentLength
            : (expectedBytes ?? 0)

        FileManager.default.createFile(atPath: localURL.path, contents: nil)
        let fileHandle = try FileHandle(forWritingTo: localURL)
        defer { try? fileHandle.close() }

        var buffer = Data()
        buffer.reserveCapacity(65_536)
        var downloadedBytes: Int64 = 0
        var lastReportedFraction: Double = -1

        for try await byte in asyncBytes {
            buffer.append(byte)
            if buffer.count >= 65_536 {
                try fileHandle.write(contentsOf: buffer)
                downloadedBytes += Int64(buffer.count)
                buffer.removeAll(keepingCapacity: true)

                if totalLength > 0 {
                    let fraction = min(1.0, Double(downloadedBytes) / Double(totalLength))
                    if fraction - lastReportedFraction >= 0.02 || fraction >= 1.0 {
                        lastReportedFraction = fraction
                        onProgress(fraction)
                    }
                }
            }
        }

        if !buffer.isEmpty {
            try fileHandle.write(contentsOf: buffer)
            downloadedBytes += Int64(buffer.count)
        }
        onProgress(1.0)
    }

    @concurrent
    private nonisolated static func extractVerifiedApp(
        fromDMG dmgURL: URL,
        workDir: URL,
        expectedBundleIdentifier: String
    ) async throws -> URL {
        let mountDir = workDir.appendingPathComponent("mount", isDirectory: true)
        try FileManager.default.createDirectory(at: mountDir, withIntermediateDirectories: true)

        let attachResult = runSubprocess(
            executable: "/usr/bin/hdiutil",
            arguments: [
                "attach",
                "-readonly",
                "-nobrowse",
                "-noautoopen",
                "-mountpoint", mountDir.path,
                dmgURL.path,
            ]
        )
        guard attachResult.exitCode == 0 else {
            throw UpdateError.mountFailed(attachResult.output)
        }

        defer {
            _ = runSubprocess(
                executable: "/usr/bin/hdiutil",
                arguments: ["detach", mountDir.path, "-force"]
            )
        }

        let contents = try FileManager.default.contentsOfDirectory(
            at: mountDir,
            includingPropertiesForKeys: nil
        )
        guard let mountedAppURL = contents.first(where: { $0.pathExtension.lowercased() == "app" }) else {
            throw UpdateError.appBundleNotFoundInDMG
        }

        let mountedBundleID = Bundle(url: mountedAppURL)?.bundleIdentifier
        guard mountedBundleID?.caseInsensitiveCompare(expectedBundleIdentifier) == .orderedSame else {
            throw UpdateError.bundleIdentifierMismatch(
                expected: expectedBundleIdentifier,
                actual: mountedBundleID
            )
        }

        let stagedAppURL = workDir.appendingPathComponent("ClickAgain.app", isDirectory: true)
        if FileManager.default.fileExists(atPath: stagedAppURL.path) {
            try FileManager.default.removeItem(at: stagedAppURL)
        }

        let copyResult = runSubprocess(
            executable: "/usr/bin/ditto",
            arguments: [mountedAppURL.path, stagedAppURL.path]
        )
        guard copyResult.exitCode == 0 else {
            throw UpdateError.stagingFailed(copyResult.output)
        }

        // 尽力清理下载隔离属性，避免自动重启被 Gatekeeper 阻塞
        _ = runSubprocess(
            executable: "/usr/bin/xattr",
            arguments: ["-dr", "com.apple.quarantine", stagedAppURL.path]
        )

        return stagedAppURL
    }

    private func resolveInstallDestination(currentBundleURL: URL) -> URL {
        if currentBundleURL.path.hasPrefix("/Volumes/") || !isParentDirectoryWritable(for: currentBundleURL) {
            return URL(fileURLWithPath: "/Applications/ClickAgain.app", isDirectory: true)
        }
        return currentBundleURL
    }

    private func isParentDirectoryWritable(for appURL: URL) -> Bool {
        FileManager.default.isWritableFile(atPath: appURL.deletingLastPathComponent().path)
    }

    private func launchSwapAndRelaunchScript(
        stagedAppURL: URL,
        destinationAppURL: URL,
        workDir: URL,
        oldPID: pid_t
    ) throws {
        let backupAppURL = workDir.appendingPathComponent("ClickAgain-backup.app", isDirectory: true)
        let scriptURL = workDir.appendingPathComponent("apply-update.zsh")

        let script = """
        #!/bin/zsh
        set -u
        OLD_PID=\(oldPID)
        STAGED=\(shellQuote(stagedAppURL.path))
        TARGET=\(shellQuote(destinationAppURL.path))
        BACKUP=\(shellQuote(backupAppURL.path))
        WORKDIR=\(shellQuote(workDir.path))

        # 等待旧进程优雅退出（最多 10 秒）
        for _ in {1..50}; do
          if ! kill -0 "$OLD_PID" 2>/dev/null; then
            break
          fi
          sleep 0.2
        done

        if [[ -d "$TARGET" ]]; then
          mv "$TARGET" "$BACKUP" || exit 1
        fi

        if mv "$STAGED" "$TARGET"; then
          open -n "$TARGET"
          rm -rf "$WORKDIR"
        else
          # 替换失败时立即回滚旧版本
          if [[ -d "$BACKUP" ]]; then
            mv "$BACKUP" "$TARGET"
            open -n "$TARGET"
          fi
          rm -rf "$WORKDIR"
          exit 1
        fi
        """

        try script.write(to: scriptURL, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: scriptURL.path)

        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/zsh")
        process.arguments = [scriptURL.path]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
    }

    private func shellQuote(_ path: String) -> String {
        "'" + path.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    private nonisolated static func runSubprocess(
        executable: String,
        arguments: [String]
    ) -> (exitCode: Int32, output: String) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments

        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe

        do {
            try process.run()
            process.waitUntilExit()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            let text = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return (process.terminationStatus, text)
        } catch {
            return (-1, error.localizedDescription)
        }
    }
}
