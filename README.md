# MoeFlow Mobile (`moeflow_mobile`)

Native **Flutter Android** client built specifically for **[`umeabc/moeflow-irohamod`](https://github.com/umeabc/moeflow-irohamod)** (`iroha16-fix17` / Backend `v1.1.8+`).

## Highlights

- **Self-Hosted Multi-Instance Ready**: Connect to any `moeflow-irohamod` server (auto-detects standard `/api/v1` reverse-proxy deployments as well as direct `:5000/v1` dev servers), fetches live site custom messages & brand assets, and remembers recent servers.
- **Full `iroha16-fix17` 4-Palette × Light/Dark Theme System**:
  - `Classic Pink` (`默认粉色` / `default`)
  - `Blue Archive` (`蔚蓝档案` / `azure`)
  - `Sparkle Shower` (IIDX 33 `sparkle-shower`)
  - `ZINRAI` (IIDX 34 `zinrai`, including the 9-stop Digital Miyabi prismatic stream)
  - Orthogonal Light / Dark / System brightness + `简体中文` / `English` live switching, accessible from both the frosted Login pill (`LoginQuickSettingsPill`) and Account settings.
- **Complete `irohamod` Collaborator Workflow**:
  - **Auth**: Captcha-verified login & 8-character mandatory **Invitation Code** sign-up.
  - **Workspace**: My Projects (Working vs. Finished & Archived), Teams & Members, Project Sets (`未分类项目` awareness), Cross-Team File Search (`/v1/files/search` with full `team › set › project` breadcrumbs), and Site Notices.
  - **4 Project Modes (`翻嵌` / `翻校嵌` / `翻嵌作` / `翻校嵌作`)**: Dual-check project creator (`with_proofread` × `with_author`), live 4-color `ProjectModeBadge`, and **Author Credit Template (`author_label_template`)** editor with `{翻译}` / `{嵌字}` / `{原作者}` placeholder chips and live Group-3 preview.
  - **File Cards & Attribution**:
    - 3/4-row collaborator credits (`翻译` / `校对` / `嵌字` / `原作者`) with `、` multi-person helper (`+我`) and green completion highlight when typesetting is filled.
    - Coordinator/Admin **Undo Completion** (`POST /v1/files/<id>/undo-completion`) for proofreader, typesetter, and original author.
    - Multi-image upload (emoji sanitization + team-wide MD5 `8008` duplicate detection) and **Social Media & URL Batch Import** (`X/Twitter`, `Bluesky`, `Pixiv`, direct URLs, plus live polling for user timeline tasks).
    - **Export Drawer**: *"Mark Typesetter Before Export"* (`only_fill_empty_typesetter`), Full ZIP vs. LabelPlus TXT export, 5-second live status polling, share/download links, and 1-tap LabelPlus / LLM PS script downloads.
- **Touch-First Manga Translation & Proofread Editor**:
  - Pinch-to-zoom & pan `InteractiveViewer` canvas with exact natural-image aspect-ratio coordinate mapping (`[0.0, 1.0]`).
  - Tap-to-place **Inside (`框内`)** and **Outside (`框外`)** markers, drag-to-reposition selected markers, and view read-only **Author (`作`)** Group-3 markers.
  - 3 workbench modes (**Translate**, **Proofread** with 1-click full-page batch approval, and **Overview** with rank reordering & deletion), resizable portrait/landscape split view, Quick Punctuation bar (`「」『』……——！？～♡☆♪`), and **3-mode AI Vision Machine Translation** (`all`, `label-only`, `translate-only` with on-device `dart:ui` marker annotation).

---

## Project Structure

```text
lib/
  main.dart                                   # App entry point & SharedPreferences bootstrap
  app.dart                                    # MaterialApp, i18n, and live theme binding
  core/
    i18n/moeflow_strings.dart                 # Bilingual zh-CN / en strings + server overrides
    models/moeflow_models.dart                # Wire-accurate snake_case models & AuthorTemplateHelper
    network/
      server_url_normalizer.dart              # Origin /api normalizer & asset URL resolver
      moeflow_api_exception.dart              # Structured error & ValidateError parser
      moeflow_api_client.dart                 # Full /v1 Dio REST client & pagination parser
      ai_translate_service.dart               # VLM AI translator ('all', 'label-only', 'translate-only')
    state/app_controller.dart                 # Persisted session, server, palette, locale & LLM config
    theme/
      moeflow_palette.dart                    # 4 palettes × Light/Dark ThemeExtension tokens
      moeflow_theme.dart                      # Material 3 ThemeData builder
  shared/widgets/
    moeflow_chrome.dart                       # MoeflowPrismCard, HaloScaffold, ModeBadge, RoleList
    theme_picker_sheet.dart                   # ThemePickerSheet & LoginQuickSettingsPill
  features/
    auth/server_and_login_screen.dart         # Server probe, Login (Captcha), Invite Sign-Up
    workspace/
      workspace_shell.dart                    # Bottom NavigationBar & Notice popup
      my_projects_tab.dart                    # User projects & 3-stage progress cards
      teams_tab.dart                          # Teams, Project Sets & 4-mode Project creator
      global_search_tab.dart                  # Cross-team file search with breadcrumbs
      notices_and_me_tab.dart                 # Profile, Notices, Theme picker, PS script links
    project/
      project_detail_screen.dart              # Project files, Upload, Settings & Author template
      file_card_widget.dart                   # File card, Role editor & Undo completion
      social_import_sheet.dart                # X / Bluesky / Pixiv / URL batch & timeline import
      export_drawer_sheet.dart                # Pre-export typesetter marking & ZIP/TXT polling
      ai_translate_sheet.dart                 # Site LLM presets & 3-mode batch AI translation
    editor/
      manga_editor_screen.dart                # Native touch manga canvas & 3-mode workbench
```

---

## Local Development & Building APK

### Prerequisites
- **Flutter SDK**: `3.50.x` (Dart `^3.14.0`)
- **JDK**: Java 17 (`Temurin 17` recommended)
- **Android SDK**: Android SDK Platform 35/36 & Build-Tools (for local `flutter build apk`)

### Commands

```bash
# 1. Install packages
flutter pub get

# 2. Static analysis & unit/widget tests
flutter analyze
flutter test

# 3. Run on a connected Android device or emulator
flutter run

# 4. Build installable Android APKs
flutter build apk --debug
flutter build apk --release --split-per-abi
```

### Automated Cloud Build (No Local Android SDK Needed)
Push this repository to GitHub — [`.github/workflows/build-android.yml`](.github/workflows/build-android.yml) automatically runs `flutter analyze`, `flutter test`, and compiles `app-debug.apk`, `app-release.apk`, and split-ABI APKs (`arm64-v8a`, `armeabi-v7a`, `x86_64`) as downloadable workflow artifacts (and attaches them to GitHub Releases on `v*` tags).
