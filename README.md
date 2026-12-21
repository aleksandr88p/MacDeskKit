<p align="center">
  <img src="Assets/AppIcon.png" alt="MacDeskKit app emblem" width="128" />
</p>

# MacDeskKit

**English** | [Русский](README.ru.md)

[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)

MacDeskKit is a lightweight, single-process macOS menu bar utility for MacBook. It manages what happens when you close the lid, keeps your Mac or display awake on demand (Caffeine), generates local sleep and wake reports, and includes an experimental **Dock Lock** to prevent the Dock from jumping to an external monitor.

> **Status: Local Preview (v0.1.0)**
> This documentation describes the current local preview build tested on a MacBook Air M4 (macOS 27.2.1). It is built locally from source with ad-hoc code signing. Public releases and DMG installers have not yet been published. **Dock Lock** and **sleep retry** are experimental features and are still undergoing daily testing.

<p align="center">
  <img src="docs/screenshots/menu-overview.png" alt="MacDeskKit main menu bar dropdown" width="260" /><br />
  <sub><em>MacDeskKit main menu bar dropdown with Normal profile, Caffeine off, forced lid sleep, and experimental Dock Lock active.</em></sub>
</p>

## Table of contents

- [Key features](#key-features)
- [System requirements](#system-requirements)
- [Installation and launch](#installation-and-launch)
- [Building from source](#building-from-source)
- [System permissions](#system-permissions)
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
- [Architecture and tests](#architecture-and-tests)
- [Known limitations](#known-limitations)
- [Technical documentation](#technical-documentation)
- [License](#license)

## Key features

- **Event-driven design**: Uses IOKit notifications (`IOPMrootDomain`, system power, and battery source), AppKit display notifications, and a one-shot timer for timed Caffeine sessions. No background polling loops or extra helper processes.
- **Lid-close control**: Requests system sleep (`IOPMSleepSystem`) when you close the lid, even if AC power and an external display are connected, or leaves macOS closed-display mode active when you choose **Desktop**.
- **Built-in profiles**: Five profiles (`Normal`, `Work`, `Desktop`, `Background`, `Night`) that combine default Caffeine behavior and lid-close policy.
- **Caffeine**: Keep either the **system only** or **display and system** awake for a preset duration, a custom timer, or indefinitely, with optional automatic shutdown on battery power.
- **Local sleep diagnostics**: On-demand 10-hour and 24-hour plain-text reports combining `pmset -g log` events, MacDeskKit's own action journal, and current power assertions from `pmset -g assertions`.
- **Experimental Dock Lock**: Opt-in `CGEventTap` filter that blocks repeated downward pointer presses at exposed bottom edges of external monitors so the Dock stays on the built-in display while preserving separate Spaces.
- **Cursor Portal**: Proportional cross-display cursor movement across the entire opposing boundary between neighboring monitors (`0%→0%` through `100%→100%`) regardless of display sizes, resolutions, or alignment.
- **Bilingual interface**: Russian and English UI (`System`, `Русский`, `English`).

## System requirements

- **macOS**: 14.0 or later (`LSMinimumSystemVersion = 14.0`). The current preview has been tested on a MacBook Air M4 (`Mac16,12`) running macOS 27.2.1 (`26B131`).
- **Build tools** (to compile from source): Swift 6.0+ and Apple Command Line Tools. No third-party dependencies or package managers are required.
- **Hardware**: Designed for MacBook laptops (built-in display + lid sensor). External display features require a supported monitor setup.

## Installation and launch

There is currently no prebuilt DMG or Homebrew formula. To run MacDeskKit, build the local `.app` bundle from source (see below) and open it:

1. Build `build/MacDeskKit.app` using `Scripts/build-app.sh`.
2. Open the `build` folder in Finder and launch `MacDeskKit.app` (double-click, or run `open build/MacDeskKit.app`).
3. MacDeskKit runs as a menu bar utility (`LSUIElement`), so it does not appear in the Dock or Command-Tab switcher. Look for its monochrome icon near the clock in the menu bar.
4. Click the icon to open the menu.

## Building from source

```sh
sh Scripts/build-app.sh
```

What the script does:

1. Sets `CLANG_MODULE_CACHE_PATH` to `.build/ModuleCache`.
2. Compiles the `MacDeskKit` product in Release mode using `swift build --disable-sandbox --configuration release --product MacDeskKit`.
3. Assembles `build/MacDeskKit.app` with `Contents/MacOS/MacDeskKit` and `Contents/Info.plist` (bundle ID `local.macdeskkit.app`, version `0.1.0`, build `1`, `LSUIElement = true`).
4. Validates `Info.plist` with `/usr/bin/plutil -lint`.
5. Applies ad-hoc code signing (`codesign --force --sign -`) and verifies the signature (`codesign --verify --strict`).

## System permissions

| Feature | Permission required | Notes |
| --- | --- | --- |
| Profiles, Caffeine, lid control, Sleep Now, Pause, Settings | None | Uses standard user-session IOKit APIs (`IOPMAssertionCreateWithName`, `IOPMSleepSystem`, `IORegisterForSystemPower`). |
| Local reports | None | Reads `/usr/bin/pmset -g log` and `/usr/bin/pmset -g assertions` on demand as the current user. |
| Launch at login | macOS Login Items approval (if requested) | Uses `SMAppService.mainApp`. If status is `requiresApproval`, MacDeskKit opens System Settings → Login Items. |
| Dock Lock & Cursor Portal | Accessibility (`AXIsProcessTrusted`) | Required to create the shared active `CGEventTap` for pointer handling. Grant access in **System Settings → Privacy & Security → Accessibility** for the exact `MacDeskKit.app` you are running. |

> Because the preview uses ad-hoc code signing, macOS ties the Accessibility permission to that specific build. If you rebuild or move the app, you may need to re-enable it in System Settings.

If Accessibility permission is denied or unavailable, all other MacDeskKit features continue working normally.

## Main menu reference

The menu bar icon changes to match the active profile (or `pause.circle` when paused). Hovering shows `MacDeskKit · <Profile>`. The menu is built lazily every time you open it; while closed, no UI updates or countdown timers run.

| Menu item | Description |
| --- | --- |
| **Profile: `<current>`** | Submenu to select one of the five built-in profiles (`Normal`, `Work`, `Desktop`, `Background`, `Night`). |
| **Caffeine** | Submenu to start **System only** or **Display and system** with a preset, custom, or indefinite timer, or turn Caffeine off. |
| *Caffeine status line* | Disabled status row showing either `Caffeine off` or `<Mode> · H:MM:SS` / `<Mode> · until turned off`. Updates once per second only while the menu is open. |
| **Lid: `<effective policy>`** | Displays the currently active lid-close policy after applying profile rules or overrides. Opens the submenu to choose `Use profile`, `Force sleep`, `Desktop`, `macOS default`, or `Unmanaged`. |
| **Sleep Now** | Cancels any pending lid-sleep timer, releases MacDeskKit's power assertions, and immediately calls `IOPMSleepSystem` (even with the lid open). |
| **Dock Lock · `<status>`** | Shows the current state (`off`, `waiting for a supported display setup`, `permission required`, `event tap unavailable`, `event tap active`) and toggles Dock Lock with a checkmark. When permission is required, clicking it requests the Accessibility prompt. |
| **Cursor Portal · `<status>`** | Shows the current state (`off`, `waiting for a supported display setup`, `permission required`, `event tap unavailable`, `active`) and toggles Cursor Portal globally with a checkmark (enabled by default, independent of profiles and Dock Lock). |
| *Last sleep result* | Shown after a sleep request is made (e.g., `macOS accepted the sleep request` or `Sleep request failed`). |
| *Last error* | Shown if an error occurred; hovering reveals the technical message in a tooltip. |
| **Reports** | Submenu to open the 10-hour or 24-hour report window, or immediately generate and copy the 24-hour report to the clipboard. |
| **Pause** / **Resume** | Suspends or resumes automatic management. |
| **Settings…** (`⌘,`) | Opens the MacDeskKit Settings window. |
| **Quit MacDeskKit** (`⌘Q`) | Stops observers, releases all power assertions and the Dock Lock event tap, writes a `quit` entry to the local journal, and exits. |

> **Note:** In the screenshot above, the cached `Last sleep result` line appears in Russian (`Запрос сна принят macOS`) because the language was switched from Russian to English after that sleep request occurred. The string updates in the selected language on the next sleep request.

## Profiles

A profile defines the default Caffeine mode (while the lid is open) and the default lid-close policy (when **Lid → Use profile** is selected). Your selected profile is saved across launches. Switching profiles clears any manual Caffeine timer and resets automatic suppression.

<p align="center">
  <img src="docs/screenshots/menu-profiles.png" alt="MacDeskKit Profile submenu" width="378" /><br />
  <sub><em>The Profile submenu showing all five built-in profiles. Normal is selected by default.</em></sub>
</p>

| Profile | Icon | Display awake (lid open) | Idle system sleep blocked (lid open) | On lid close (with **Use profile**) | Releases Caffeine on lid close |
| --- | --- | --- | --- | --- | --- |
| **Normal** | `laptopcomputer` | No | No | Requests sleep | Yes |
| **Work** | `sun.max` | Yes | Yes | Requests sleep | Yes |
| **Desktop** | `display` | Yes | Yes | Lets macOS manage closed-display mode | No |
| **Background** | `bolt` | No | Yes | Requests sleep | Yes |
| **Night** | `moon` | No | No | Requests sleep | Yes |

- **Normal** — Default profile. Follows macOS automatic sleep rules while the lid is open, and requests sleep when closed.
- **Work** — Keeps both the display and system awake while the lid is open (e.g., reading, presentations, or monitoring). Closing the lid releases Caffeine and requests sleep.
- **Desktop** — Keeps both the display and system awake and lets macOS keep an external display active in closed-display (clamshell) mode.
- **Background** — Keeps the Mac awake so downloads, builds, or backups continue while the screen is allowed to turn off. Closing the lid releases Caffeine and requests sleep.
- **Night** — Intended for overnight diagnostics and managing unwanted wakes. In the current preview, its runtime rules match **Normal**.

## Caffeine modes and timers

MacDeskKit implements Caffeine using standard IOKit power assertions:

- **System only** — Creates `PreventUserIdleSystemSleep`. Your Mac stays awake for background work while the display can dim and turn off normally.
- **Display and system** — Creates both `PreventUserIdleSystemSleep` and `PreventUserIdleDisplaySleep`. Both your Mac and display stay awake.

<p align="center">
  <img src="docs/screenshots/menu-caffeine.png" alt="MacDeskKit Caffeine submenu" width="433" /><br />
  <sub><em>The Caffeine submenu with System only, Display and system, and Turn off Caffeine (disabled when inactive).</em></sub>
</p>

Available durations for both modes:

- **Presets**: `15 min`, `30 min`, `1 h`, `2 h`, `4 h`
- **Until turned off**: Stays active until you turn it off, switch profiles, pause, quit, close the lid (outside `Desktop`), or switch to battery (if enabled).
- **Custom timer…**: Opens a dialog accepting any whole number from **1 to 10,080 minutes** (up to 7 days).

Additional behavior:

- Only a single one-shot timer is scheduled for expiration. No background countdown runs while the menu is closed.
- If a timer expires while the Mac is asleep, MacDeskKit checks expiry on full wake and releases the assertion.
- **Turn off Caffeine** releases the assertions and suppresses the current profile's automatic Caffeine until you switch profiles or start Caffeine again.
- Starting manual Caffeine is blocked while paused, while the lid is closed outside the `Desktop` profile, or while on battery when **Turn off Caffeine on battery** is enabled.

## Lid policies and Sleep Now

The **Lid** menu title shows the **effective** policy (for example, `Lid: Force sleep`), while the checkmark inside the submenu shows your **selected** option (for example, `Use profile`).

<p align="center">
  <img src="docs/screenshots/menu-lid-policy.png" alt="MacDeskKit Lid policy submenu" width="397" /><br />
  <sub><em>The Lid submenu showing Use profile checked while the effective policy displayed in the menu is Force sleep.</em></sub>
</p>

| Option | Behavior on lid close |
| --- | --- |
| **Use profile** | Default. Uses the active profile's lid policy (`Force sleep` for `Normal`, `Work`, `Background`, `Night`; `Desktop` for `Desktop`). |
| **Force sleep** | Overrides the profile and schedules `IOPMSleepSystem` after the configured delay, even when AC power and an external display are connected. |
| **Desktop** | Overrides the lid policy to let macOS manage closed-display mode with an external monitor. Does not automatically enable Caffeine (select the **Desktop profile** if you also want Caffeine). |
| **macOS default** | Leaves lid-close sleep decisions to macOS without sending sleep requests. |
| **Unmanaged** | Leaves lid-close sleep decisions to macOS. In the current preview, behaves identically to **macOS default**. |

**How forced sleep works:**

1. MacDeskKit monitors `IOPMrootDomain` lid notifications and acts only when the `kClamshellStateBit` transitions from open to closed.
2. It releases its own Caffeine assertions (unless using the `Desktop` profile, though forced sleep still releases assertions right before calling `IOPMSleepSystem`).
3. It waits for **Lid sleep delay** (0–30 seconds, default `1 s`).
4. Before sending the request, it re-checks that the app is not paused, the effective policy is still `Force sleep`, and the lid is still closed. Reopening the lid or macOS entering normal sleep cancels the pending timer.
5. It calls `IOPMSleepSystem`. **macOS accepted the sleep request** only means the API returned success (`kIOReturnSuccess`). Always check **Reports** to verify actual sleep in the system log.

**Sleep Now** skips the delay, cancels any pending timer, releases MacDeskKit's power assertions, and calls `IOPMSleepSystem` immediately — even if the lid is open.

## Dock Lock (experimental)

On macOS with **Displays have separate Spaces** enabled and the Dock positioned at the bottom, pushing the pointer down at the bottom edge of an external monitor can pull the Dock away from the MacBook screen. MacDeskKit's experimental **Dock Lock** attempts to prevent that jump without modifying Dock preferences, restarting the Dock, or using private APIs.

### How it works

1. Checks that Dock Lock is enabled, the app is not paused, the lid is open, **Displays have separate Spaces** is enabled, the Dock orientation is `bottom`, and both the built-in display and at least one non-mirrored external display are active.
2. Verifies Accessibility permission (`AXIsProcessTrusted`).
3. Installs an active `CGEventTap` (`.cgSessionEventTap`, `.headInsertEventTap`, `.defaultTap`) listening to `mouseMoved` events (mouse drag events are not intercepted, so window dragging stays free).
4. Corrects pointer `Y` one unit inward along **exposed bottom edges** of external displays (not shared with another display below it) while preserving `X`, so horizontal motion and shared display transitions remain smooth.
5. Leaves a **2-point zone** free near each bottom corner of the external display so bottom hot corners remain reachable.
6. Re-checks display topology on screen parameter changes, wake, and lid transitions (including a 500 ms follow-up check after lid open while WindowServer finishes restoring the built-in display), and attempts one automatic recovery if macOS disables the tap.
7. Does **not** log pointer coordinates, movement, or keystrokes during normal operation (a temporary manual measurement tool is currently retained for opt-in daily-use diagnostics).

### Temporary bypass with Option

Holding the **Option** (`⌥`) key temporarily bypasses the Dock Lock filter (`maskAlternate` check on both the event and combined session flags), letting all pointer events pass through normally so you can intentionally summon the Dock on the external monitor.

### Limitations

- **Experimental (daily-use testing)**: Dock Lock (`cornerMargin = 2` pt) is undergoing daily-use testing. The temporary manual diagnostic measurement tool (`Start/Stop Dock Lock measurement`) is currently retained pending further real-world verification.
- **Built-in display only**: Currently keeps the Dock on the built-in display; arbitrary display selection is not yet implemented.
- **Bottom Dock + separate Spaces only**: Stays in `waiting for two displays` if the Dock is on the left/right, if separate Spaces are disabled, if the lid is closed, or if only one display is active.
- **Does not force-relocate the Dock**: Prevents accidental jumps, but does not run a synthetic gesture or private API to pull the Dock back if it has already moved.
- **CPU overhead during continuous movement**: In short 15-second probe runs during continuous pointer motion, the active `CGEventTap` averaged about **1.8–2.1% of one CPU core** (vs. 0.015–0.020% without a tap). See [docs/performance.md](docs/performance.md#short-comparison-during-continuous-motion).
- **Requires Accessibility permission** for the specific built `.app`.
- **Tap timeout**: If macOS disables the tap due to timeout or user input, Dock Lock attempts one recovery; if recovery fails, it suspends to `event tap unavailable` and releases the tap.

## Cursor Portal

When neighboring monitors have different widths, heights, or offsets (for example, a wider external display above a MacBook), macOS normally only allows the cursor to cross where their edges overlap and blocks it along the overhanging edges. **Cursor Portal** enables smooth proportional transitions across the entire opposing boundary (`0% → 0%`, `25% → 25%`, `50% → 50%`, `75% → 75%`, `100% → 100%`) in both directions, including across the overlapping section.

- **Automatic topology**: Works for top/bottom and left/right arrangements regardless of resolution, scaling, or orientation, and refreshes automatically when displays change. Stays inactive on a single display and falls back to native macOS behavior on ambiguous multi-display edges.
- **Natural feel**: Triggers only when moving past the boundary (not on hovering), preserves window and file dragging and hot corners (`4`-pt corner margin), and uses a shared session `CGEventTap` with a zero-suppression `CGEventSource` so transitions happen without a pause.
- **Global & independent**: Enabled by default, persisted across restarts, unaffected by profile switching, and independent of **Dock Lock** across all four on/off combinations.

## Settings reference

Open **Settings…** (`⌘,`) from the menu bar.

<p align="center">
  <img src="docs/screenshots/settings-window.png" alt="MacDeskKit Settings window" width="420" /><br />
  <sub><em>The MacDeskKit Settings window showing language, lid sleep delay, power and wake options, launch at login, Dock Lock, and reset.</em></sub>
</p>

### Language

1. **What it does**: Sets the interface and report language to `System`, `Русский`, or `English`.
2. **When it is useful**: When you want MacDeskKit to use a different language than your macOS preferred language.
3. **How to use it**: Select an option from the **Language** dropdown in Settings.
4. **Expected behavior**: `System` selects Russian if Russian is the first preferred macOS language, and English otherwise. The Settings window refreshes immediately.
5. **Limitations**: Profile names (`Normal`, `Work`, `Desktop`, `Background`, `Night`) and raw technical fields inside reports (`pmset` output, journal event keys) remain in English. A previously cached sleep status line in the menu updates on the next sleep request.

### Lid sleep delay

1. **What it does**: Sets how many seconds (0 to 30, default `1 s`) MacDeskKit waits after detecting lid close before sending `IOPMSleepSystem`.
2. **When it is useful**: To give yourself a short window to reopen the lid if you closed it accidentally, or to avoid racing with macOS transitions.
3. **How to use it**: Choose `0 s` through `30 s` from the **Lid sleep delay** dropdown.
4. **Expected behavior**: Reopening the lid before the timer expires cancels the sleep request and logs `sleep_cancelled`. Changing the effective lid policy, changing the delay, or pausing also cancels a pending timer.
5. **Limitations**: Once the delay expires and `IOPMSleepSystem` is sent, reopening cannot cancel the request already handed to macOS.

### Turn off Caffeine on battery

1. **What it does**: Automatically releases MacDeskKit's Caffeine assertions when the Mac switches to battery power and prevents starting Caffeine while on battery.
2. **When it is useful**: When you unplug your MacBook and want to avoid accidentally draining the battery with an active Caffeine session.
3. **How to use it**: Check **Turn off Caffeine on battery** in Settings. (Off by default.)
4. **Expected behavior**: On unplugging AC, any manual timer is cleared and assertions are released immediately. Reconnecting AC allows the active profile's Caffeine (unless manually suppressed) to resume.
5. **Limitations**: Does not affect third-party keep-awake apps or `caffeinate` processes running outside MacDeskKit.

### Retry after full wake with the lid closed

1. **What it does**: Schedules a deferred forced-sleep retry if macOS experiences an unwanted **full wake** while the lid remains closed, with configurable **Sleep retry interval** (`1, 2, 5, 10, 15, 30` min; recommended default `10` min) and **Max retries per session** (`0, 1, 3, 5, 10`; recommended default `5`).
2. **When it is useful**: When Bluetooth/USB peripherals or system events wake a closed MacBook in `Force sleep` mode, letting you balance fast return to sleep against avoiding rapid sleep/wake loops.
3. **How to use it**: Check **Retry after full wake with the lid closed**, choose the interval and attempt limit (setting `0` disables retries without affecting the initial sleep request on lid close), or click **Reset retry defaults** to restore `10 min` and `5`. Changes are global, persist across restarts, and apply starting from the next closed-lid session.
4. **Expected behavior**: Uses an event-driven one-shot deferred timer snapshotted per continuous closed-lid session, resetting only when the lid is opened. Before firing, it rechecks that retry is enabled, the app is not paused, the effective lid policy is `Force sleep`, the lid is still closed, and the Mac is awake. Any pending retry is cancelled on lid open, system sleep, policy change, disable, pause, or app stop. No Caffeine assertions are held while waiting. Sleep reports show the actual interval, limit, retry count, and limit-reached status for each session (and mark older sessions without recorded config as `unknown`).
5. **Limitations**: Experimental. Does not act on `DarkWake` (background wakes) or the `Desktop` profile. Too short an interval or too high a limit can cause frequent sleep/wake cycles; too long an interval leaves the Mac awake longer with the lid closed. Final sleep behavior is always controlled by macOS.

### Launch at login

1. **What it does**: Registers or unregisters `MacDeskKit.app` with macOS Login Items using `SMAppService.mainApp`.
2. **When it is useful**: For daily use so you do not have to launch MacDeskKit manually after restarting.
3. **How to use it**: Check **Launch at login** in Settings.
4. **Expected behavior**: macOS starts MacDeskKit when you sign in. If macOS requires manual approval, MacDeskKit opens System Settings → Login Items.
5. **Limitations**: Applies to the current `MacDeskKit.app` location. Moving or deleting the bundle invalidates the registration.

### Dock Lock (experimental)

1. **What it does**: Mirrors the main menu's **Dock Lock** toggle to enable or disable the experimental edge filter.
2. **When it is useful**: When working with an external monitor positioned above or beside your MacBook with separate Spaces enabled and the Dock at the bottom.
3. **How to use it**: Check **Dock Lock (experimental)** in Settings or click **Dock Lock** in the menu bar. Approve Accessibility if prompted.
4. **Expected behavior**: Saves `dockEnabled` in preferences and immediately starts or suspends the filter depending on display topology and permissions.
5. **Limitations**: See [Dock Lock limitations](#limitations).

### Reset settings…

1. **What it does**: Prompts for confirmation, then stops Caffeine, restores default preferences (`Normal`, `Use profile`, `1 s` delay, `retryOnWake = false`, `stopOnBattery = false`, `paused = false`, `language = System`, `dockEnabled = false`), and unregisters Launch at login if active.
2. **When it is useful**: When you want to return to a clean initial configuration or troubleshoot behavior.
3. **How to use it**: Click **Reset settings…** in Settings and confirm **Reset**.
4. **Expected behavior**: The Settings window refreshes with default values and all active Caffeine assertions and Dock Lock handlers are released.
5. **Limitations**: Does **not** erase the local event journal (`events.json`) or revoke macOS Accessibility permissions.

### Pause / Resume (main menu)

- **Pause** suspends automatic management: cancels any pending sleep or retry timer, clears manual Caffeine, releases power assertions, and suspends Dock Lock.
- **Resume** re-applies the active profile's Caffeine rules (if allowed) and re-evaluates Dock Lock.

## Reports and event interpretation

MacDeskKit generates plain-text diagnostic reports **on demand** in a background utility task (`Task.detached(priority: .utility)`). No log reading runs while the app is idle.

<p align="center">
  <img src="docs/screenshots/menu-reports.png" alt="MacDeskKit Reports submenu" width="412" /><br />
  <sub><em>The Reports submenu offering 10-hour and 24-hour report windows plus quick 24-hour clipboard copy.</em></sub>
</p>

Each report contains three sections:

1. **System events** — Parsed from `/usr/bin/pmset -g log` for the selected period (`10 h` or `24 h`):
   - **Sleep** (`Сон`) — Confirmed transition into system sleep, with reason, duration in seconds, and battery charge if logged by macOS.
   - **Full wake** (`Полное пробуждение`) — Full wake (display and user session powered on), e.g., lid open or HID activity.
   - **DarkWake** (`Фоновое пробуждение`) — Brief background wake (e.g., `rtc/Maintenance` or `wifibt`) without turning the screen on. macOS normally returns to sleep on its own after DarkWake.
   - **Logged charge** — First and last charge percentages seen in the period's events (marked unavailable if fewer than two readings exist).
   - Lines like `Wake Requests` and `Details` are filtered out to keep the report readable.
2. **MacDeskKit actions** — Entries from the local `events.json` journal:
   - `launch`, `quit`, `profile`, `paused`, `lid` (`open`/`closed`/`unknown`), `power_source` (`battery`/`external`), `displays_changed`
   - `caffeine_start`, `caffeine_stop` (`manual`/`timer`), `power_assertion` (`system`/`display`/`released`)
   - `sleep_pending`, `sleep_cancelled`, `sleep_request`, `sleep_request_result` (`accepted`), `full_wake_callback`, `sleep_retry_skipped` (`rate_limit`)
   - `dock_option`, `dock_state`, and current `dock_runtime` (state + `blocked_in_session` counter)
   - `error`
3. **Current power assertions** — Raw output of `/usr/bin/pmset -g assertions` captured at report time. Helps identify which apps or system daemons are currently preventing sleep.

> Always review a report before sharing it publicly or attaching it to an issue, as `pmset` output contains process names, PIDs, and system power history.

## Practical scenarios

### 1. Sleep reliably with AC power and an external monitor attached
Select **Profile → Normal** and **Lid → Use profile** (default). When you close the lid, MacDeskKit releases any own assertions, waits **Lid sleep delay** (default `1 s`), and requests `IOPMSleepSystem`. Open **Reports → 10-hour report…** afterward to verify that `Software Sleep` appears in **System events**.

### 2. Use an external monitor with the lid closed (clamshell / Desktop mode)
Select **Profile → Desktop** (with **Lid → Use profile**). Connect AC power and your supported external display, then close the lid. MacDeskKit keeps its display/system assertions active and lets macOS handle closed-display mode without requesting sleep.

### 3. Keep a long download or build running with the screen off
Select **Profile → Background** or **Caffeine → System only** with a timer (e.g., `2 h`). The Mac stays awake while the display can dim and turn off normally. Enable **Turn off Caffeine on battery** if you want the session to stop automatically when unplugged.

### 4. Prevent accidental Dock jumps on a multi-display setup
With **Displays have separate Spaces** on and the Dock at the bottom, enable **Dock Lock** and grant Accessibility permission. Confirm the menu shows **Dock Lock · on**. Hold **Option (`⌥`)** whenever you intentionally want to pull the Dock onto the external monitor.

### 5. Diagnose unwanted wakes overnight
Before sleep, leave **Profile → Normal** (or **Night**). In the morning, click **Reports → 10-hour report…** (or **Copy 24-hour report**). Check **System events** for `DarkWake` vs. `Full wake` reasons (such as `wifibt`, `rtc/Maintenance`, or `HID Activity`) and review **Current power assertions** for processes blocking idle sleep.

## Privacy and local storage

- **No network access**: MacDeskKit makes zero network requests and sends no telemetry or analytics.
- **No input logging**: Dock Lock never stores pointer coordinates, keystrokes, or window titles. It keeps only an in-memory integer count (`blocked_in_session`) of dropped repeated edge events.
- **Preferences**: Stored locally in `UserDefaults` under the key `preferences.v1`.
- **Event journal**: Stored locally at `~/Library/Application Support/MacDeskKit/events.json`.
  - Automatically pruned on read/write to **14 days** retention.
  - Capped at **5 MB** and the latest **2,048 entries** (each detail truncated to 1,024 characters).
  - Written atomically.
- **Reports**: Generated only when requested and kept local until you manually copy and share them.

## Architecture and tests

The project consists of two Swift packages with zero external dependencies:

- `Package.swift` — Main `MacDeskKit` app (`EntryPoint.swift`, `MenuApp.swift`, `Controller.swift`, `SystemPower.swift`, `DockLock.swift`, `Diagnostics.swift`, `Preferences.swift`) and `MacDeskKitTests`.
- `MacDeskKitProbe/Package.swift` — Experimental probes (`lid-probe`, `dock-probe`) plus shared libraries `PowerMessages` (C headers for IOKit power messages) and `DockFilterCore` (pure geometry logic in `EdgeFilter.swift`), with `DockProbeTests`.

Existing Swift Testing suites:

- `Tests/MacDeskKitTests/ModelTests.swift` — Profile matrix and persistence, parsing real `pmset` sleep/wake/DarkWake lines, and isolated journal read/write.
- `MacDeskKitProbe/Tests/DockProbeTests/EdgeFilterTests.swift` — Exposed bottom-edge filtering, shared borders, corner zones, and built-in display exclusion.
- Built-in `--verify` mode (`MacDeskKit --verify`) — Uses isolated temporary `UserDefaults` and journal to verify menu creation, Caffeine assertion lifecycle, release on pause, and report generation.

## Known limitations

- **Local preview status**: Not yet notarized or distributed as a DMG. Public GitHub Releases setup is deferred until after local v0.1 acceptance.
- **Extended testing pending**: Ten consecutive forced-sleep cycles, an ≥ 8-hour sleep run on the app build (Probe reached 7 h 36 min), reliable sleep retry after a single mouse action, and full battery/energy benchmarks remain open for stage 9.
- **Identical preview pairs**: `Night` currently behaves like `Normal`, and `Unmanaged` behaves like `macOS default`.
- **Dock Lock constraints**: Experimental; built-in display target and bottom Dock with separate Spaces only; no automatic Dock relocation; requires Accessibility permission; adds ~1.8–2.1% of one core CPU during continuous pointer motion in Probe measurements.
- **Language refresh edge case**: Cached `Last sleep result` text in the menu refreshes in the new language only on the next sleep request.
- **System-controlled sleep**: `IOPMSleepSystem` requests sleep, but macOS always makes the final decision (e.g., if hardware events or third-party assertions intervene).

## Technical documentation

- [Development plan](PLAN.md)
- [Progress and verification status](PROGRESS.md)
- [Requirements](REQUIREMENTS.md)
- [Engineering decisions](DECISIONS.md)
- [Agent instructions](AGENTS.md)
- [Feasibility experiments on MacBook Air M4](docs/feasibility.md)
- [Performance measurements](docs/performance.md)

## License

MacDeskKit is released under the [MIT License](LICENSE). Copyright (c) 2026 Aleksandr Pylaev.
