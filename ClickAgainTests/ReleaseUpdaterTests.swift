// [INPUT]: 依赖 Testing 框架、Foundation 与 @testable import ClickAgain/ReleaseUpdater
// [OUTPUT]: 验证 SemanticVersion 解析比较、GitHub Release JSON 解码与版本更新判定逻辑
// [POS]: ClickAgainTests 模块的在线更新单元测试集
// [PROTOCOL]: Update this header on change, then check GEMINI.md

import Foundation
import Testing
@testable import ClickAgain

@Suite("ReleaseUpdater 版本解析与更新判定")
struct ReleaseUpdaterTests {

    @Test("语义化版本号能正确解析并排序")
    func semanticVersionParsingAndOrdering() throws {
        let v100 = try #require(SemanticVersion(parsing: "1.0.0"))
        let v101 = try #require(SemanticVersion(parsing: "v1.0.1"))
        let v120 = try #require(SemanticVersion(parsing: "v1.2"))
        let v110 = try #require(SemanticVersion(parsing: "1.10.0"))
        let vPre = try #require(SemanticVersion(parsing: "v2.0.0-beta.1"))

        #expect(v100 < v101)
        #expect(v101 < v120)
        #expect(v120 < v110)
        #expect(v110 < vPre)
        #expect(v101 == SemanticVersion(major: 1, minor: 0, patch: 1))
        #expect(SemanticVersion(parsing: "invalid") == nil)
        #expect(SemanticVersion(parsing: "") == nil)
    }

    @Test("GitHub Release JSON 正确解析并识别 DMG 资产与可更新状态")
    @MainActor
    func decodeGitHubReleaseAndEvaluateUpdate() throws {
        let json = """
        {
          "tag_name": "v1.0.2",
          "name": "ClickAgain v1.0.2",
          "body": "新增一键更新与界面优化",
          "html_url": "https://github.com/qingtengCHINA/ClickAgain/releases/tag/v1.0.2",
          "published_at": "2026-12-03T14:00:00Z",
          "assets": [
            {
              "name": "checksums.txt",
              "browser_download_url": "https://github.com/qingtengCHINA/ClickAgain/releases/download/v1.0.2/checksums.txt",
              "size": 128
            },
            {
              "name": "ClickAgain-1.0.2.dmg",
              "browser_download_url": "https://github.com/qingtengCHINA/ClickAgain/releases/download/v1.0.2/ClickAgain-1.0.2.dmg",
              "size": 2400000
            }
          ]
        }
        """

        let release = try ReleaseUpdater.decodeRelease(from: Data(json.utf8))
        #expect(release.tagName == "v1.0.2")
        #expect(release.preferredDMGAsset?.name == "ClickAgain-1.0.2.dmg")

        let currentOld = SemanticVersion(major: 1, minor: 0, patch: 1)
        let update = try #require(try ReleaseUpdater.evaluate(release: release, currentVersion: currentOld))
        #expect(update.version == SemanticVersion(major: 1, minor: 0, patch: 2))
        #expect(update.dmgAssetName == "ClickAgain-1.0.2.dmg")
        #expect(update.dmgSizeBytes == 2_400_000)

        let currentSame = SemanticVersion(major: 1, minor: 0, patch: 2)
        #expect(try ReleaseUpdater.evaluate(release: release, currentVersion: currentSame) == nil)
    }
}
