# Changelog

All notable changes to MacDeskKit are documented in this file.

## [1.0.0] - 2026-12-22

First public release of MacDeskKit for macOS (macOS 14.0+, Apple Silicon).

### Added
- **Menu bar utility (`LSUIElement`)**: Lightweight single-process, event-driven macOS menu bar app with a monochrome template icon, Caffeine active dot indicator, localized multi-line hover tooltip, and lazily constructed menu.
- **Built-in profiles**: `Normal`, `Work`, `Desktop`, `Background`, and `Night`, combining default Caffeine behavior and lid-close policy with persistence across restarts.
- **Caffeine**: Standard IOKit power assertions (`System only` and `Display and system`) with presets (`15 min`, `30 min`, `1 h`, `2 h`, `4 h`), custom timer (`1–10,080` min), indefinite mode, quick start/stop toggle remembering the last manual choice, optional automatic turn-off on battery, and a single one-shot expiry timer.
- **Lid-close control and Sleep Now**: Event-driven `IOPMrootDomain` lid monitoring with `Use profile`, `Force sleep`, `Desktop`, `macOS default`, and `Unmanaged` policies, configurable lid sleep delay (`0–30 s`), and immediate `Sleep Now`.
- **Configurable Retry on Wake**: Event-driven deferred sleep retry after unwanted full wakes with the lid closed, with configurable interval (`1, 2, 5, 10, 15, 30` min; default `10` min), max attempts per closed-lid session (`0, 1, 3, 5, 10`; default `5`), reset button, and per-session parameter snapshots. Does not interfere with `DarkWake` or `Desktop` mode.
- **Dock Lock (experimental)**: Opt-in `CGEventTap` filter guarding exposed bottom edges of external displays (`cornerMargin = 2` pt) while keeping separate Spaces, dragging, hot corners, and `Option` (`⌥`) bypass intact. In practical testing, unintended Dock jumps became rare, though occasional jumps may still occur and complete elimination is not guaranteed.
- **Cursor Portal**: Proportional cross-display cursor transitions across the full opposing boundary (`0% → 0%` to `100% → 100%`) between neighboring displays, supporting dragging and hot corners on a shared `CGEventTap` with zero-suppression `CGEventSource`. Enabled by default, can be disabled by the user, and preserves native macOS behavior on ambiguous multi-display arrangements.
- **Three-part local sleep reports**: On-demand 10-hour and 24-hour plain-text reports with (1) period summary (sleep, DarkWake, unwanted full wake, awake/powered-off/unknown time, wake reasons, retries, battery change), (2) per-session closed-lid breakdown, and (3) chronological technical log (`pmset -g log`, local `events.json`, and `pmset -g assertions`), plus one-click copy.
- **Settings and About**: Bilingual interface (`System`, `Русский`, `English`), Launch at login (`SMAppService`), settings reset, and **About MacDeskKit** window displaying the app icon, version, author, MIT license, and GitHub link.
- **Unified versioning**: Single `VERSION` source file used by `Scripts/build-app.sh` and `Scripts/build-dmg.sh`.

### Known limitations
- Distributed free via GitHub Releases with ad-hoc code signing (without an Apple Developer ID certificate or Apple notarization).
- Cursor Portal and Dock Lock have been physically verified on a MacBook with one external monitor; setups with three or more displays have not yet been physically tested.
- Dock Lock is experimental and targets the built-in display with bottom Dock and separate Spaces enabled; in practical testing unintended jumps became rare, but occasional jumps may still occur.
- Final sleep transitions are controlled by macOS, and complete absence of system wakes is not guaranteed. If Bluetooth peripherals cause unwanted wakes, turning off the device before sleep is recommended; Retry on Wake helps return the MacBook to sleep automatically.
