# MacDeskKit v0.1 requirements

## Functional requirements

### Profiles

Normal is the initial profile. The app remembers the last selected profile across launches.

| Policy | Normal | Work | Desktop | Background | Night |
| --- | --- | --- | --- | --- | --- |
| Keep the display on | — | Yes | Yes | — | — |
| Prevent idle system sleep | — | Yes | Yes | Yes | — |
| Request sleep when the lid closes | Yes | Yes | — | Yes | Yes |
| Turn off Caffeine when the lid closes | Yes | Yes | — | Yes | Yes |
| Dock Lock, subject to acceptance | Yes | Yes | Yes | Yes | Optional |

Night is intended to address unwanted wakes. Desktop uses macOS closed-display mode with an external monitor under supported conditions. Background allows the screen to go dark during a long-running task.

### Caffeine and lid

- The menu turns Caffeine on and off. **System only** and **Display and system** control idle system sleep and display sleep. Durations are 15 and 30 minutes, 1, 2, and 4 hours, a custom duration, or indefinite. The open menu shows the remaining time.
- Support stopping Caffeine on battery and applying profile rules when the lid closes. Turning off Caffeine or quitting releases the app's assertions. Handle timers that expire during sleep on wake.
- Lid policies include force sleep, Desktop, macOS default, and unmanaged. Provide **Sleep Now**, an adjustable delay, and error reporting.
- Before requesting forced sleep, release the app's own assertions. Opening the lid cancels a pending request. Present the request result and confirmed system sleep separately.
- If sleep retry is enabled, respond to a full wake with the lid closed. Defer retries by 10 minutes, up to 5 attempts per continuous lid-closed period, resetting on lid open. Include DarkWake in diagnostics. macOS controls the final transition to sleep.

### Displays and Dock

- If the implementation passes acceptance, list displays, let the user choose the built-in display or a specific external display, remember choices for display combinations, restore after sleep or reconnection, and restore normal macOS behavior on disable.
- Preserve separate Spaces, the primary display, and normal pointer motion. Prefer built-in settings and public APIs. Keep the display layout, Dock process, Mission Control settings, and macOS protections intact.
- A separate experiment may use `CGEventTap` and restrict pointer behavior. Inclusion in the app requires measured overhead and separate approval from the owner. The feature must provide an Option bypass, preserve display transitions, normal input, and dragging, and release handlers on disable or quit. Keep mouse movement and keystrokes out of the logs.
- Ship v0.1 with the Dock Lock controls omitted if no suitable implementation passes acceptance.

### Diagnostics and interface

- Local 10- and 24-hour history shows sleep, full wakes, DarkWake events, sleep duration, available reasons, battery change when known, current assertions, and app actions. Mark unavailable values explicitly. Collect current assertions on demand.
- Users can copy the sleep report for the selected period as plain text and share it manually. Distinguish sleep requests, confirmed sleep, full wakes, and DarkWake. Show reasons when available from macOS. Reports stay local until the user shares them.
- Use a custom monochrome menu bar icon, showing the active profile inside the menu. The compact menu provides access to profiles, Caffeine, lid policy, Sleep Now, diagnostics, and settings. Provide pause and quit. Use the menu bar as the app's entry point.
- Provide a separate settings window, Russian and English interfaces, system light and dark appearance, launch at login, and a settings reset.

## Non-functional requirements

| Metric | Target for the background Release build | Investigation threshold |
| --- | --- | --- |
| Mean CPU at idle and with Caffeine active, menu closed | ≤ 0.1% | > 0.3% |
| Physical footprint at idle | ≤ 50 MB | > 75 MB |
| Idle Wake Ups | ≤ 1/s | > 2/s |
| Energy Impact | Usually 0.0 | Sustained > 1.0 |
| Additional idle battery drain | ≤ 0.2 percentage points per hour | Reproducible exceedance |
| App journal size and age | Up to 5 MB and 14 days | Either limit exceeded |

- CPU, memory, and energy targets are provisional until measured on the target M4. [PLAN.md](PLAN.md) defines comparisons and checks after adding each background module.
- Use event-driven processing. Keep periodic polling, periodic system commands, and background updates to hidden windows out of the app. Use a one-shot expiry timer for Caffeine. Show the countdown while the menu is open. Load interface content and diagnostics on demand. Prune the journal on use and free resources when a feature is turned off.
- Target zero scheduled Mac wakes, extra persistent processes, and app network requests. Store data locally. On quit, release assertions and handlers. Keep the other features available when a module fails or a permission is denied.
- The first delivery is a local build for the MacBook Air M4. The eventual goal is a free open-source project on public GitHub with a DMG on GitHub Releases. Choose the distribution signature, notarization, and license before public release. The Mac App Store is optional.
