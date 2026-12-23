<p align="center">
  <img src="Assets/AppIcon.png" alt="MacDeskKit app emblem" width="128" />
</p>

# MacDeskKit

**English** | [Русский](README.ru.md) · **Website:** [aleksandr88p.github.io/MacDeskKit](https://aleksandr88p.github.io/MacDeskKit/)

<p align="left">
  <a href="https://github.com/aleksandr88p/MacDeskKit/releases/latest"><img src="https://img.shields.io/github/v/release/aleksandr88p/MacDeskKit?label=Release&style=flat" alt="Latest Release" height="20" /></a>
  <a href="https://github.com/aleksandr88p/MacDeskKit/releases"><img src="https://img.shields.io/github/downloads/aleksandr88p/MacDeskKit/total?label=Downloads&style=flat" alt="Total Downloads" height="20" /></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/License-MIT-blue?style=flat" alt="MIT License" height="20" /></a>
  <a href="#system-requirements"><img src="https://img.shields.io/badge/macOS-14.0%2B-lightgrey?style=flat" alt="macOS 14.0+" height="20" /></a>
  <a href="#system-requirements"><img src="https://img.shields.io/badge/Apple%20Silicon-arm64-black?style=flat" alt="Apple Silicon arm64" height="20" /></a>
</p>

MacDeskKit is a lightweight, single-process macOS menu bar utility for MacBook. It helps your MacBook sleep reliably when you close the lid with an external monitor connected, keeps your Mac or screen awake on demand (Caffeine), moves your cursor smoothly across mismatched monitors (**Cursor Portal**), generates local sleep reports, and includes an experimental **Dock Lock**.

**Download:** [Latest DMG on GitHub Releases](https://github.com/aleksandr88p/MacDeskKit/releases/latest) (macOS 14.0+, Apple Silicon `arm64`)

> [!IMPORTANT]
> **First launch (no Apple notarization):** MacDeskKit is an independent, free, open-source app and is not notarized by Apple, so macOS may display a security warning on first launch. Download MacDeskKit only from the official [GitHub Releases](https://github.com/aleksandr88p/MacDeskKit/releases/latest) page and follow the [step-by-step installation guide](docs/USER_GUIDE.md#installation-and-first-launch) (also available on the [website](https://aleksandr88p.github.io/MacDeskKit/#install)).

## Why MacDeskKit?

- **Reliable lid-close sleep & Desktop mode**: Request system sleep when closing the lid even on AC power with an external monitor, or switch to **Desktop** to keep working with the lid closed. Five built-in profiles (`Normal`, `Work`, `Desktop`, `Background`, `Night`) cover everyday setups.
- **Flexible Caffeine**: Keep the **system only** or **display and system** awake with presets, a custom timer (up to 7 days), or indefinitely, with one-click toggle, optional auto-stop on battery, and a subtle dot on the menu bar icon.
- **Retry on Wake (experimental)**: Optionally return a closed MacBook to sleep on a configurable schedule if peripherals or system events trigger an unwanted full wake — without interfering with `DarkWake` or `Desktop` mode.
- **Cursor Portal**: Move the cursor proportionally across the entire opposing edge of neighboring monitors (`0% → 0%` to `100% → 100%`) regardless of screen sizes or offsets, including while dragging windows. Enabled by default, can be disabled anytime, and preserves native macOS behavior on ambiguous layouts.
- **Dock Lock (experimental)**: Opt-in bottom-edge filter that helps keep the Dock on your MacBook screen without disabling separate Spaces (hold `Option` to bypass). In practical testing, unintended Dock jumps became rare, though occasional jumps may still occur.
- **Local sleep reports**: On-demand 10- and 24-hour plain-text reports summarizing sleep time, `DarkWake`, unwanted full wakes, closed-lid sessions, wake reasons, and current power assertions.
- **Lightweight, private, bilingual**: Event-driven (no background polling), zero network requests, no input logging, zero third-party dependencies, and full English/Russian UI.

## Screenshots

<p align="center">
  <img src="docs/screenshots/menu-overview.png" alt="MacDeskKit main menu with Caffeine, Dock Lock, and Cursor Portal active" width="260" />
  &nbsp;&nbsp;
  <img src="docs/screenshots/settings-window.png" alt="MacDeskKit Settings window" width="380" /><br />
  <sub><em>Main menu bar dropdown (Caffeine, Dock Lock, and Cursor Portal active) and Settings window. Additional screenshots are available in the <a href="docs/USER_GUIDE.md">User Guide</a>.</em></sub>
</p>

## System requirements

- **macOS**: 14.0 (Sonoma) or later. Tested on MacBook Air M4 (Apple Silicon `arm64`, macOS 27.2.1).
- **Architecture**: The prebuilt v1.0.0 DMG is built for **Apple Silicon (`arm64`)**; **Intel Macs are not supported** by this prebuilt release.
- **Hardware**: Designed for MacBook laptops (built-in display + lid sensor). External display features require an external monitor.
- **Building from source** (optional): Swift 6.0+ and Apple Command Line Tools.

## Download and installation

MacDeskKit is distributed free and open-source via official **[GitHub Releases](https://github.com/aleksandr88p/MacDeskKit/releases/latest)** (DMG) without Apple notarization.

> [!NOTE]
> Because MacDeskKit is not notarized by Apple, macOS will block the first launch until you allow it in **System Settings → Privacy & Security**. See the full **[step-by-step installation guide with screenshots](docs/USER_GUIDE.md#installation-and-first-launch)** (or on the [official website](https://aleksandr88p.github.io/MacDeskKit/#install)).

### Quick steps (DMG)

1. Download the latest `MacDeskKit-<version>.dmg` from official [GitHub Releases](https://github.com/aleksandr88p/MacDeskKit/releases/latest).
2. Open the DMG, drag `MacDeskKit.app` into `Applications`, and try to launch it.
3. Click **Done** on the **“MacDeskKit” Not Opened** dialog, then open **System Settings → Privacy & Security → Security**, click **Open Anyway** next to MacDeskKit, and confirm **Open Anyway** in the confirmation dialog. Do **not** disable Gatekeeper.
4. Look for the monochrome apple-and-gear icon in the menu bar. For **Cursor Portal** and **Dock Lock**, separately grant Accessibility permission in **System Settings → Privacy & Security → Accessibility** (see [Accessibility permission](docs/USER_GUIDE.md#accessibility-permission-for-cursor-portal-and-dock-lock)).

### Build from source

```sh
sh Scripts/build-app.sh
```

This builds `build/MacDeskKit.app` in Release mode (reading the version from [`VERSION`](VERSION)) with ad-hoc signing. To package a DMG locally, run `sh Scripts/build-dmg.sh`.

## macOS permissions

| Feature | Permission | Notes |
| --- | --- | --- |
| Profiles, Caffeine, lid control, Sleep Now, local reports | None | Uses standard user-session IOKit APIs and `pmset` on demand. |
| Launch at login | Login Items approval (if prompted) | Managed via `SMAppService` in **System Settings → Login Items**. |
| Dock Lock & Cursor Portal | Accessibility | Enable `MacDeskKit.app` in **System Settings → Privacy & Security → Accessibility**. |

Because the app is ad-hoc signed, macOS ties Accessibility permission to the specific build; after updating or moving the app, you may need to re-enable it. All other features work without Accessibility.

## Known limitations

- **No Apple Developer ID / notarization**: Distributed free with ad-hoc signing; first launch requires **Open Anyway** in Privacy & Security.
- **Multi-monitor testing**: **Cursor Portal** and **Dock Lock** have been physically verified on a MacBook with one external monitor. Setups with three or more displays have not yet been physically tested.
- **Dock Lock is experimental**: Targets the built-in display with bottom Dock and separate Spaces only; unintended jumps became rare in practical testing, but occasional cases may still occur.
- **System wakes & Bluetooth peripherals**: macOS always controls final sleep, and complete absence of system wakes is not guaranteed. If a Bluetooth peripheral causes unwanted wakes, turning that device off before sleep is recommended; **Retry after full wake with the lid closed** helps return the MacBook to sleep automatically.
- **Identical profile/policy pairs**: `Night` currently matches `Normal`, and `Unmanaged` matches `macOS default`.

## Documentation and feedback

- **Detailed manual**: [User Guide (English)](docs/USER_GUIDE.md) · [Руководство пользователя (Русский)](docs/USER_GUIDE.ru.md)
- **Roadmap & changelog**: [Roadmap](ROADMAP.md) · [Дорожная карта](ROADMAP.ru.md) · [CHANGELOG.md](CHANGELOG.md)
- **Feedback**: [Bug Report](https://github.com/aleksandr88p/MacDeskKit/issues/new?template=bug_report.yml) · [Feature Request](https://github.com/aleksandr88p/MacDeskKit/issues/new?template=feature_request.yml)
- **Technical docs**: [Plan](PLAN.md) · [Progress](PROGRESS.md) · [Requirements](REQUIREMENTS.md) · [Decisions](DECISIONS.md) · [Feasibility](docs/feasibility.md) · [Performance](docs/performance.md)

## License

MacDeskKit is released under the [MIT License](LICENSE). Copyright (c) 2026 Aleksandr Pylaev.
