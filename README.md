<div align="center">
  <img src="ClickAgain/Resources/Assets.xcassets/AppIcon.appiconset/icon_128x128@2x.png" width="112" height="112" alt="ClickAgain App Icon" />
  <h1>ClickAgain</h1>
  <p><strong>Click an active app's Dock icon again to minimize or hide it — bringing Windows taskbar muscle memory natively to macOS.</strong></p>

  <p>
    <a href="https://github.com/qingtengCHINA/ClickAgain/releases/latest">
      <img src="https://img.shields.io/github/v/release/qingtengCHINA/ClickAgain?style=flat-square&color=2563EB&label=Release" alt="Latest Release" />
    </a>
    <img src="https://img.shields.io/badge/macOS-14.0%2B-111827?style=flat-square&logo=apple&logoColor=white" alt="macOS 14.0+" />
    <img src="https://img.shields.io/badge/Swift-6.0-F05138?style=flat-square&logo=swift&logoColor=white" alt="Swift 6.0" />
    <a href="LICENSE">
      <img src="https://img.shields.io/badge/License-MIT-10B981?style=flat-square" alt="MIT License" />
    </a>
  </p>

  <p>
    <strong>English</strong> · <a href="README.zh-CN.md">简体中文</a>
  </p>

  <p>
    <a href="https://github.com/qingtengCHINA/ClickAgain/releases/latest">Download DMG</a> ·
    <a href="https://qingtengstudio.com/">QingTengStudio</a> ·
    <a href="https://github.com/qingtengCHINA/ClickAgain/issues">Report an Issue</a>
  </p>
</div>

---

## Why ClickAgain?

On Windows, clicking an already-active app on the taskbar minimizes it right back out of the way. On macOS, clicking the frontmost app's Dock icon does nothing — forcing you to hunt for the tiny yellow traffic light or reach for `⌘M` / `⌘H`.

**ClickAgain** solves this with a tiny, native Swift 6 menu bar app developed by **[QingTengStudio](https://qingtengstudio.com/)**.

| Action | Default macOS | With ClickAgain |
| :--- | :--- | :--- |
| Click a background app in Dock | Brings app to front | Brings app to front *(unchanged)* |
| Click the **already-active** app in Dock | Does nothing | **Minimizes windows or hides the app** |
| Click an active app with **0 visible windows** | Reopens / unminimizes window | Reopens / unminimizes window *(unchanged)* |
| Drag, long-press, or `⌘`/`⌥`/`⌃`/`⇧` + Click | Native Dock gesture | Native Dock gesture *(unchanged)* |

---

## Features

- **Dual Collapse Modes**
  - **Minimize Windows**: Collapses visible standard windows on the current Space with macOS's native Genie/Scale animation, skips native fullscreen windows gracefully, and optionally falls back to Hide for frameless/unminimizable windows.
  - **Hide Application**: Instantly hides the entire app to the background (equivalent to `⌘H`) without creating extra minimized window thumbnails on the right side of the Dock.
- **Zero-Interference Precision Engine**
  - Pre-filters clicks outside screen edges in nanoseconds — zero Accessibility IPC overhead during normal work.
  - Three-tier app matching (`Bundle ID` → symlink-resolved `Bundle URL` → localized title) handles localized names and Cryptex apps like Safari seamlessly.
  - Multi-display and multi-Space aware; automatically recovers its `CGEventTap` after timeouts or system sleep/wake.
- **Live GitHub Release Updates & One-Click Upgrade**
  - Checks GitHub Releases in real time (silently at launch and manually anytime from the Menu Bar or Settings).
  - Supports **one-click in-app update**: streams the latest DMG with live progress, verifies `CFBundleIdentifier`, atomically swaps the bundle (with automatic rollback on failure), and relaunches into the new version.
- **Minimalist Native Menu Bar UI**
  - Pure SwiftUI + AppKit (`LSUIElement`), refined card-based popover with visual mode tiles, per-app exclusion list, native `SMAppService` Launch at Login, and a quick **Quit App** (`⌘Q`) action.
- **Private & Local-Only**
  - Requires only macOS **Accessibility** permission. No analytics, no telemetry, no background network traffic beyond optional GitHub Release checks.

---

## Installation

### Homebrew (Recommended)

```zsh
brew install --cask qingtengCHINA/tap/clickagain
```

### Direct Download (Developer ID Signed & Apple Notarized)

1. Download the latest Universal `ClickAgain-x.x.x.dmg` (Apple Silicon + Intel) from [GitHub Releases](https://github.com/qingtengCHINA/ClickAgain/releases/latest).
2. Open the DMG and drag **ClickAgain** into the **Applications** folder.
3. Launch **ClickAgain** and grant permission in **System Settings → Privacy & Security → Accessibility**. It activates immediately without restarting.

> **Pro Tip**: Enable **System Settings → Desktop & Dock → Minimize windows into application icon** alongside ClickAgain's **Minimize Windows** mode for the closest possible Windows taskbar experience.

---

## Requirements

- macOS 14.0 (Sonoma) or later (Universal: Apple Silicon & Intel)
- Accessibility permission (`AXIsProcessTrusted`)

---

## Build from Source

```zsh
# Install XcodeGen (if not installed)
brew install xcodegen

# Build Release ClickAgain.app (pass --install to copy into /Applications)
./scripts/build.sh

# Run Swift Testing unit test suite
xcodebuild -project ClickAgain.xcodeproj -scheme ClickAgain -configuration Debug -derivedDataPath build test

# Build the Retina-styled installer DMG (outputs dist/ClickAgain-<version>.dmg)
./scripts/package_dmg.sh
```

---

## Project Architecture

```text
ClickAgain/
├── App/          # App entry point, @Observable AppState coordinator, SMAppService Launch at Login
├── Core/         # CGEventTap engine, Dock AX inspector, pure decision policy, window controller, GitHub updater
├── Storage/      # UserDefaults-backed PreferencesStore & excluded app entries
├── UI/           # Minimalist Menu Bar popover, 4-tab Settings window, reusable components
└── Resources/    # Info.plist (LSUIElement), Entitlements, AppIcon asset catalog
ClickAgainTests/  # Swift Testing unit tests (decision policy, preferences, semantic version & updater)
scripts/          # App icon renderer, Retina DMG artwork generator, build & create-dmg packaging scripts
```

---

## Author & License

Crafted with care by **[QingTengStudio](https://qingtengstudio.com/)**.  
Released under the [MIT License](LICENSE).
