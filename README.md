# MoeFlow Client (`moeflow_mobile`)

Native **Flutter Multi-Platform (Android, Windows, Linux)** client built specifically for **[`umeabc/moeflow-irohamod`](https://github.com/umeabc/moeflow-irohamod)** (`iroha16-fix17` / Backend `v1.1.8+`).

## Highlights

- **Multi-Platform Native UI (Android · Windows · Linux)**:
  - Adaptive navigation: bottom `NavigationBar` on phones, collapsible/extended `NavigationRail` on Windows, Linux, and tablets (`width >= 760`).
  - Default MoeFlow icons configured for all platforms (Android mipmaps + adaptive icon, multi-resolution Windows `.ico`, Linux GTK icon + `.desktop` entry).
  - Desktop editor shortcuts: `Right-Click` on canvas to place an Outside (`框外`) marker, `Alt+↑/↓` between markers, `Ctrl+←/→` between pages, `Ctrl+/-/0` zoom.
- **Instant First Launch (Zero Startup Network Calls)**: Opens straight to the login & server setup screen without stalling on unreachable servers.
- **Full `iroha16-fix17` 4-Palette × Light/Dark Theme System**:
  - `Classic Pink` (`默认粉色` / `default`), `Blue Archive` (`蔚蓝档案` / `azure`), `Sparkle Shower` (`sparkle-shower`), and `ZINRAI` (`zinrai`, 9-stop Digital Miyabi prismatic stream).
  - Orthogonal Light / Dark / System brightness + `简体中文` / `English` live switching.
- **Complete `irohamod` Collaborator Workflow**:
  - Self-hosted multi-instance URL switcher, Captcha login & 8-char mandatory **Invitation Code** registration.
  - 4 project modes (`翻嵌` / `翻校嵌` / `翻嵌作` / `翻校嵌作`), **Author Credit Template (`author_label_template`)** with live Group-3 preview, Teams & Project Sets, Cross-Team File Search, Site Notices.
  - Role attribution (`翻译` / `校对` / `嵌字` / `原作者`) with `、` multi-person helper, green typeset highlight, Coordinator/Admin **Undo Completion**, multi-image upload (emoji sanitization + team MD5 `8008` dedup), Social Media & URL batch import (`X/Twitter`, `Bluesky`, `Pixiv`), Export Drawer (*Mark Typesetter Before Export*, Full ZIP / LabelPlus TXT, PS scripts), and 3-mode **AI Vision Machine Translation**.
- **Touch & Desktop Manga Translation Editor**:
  - Zoom/pan `InteractiveViewer` canvas, Inside (`框内`) / Outside (`框外`) / read-only Author (`作`) markers, 3 workbench modes (**Translate**, **Proofread** with batch approval, **Overview** with rerank/delete), resizable split pane, and Quick Punctuation bar (`「」『』……——！？～♡☆♪`).

---

## Local Build Commands

### Prerequisites
- **Flutter SDK**: `3.50.x` (Dart `^3.14.0`)
- **Android**: JDK 17 + Android SDK 36
- **Windows**: Visual Studio 2022 with *"Desktop development with C++"* workload
- **Linux**: `clang cmake ninja-build pkg-config libgtk-3-dev liblzma-dev`

```bash
# Dependencies, static analysis & tests
flutter pub get
flutter analyze
flutter test

# Android (universal APK for arm64-v8a + armeabi-v7a + x86_64)
flutter build apk --release

# Windows x64
flutter build windows --release

# Linux x64
flutter build linux --release
```

### Automated Cloud Build (All 3 Platforms)
Push to GitHub — [`.github/workflows/build-multiplatform.yml`](.github/workflows/build-multiplatform.yml) runs `flutter analyze` + `flutter test` and builds **Android APKs**, **Windows x64 ZIP**, and **Linux x64 tar.gz** in parallel (and attaches all 3 platforms to GitHub Releases on `v*` tags).
