# MacDeskKit User Guide

**English** | [Русский](USER_GUIDE.ru.md) · [Back to README](../README.md)

This guide covers all menus, profiles, settings, sleep reports, practical scenarios, local storage, and known limitations in MacDeskKit v1.0.0.

## Contents

- [Installation and first launch](#installation-and-first-launch)
- [Accessibility permission (for Cursor Portal and Dock Lock)](#accessibility-permission-for-cursor-portal-and-dock-lock)
- [Main menu reference](#main-menu-reference)
- [Profiles](#profiles)
- [Caffeine modes and timers](#caffeine-modes-and-timers)
- [Lid policies and Sleep Now](#lid-policies-and-sleep-now)
- [Dock Lock (experimental)](#dock-lock-experimental)
- [Cursor Portal](#cursor-portal)
- [Settings reference](#settings-reference)
- [Reports and event interpretation](#reports-and-event-interpretation)
- [Practical scenarios](#practical-scenarios)
- [Privacy and local storage](#privacy-and-local-storage)
- [Building from source and tests](#building-from-source-and-tests)
- [Known limitations](#known-limitations)

## Installation and first launch

MacDeskKit is an independent, free, open-source app distributed via official **[GitHub Releases](https://github.com/aleksandr88p/MacDeskKit/releases/latest)** without Apple notarization. Because of this, macOS displays a standard security warning on first launch. Please download MacDeskKit only from the official GitHub Releases page, and do **not** disable Gatekeeper.

### Step 1 — Drag MacDeskKit into Applications and try to open it

Open the downloaded `MacDeskKit-<version>.dmg`, drag **MacDeskKit** into the **Applications** folder, and try to launch it from **Applications**.

<p align="center">
  <img src="screenshots/install-step-1-applications.jpg" alt="DMG window with MacDeskKit and Applications icons" width="480" /><br />
  <sub><em>Drag MacDeskKit into Applications and try to open it.</em></sub>
</p>

### Step 2 — Click “Done” on the macOS security warning

macOS will display **“MacDeskKit” Not Opened** because Apple cannot verify an app without notarization. Click **Done** (do **not** click *Move to Bin*).

<p align="center">
  <img src="screenshots/install-step-2-not-opened.jpg" alt="macOS warning dialog MacDeskKit Not Opened with Done button" width="320" /><br />
  <sub><em>Standard macOS warning for non-notarized apps. Click Done.</em></sub>
</p>

### Step 3 — Allow MacDeskKit in Privacy & Security

Open **System Settings → Privacy & Security** and scroll down to the **Security** section. If you downloaded MacDeskKit from the official GitHub Releases page and trust the source, click **Open Anyway** next to *"MacDeskKit" was blocked to protect your Mac*.

<p align="center">
  <img src="screenshots/install-step-3-privacy-security.jpg" alt="System Settings Privacy and Security pane with Open Anyway button for MacDeskKit" width="520" /><br />
  <sub><em>Allow this specific app in System Settings → Privacy &amp; Security.</em></sub>
</p>

### Step 4 — Confirm first launch

macOS will show a final confirmation dialog **Open “MacDeskKit”?**. Click **Open Anyway** (authenticate with your password or Touch ID if prompted). You only need to do this once — the monochrome apple-and-gear icon will appear in your menu bar.

<p align="center">
  <img src="screenshots/install-step-4-open-anyway.jpg" alt="Confirmation dialog Open MacDeskKit with Open Anyway button" width="240" /><br />
  <sub><em>Confirm first launch by clicking Open Anyway.</em></sub>
</p>

## Accessibility permission (for Cursor Portal and Dock Lock)

Granting **Accessibility** access is a **separate** macOS permission from the first-launch security approval above.

- **When it is needed:** Required only for **Cursor Portal** and **Dock Lock**.
- **When it is not needed:** Profiles, lid-close sleep control, Caffeine, Sleep Now, and local sleep reports work without Accessibility permission.
- **Path in System Settings:** **System Settings → Privacy & Security → Accessibility**

To enable it:

1. Open **System Settings → Privacy & Security → Accessibility**.
2. Find **MacDeskKit** in the list and switch the toggle **on** (if it is not listed yet, click **+** and select `MacDeskKit.app` from `Applications`).
3. Confirm with your macOS password or Touch ID if prompted.

> Because MacDeskKit uses ad-hoc signing, macOS ties Accessibility permission to the specific app binary. After updating or moving the app, you may need to toggle Accessibility off and back on (or re-add `MacDeskKit.app`).

## Main menu reference

MacDeskKit runs as a menu bar utility (`LSUIElement`) and displays a monochrome apple-and-gear icon near the clock, with a small dot indicator whenever Caffeine is active. Hovering shows a localized multi-line tooltip with the active profile (and pause state), Caffeine status, Dock Lock status, and Cursor Portal status. The menu is built lazily when opened; while closed, no UI updates or countdown timers run.

<p align="center">
  <img src="screenshots/menu-bar-icon.png" alt="MacDeskKit menu bar icon with active Caffeine dot" width="260" /><br />
  <sub><em>Monochrome menu bar icon with the active Caffeine dot indicator.</em></sub>
</p>

<p align="center">
  <img src="screenshots/menu-overview.png" alt="MacDeskKit main menu dropdown" width="280" /><br />
  <sub><em>Main menu bar dropdown in MacDeskKit v1.0.0.</em></sub>
</p>

| Menu item | Description |
| --- | --- |
| **Profile: `<current>`** | Submenu to choose one of the five built-in profiles (`Normal`, `Work`, `Desktop`, `Background`, `Night`). |
| **Start Caffeine · `<Mode>, <Duration>`** / **Caffeine · `<Mode> · <Time>`** | Quick toggle to start Caffeine using your last manually chosen mode and duration, or stop it when active (showing a live `H:MM:SS` countdown only while the menu is open). |
| **Caffeine** | Submenu to start **System only** or **Display and system** with a preset, custom, or indefinite timer, or turn Caffeine off. |
| **Lid: `<effective policy>`** | Shows the active lid-close policy after applying profile rules or overrides. Opens the submenu to choose `Use profile`, `Force sleep`, `Desktop`, `macOS default`, or `Unmanaged`. |
| **Sleep Now** | Cancels any pending lid-sleep timer, releases MacDeskKit's power assertions, and immediately calls `IOPMSleepSystem` (even with the lid open). |
| **Dock Lock · `<status>`** | Shows the current state (`off`, `waiting for a supported display setup`, `permission required`, `event tap unavailable`, `event tap active`) and toggles Dock Lock with a checkmark. Clicking when permission is required requests the Accessibility prompt. |
| **Cursor Portal · `<status>`** | Shows the current state (`off`, `waiting for a supported display setup`, `permission required`, `event tap unavailable`, `active`) and toggles Cursor Portal globally with a checkmark. |
| *Last error* | Shown only if an error occurred; hovering reveals the technical message in a tooltip. |
| **Reports** | Submenu to open the 10-hour or 24-hour report window, or immediately generate and copy the 24-hour report to the clipboard. |
| **Pause** / **Resume** | Suspends or resumes automatic management (cancels pending sleep/retry timers, releases Caffeine assertions, and suspends Dock Lock and Cursor Portal). |
| **Settings…** (`⌘,`) | Opens the MacDeskKit Settings window. |
| **About MacDeskKit** | Opens the About window showing the app icon, current version, author, MIT license, and GitHub link. |
| **Quit MacDeskKit** (`⌘Q`) | Stops observers, releases all power assertions and the shared pointer event tap, writes a `quit` entry to the local journal, and exits. |

<p align="center">
  <img src="screenshots/about-window.png" alt="About MacDeskKit window" width="280" /><br />
  <sub><em>About MacDeskKit window showing version 1.0.0, author, MIT license, and GitHub link.</em></sub>
</p>

## Profiles

A profile defines the default Caffeine mode (while the lid is open) and the default lid-close policy (when **Lid → Use profile** is selected). Your selected profile persists across launches. Switching profiles clears any manual Caffeine timer and resets automatic suppression.

<p align="center">
  <img src="screenshots/menu-profiles.png" alt="MacDeskKit Profile submenu" width="380" /><br />
  <sub><em>Profile submenu with all five built-in profiles (Normal selected by default).</em></sub>
</p>

| Profile | Display awake (lid open) | Idle system sleep blocked (lid open) | On lid close (**Use profile**) | Releases Caffeine on lid close |
| --- | --- | --- | --- | --- |
| **Normal** | No | No | Requests sleep | Yes |
| **Work** | Yes | Yes | Requests sleep | Yes |
| **Desktop** | Yes | Yes | Lets macOS manage closed-display mode | No |
| **Background** | No | Yes | Requests sleep | Yes |
| **Night** | No | No | Requests sleep | Yes |

- **Normal** — Default profile. Follows macOS automatic sleep rules while the lid is open, and requests sleep when closed.
- **Work** — Keeps both the display and system awake while the lid is open (reading, presentations, monitoring). Closing the lid releases Caffeine and requests sleep.
- **Desktop** — Keeps both the display and system awake and lets macOS keep an external display active in closed-display (clamshell) mode.
- **Background** — Keeps the Mac awake for downloads, builds, or backups while allowing the screen to turn off. Closing the lid releases Caffeine and requests sleep.
- **Night** — Intended for overnight diagnostics and managing unwanted wakes. In v1.0.0, its runtime rules match **Normal**.

## Caffeine modes and timers

MacDeskKit uses standard IOKit power assertions:

- **System only** — Creates `PreventUserIdleSystemSleep`. Your Mac stays awake for background work while the display can dim and turn off normally.
- **Display and system** — Creates both `PreventUserIdleSystemSleep` and `PreventUserIdleDisplaySleep`. Both your Mac and display stay awake.

<p align="center">
  <img src="screenshots/menu-caffeine.png" alt="MacDeskKit Caffeine submenu" width="420" /><br />
  <sub><em>Caffeine submenu with System only, Display and system, and Turn off Caffeine.</em></sub>
</p>

Available durations for both modes:

- **Presets**: `15 min`, `30 min`, `1 h`, `2 h`, `4 h`.
- **Until turned off**: Stays active until turned off, profile change, pause, quit, lid close (outside `Desktop`), or switching to battery (if enabled).
- **Custom timer…**: Accepts any whole number from **1 to 10,080 minutes** (up to 7 days).

Additional behavior:

- Uses a single one-shot expiry timer. No background countdown runs while the menu is closed.
- If a timer expires during sleep, MacDeskKit checks expiry on full wake and releases the assertion.
- **Turn off Caffeine** releases assertions and suppresses the current profile's automatic Caffeine until you switch profiles or start Caffeine again.
- Starting manual Caffeine is blocked while paused, while the lid is closed outside `Desktop`, or while on battery when **Turn off Caffeine on battery** is enabled.

## Lid policies and Sleep Now

The **Lid** menu title shows the **effective** policy (for example, `Lid: Force sleep`), while the checkmark inside the submenu shows your **selected** option (for example, `Use profile`).

<p align="center">
  <img src="screenshots/menu-lid-policy.png" alt="MacDeskKit Lid policy submenu" width="400" /><br />
  <sub><em>Lid submenu showing Use profile selected while the effective policy is Force sleep.</em></sub>
</p>

| Option | Behavior on lid close |
| --- | --- |
| **Use profile** | Default. Uses the active profile's lid policy (`Force sleep` for `Normal`, `Work`, `Background`, `Night`; `Desktop` for `Desktop`). |
| **Force sleep** | Overrides the profile and schedules `IOPMSleepSystem` after the configured delay, even when AC power and an external display are connected. |
| **Desktop** | Overrides the lid policy to let macOS manage closed-display mode with an external monitor. Does not enable Caffeine automatically (use the **Desktop profile** if you also want Caffeine). |
| **macOS default** | Leaves lid-close sleep decisions to macOS without sending sleep requests. |
| **Unmanaged** | Leaves lid-close sleep decisions to macOS. In v1.0.0, behaves identically to **macOS default**. |

**How forced sleep works:**

1. Monitors `IOPMrootDomain` lid notifications and reacts only when `kClamshellStateBit` transitions from open to closed.
2. Releases MacDeskKit's own Caffeine assertions before calling `IOPMSleepSystem`.
3. Waits for **Lid sleep delay** (`0–30 s`, default `1 s`).
4. Re-checks that the app is not paused, the effective policy is still `Force sleep`, and the lid is still closed. Reopening the lid or macOS entering sleep cancels the pending timer.
5. Calls `IOPMSleepSystem`. Always check **Reports** to confirm actual system sleep in the macOS power log.

**Sleep Now** skips the delay, cancels any pending timer, releases MacDeskKit's assertions, and calls `IOPMSleepSystem` immediately — even with the lid open.

## Dock Lock (experimental)

With **Displays have separate Spaces** enabled and the Dock positioned at the bottom, moving the pointer down at the bottom edge of an external monitor can pull the Dock away from the MacBook screen. **Dock Lock** is an opt-in experimental filter designed to reduce these accidental jumps without modifying Dock preferences, restarting the Dock, or using private APIs.

### How it works

1. Activates when Dock Lock is enabled, the app is not paused, the lid is open, **Displays have separate Spaces** is enabled, the Dock orientation is `bottom`, and both the built-in display and at least one non-mirrored external display are active.
2. Requires Accessibility permission (`AXIsProcessTrusted`).
3. Shares a single session `CGEventTap` with Cursor Portal and adjusts `mouseMoved` pointer `Y` one unit inward along **exposed bottom edges** of external displays (preserving `X`, shared display transitions, and window dragging).
4. Leaves a **2-point zone** near each bottom corner so bottom hot corners remain accessible.
5. Re-checks display topology on screen parameter changes, wake, and lid transitions (including a 500 ms follow-up check), and attempts one automatic recovery if macOS disables the tap.
6. Does **not** log pointer coordinates, movement, or keystrokes.

### Temporary bypass with Option

Hold **Option** (`⌥`) to temporarily bypass the Dock Lock filter and intentionally summon the Dock on an external monitor.

### Practical testing and limitations

- **Experimental**: In practical daily testing, unintended Dock jumps became rare, though occasional jumps may still occur and complete elimination is not guaranteed.
- **Built-in display only**: Targets keeping the Dock on the built-in display; arbitrary display selection is not implemented in v1.0.0.
- **Bottom Dock + separate Spaces only**: Stays in `waiting for a supported display setup` if the Dock is on the left/right, separate Spaces are disabled, the lid is closed, or only one display is active.
- **No forced relocation**: Prevents accidental jumps, but does not run synthetic gestures or private APIs to pull the Dock back if it has already moved.
- **CPU overhead during continuous movement**: In 15-second probe runs during continuous pointer motion, an active `CGEventTap` averaged ~1.8–2.1% of one CPU core (vs. 0.015–0.020% without a tap). See [performance.md](performance.md#short-comparison-during-continuous-motion).

## Cursor Portal

When neighboring monitors have different sizes, resolutions, or offsets, macOS normally blocks the cursor along overhanging edges. **Cursor Portal** maps transitions proportionally across the entire opposing boundary (`0% → 0%` through `100% → 100%`) in both directions, including across the overlapping section.

- **Enabled by default**: Active globally by default, can be disabled anytime from the menu bar or Settings, persists across restarts, and is independent of profiles and Dock Lock.
- **Automatic topology**: Works for top/bottom and left/right arrangements regardless of scaling or orientation, stays inactive on a single display, and preserves native macOS behavior on ambiguous multi-display edges.
- **Smooth feel**: Triggers only when moving past a boundary (not on hover), preserves window/file dragging and hot corners (`4`-pt margin, `80`-ms cooldown), and posts through a zero-suppression `CGEventSource` so transitions happen without a pause.

## Settings reference

Open **Settings…** (`⌘,`) from the menu bar.

<p align="center">
  <img src="screenshots/settings-window.png" alt="MacDeskKit Settings window" width="440" /><br />
  <sub><em>MacDeskKit Settings window showing language, lid sleep delay, power and retry options, launch at login, Dock Lock, Cursor Portal, and reset.</em></sub>
</p>

- **Language** (`System`, `Русский`, `English`): Switches the UI and report language immediately. `System` selects Russian if Russian is the first preferred macOS language, otherwise English. Profile names and raw `pmset`/journal keys stay in English.
- **Lid sleep delay** (`0 s` to `30 s`, default `1 s`): Wait time after lid close before calling `IOPMSleepSystem`. Reopening the lid, changing policy/delay, or pausing cancels a pending timer.
- **Turn off Caffeine on battery** (off by default): Immediately releases Caffeine assertions when unplugged and prevents starting Caffeine on battery. Does not affect third-party apps or `caffeinate`.
- **Retry after full wake with the lid closed** (experimental, off by default): Schedules an event-driven one-shot sleep retry if macOS experiences an unwanted **full wake** while the lid stays closed.
  - **Sleep retry interval**: `1, 2, 5, 10, 15, 30` min (recommended default: `10 min`).
  - **Max retries per session**: `0, 1, 3, 5, 10` (recommended default: `5`; `0` disables retries without affecting initial lid-close sleep).
  - **Reset retry defaults**: Restores `10 min` and `5`.
  - Parameters are snapshotted per continuous closed-lid session and apply starting from the next session. Pending retries cancel on lid open, system sleep, policy change, disable, pause, or quit. Does not act on `DarkWake` or `Desktop` mode.
- **Launch at login**: Registers or unregisters `MacDeskKit.app` with macOS Login Items (`SMAppService.mainApp`). Applies to the current app bundle location.
- **Dock Lock (experimental)**: Mirrors the menu bar Dock Lock toggle.
- **Cursor Portal (cross-display cursor)**: Mirrors the menu bar Cursor Portal toggle.
- **Reset settings…**: Prompts for confirmation, stops Caffeine, restores defaults (`Normal`, `Use profile`, `1 s` delay, `retryOnWake = false`, `retryIntervalMinutes = 10`, `retryMaxAttempts = 5`, `stopOnBattery = false`, `paused = false`, `language = System`, `dockEnabled = false`, `cursorPortalEnabled = true`), and unregisters Launch at login. Does not delete `events.json` or revoke Accessibility permissions.

## Reports and event interpretation

MacDeskKit generates plain-text diagnostic reports **on demand** in a background utility task. No log reading runs while idle.

<p align="center">
  <img src="screenshots/menu-reports.png" alt="MacDeskKit Reports submenu" width="400" /><br />
  <sub><em>Reports submenu with 10-hour and 24-hour report windows and one-click 24-hour clipboard copy.</em></sub>
</p>

Each report has three parts:

1. **Period summary** — Aggregated metrics for the selected `10 h` or `24 h` window: confirmed system sleep and share of the period, `DarkWake` count/duration, unwanted closed-lid `Full Wake` count/duration, awake time, powered-off time (via Darwin `utmpx`; quitting MacDeskKit is never counted as computer shutdown), unknown intervals, total closed-lid time and session count, categorized wake reasons, sleep retries and limit status, and logged battery charge change.
2. **Closed-lid sessions** — Chronological breakdown of each closed-lid session clipped to the report window: start/end, duration, actual sleep and share, `DarkWake`, unwanted `Full Wake`, and the exact retry parameters (`interval`, `max attempts`, retries executed, limit reached) active during that session (older sessions without recorded config are marked `unknown`).
3. **Technical log** — Chronological source data:
   - **System events** from `/usr/bin/pmset -g log` (`Sleep`, `Full wake`, `DarkWake`, battery readings).
   - **MacDeskKit actions** from `events.json` (`launch`, `quit`, `profile`, `paused`, `lid`, `power_source`, `displays_changed`, `caffeine_*`, `power_assertion`, `sleep_*`, `full_wake_callback`, `dock_*`, `cursor_portal_*`, `pointer_tap_recovery`, `error`).
   - **Current power assertions** from `/usr/bin/pmset -g assertions` captured at report time.

> Review a report before sharing it publicly, as `pmset` output contains process names, PIDs, and power history.

## Practical scenarios

1. **Sleep reliably with AC power and an external monitor**: Use **Profile → Normal** and **Lid → Use profile**. Closing the lid releases own assertions, waits **Lid sleep delay**, and requests `IOPMSleepSystem`. Confirm `Software Sleep` in **Reports → 10-hour report…**.
2. **Work with an external monitor and the lid closed (Desktop / clamshell)**: Choose **Profile → Desktop** (with **Lid → Use profile**), connect AC power and your display, then close the lid.
3. **Run a long download or build with the screen off**: Choose **Profile → Background** or **Caffeine → System only** with a timer. Enable **Turn off Caffeine on battery** to stop automatically when unplugged.
4. **Move smoothly across mismatched displays**: Keep **Cursor Portal** enabled (default) and grant Accessibility permission.
5. **Diagnose overnight wakes**: Leave **Profile → Normal** (or **Night**) and enable **Retry after full wake with the lid closed** if peripherals wake the Mac. In the morning, inspect **Reports → 10-hour report…** to compare `DarkWake`, `Full wake` reasons, and current power assertions.

## Privacy and local storage

- **Zero network access**: No network requests, telemetry, or analytics.
- **No input logging**: Neither Dock Lock nor Cursor Portal records pointer coordinates, keystrokes, or window titles.
- **Preferences**: Stored locally in `UserDefaults` under `preferences.v1`.
- **Event journal**: Stored locally at `~/Library/Application Support/MacDeskKit/events.json` (atomic writes, pruned to 14 days, capped at 5 MB and 2,048 entries).
- **Reports**: Generated on demand and kept local unless you copy and share them yourself.

## Building from source and tests

```sh
sh Scripts/build-app.sh
```

The build script reads the version from [`VERSION`](../VERSION), compiles `MacDeskKit` in Release mode with zero third-party dependencies (Swift 6.0+ and Apple Command Line Tools), packages `build/MacDeskKit.app`, validates `Info.plist`, applies strict ad-hoc code signing, and refreshes LaunchServices/Spotlight metadata.

Automated test suites (Swift Testing):
- `ModelTests`, `DockLockTests`, `CursorPortalTests`, `SleepRetryTests`, `SleepSummaryTests`, `MenuMarkTests`, and `MacDeskKitProbe/Tests/DockProbeTests`.
- Built-in smoke check: `build/MacDeskKit.app/Contents/MacOS/MacDeskKit --verify` (uses isolated temporary defaults and journal).

## Known limitations

- **Unsigned / non-notarized distribution**: Distributed free via GitHub Releases with ad-hoc code signing (without Apple Developer ID or notarization). First launch requires confirming **Open Anyway** in **System Settings → Privacy & Security**, and Accessibility permission is tied to the specific build.
- **Multi-monitor testing**: **Cursor Portal** and **Dock Lock** have been physically verified on a MacBook with one external monitor. Setups with three or more displays have not yet been physically tested.
- **System wakes & Bluetooth peripherals**: macOS always makes the final sleep decision, and complete absence of system wakes is not guaranteed. Public non-root Apple APIs cannot disconnect system-managed BLE HID mice before sleep; if a Bluetooth peripheral causes unwanted wakes, turning that device off before sleep is recommended, and **Retry after full wake with the lid closed** helps return the MacBook to sleep automatically.
- **Dock Lock (experimental)**: Targets the built-in display with bottom Dock and separate Spaces only; unintended jumps became rare in practical testing, but occasional jumps may still occur.
- **Identical profile/policy pairs**: `Night` behaves like `Normal`, and `Unmanaged` behaves like `macOS default` in v1.0.0.
- **Extended benchmarks**: Formal multi-night battery drain pairs and benchmarks across additional Mac models remain open.
