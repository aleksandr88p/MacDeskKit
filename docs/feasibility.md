# System feasibility checks on MacBook Air M4

## 0.2. Lid events

The target Mac is a MacBook Air M4, `Mac16,12`, macOS 27.2.1 (`26B131`). The standalone Swift package [MacDeskKitProbe](../MacDeskKitProbe/Package.swift) observes `IOPMrootDomain` via IOKit. System sleep notifications are acknowledged immediately, as required by IOKit. The utility does not request sleep, create power assertions, or poll the system. Lid properties are read at launch, on lid notification, on full wake, and on manual marker. [Apple documentation on sleep notifications](https://developer.apple.com/library/archive/qa/qa1340/_index.html).

### How to repeat

```sh
swift build --package-path MacDeskKitProbe --configuration release
MacDeskKitProbe/.build/release/lid-probe
```

Run in a macOS user session. At startup, the `READY` line shows the PID, lid state, power source, and number of available displays. To emit another configuration marker, send `kill -USR1 <PID>` from another terminal. Stop the utility with Ctrl+C or TERM. Redirect output to a file to save the log.

`LID_CHANGE` records the notification bits and values from the I/O Registry. `causes_sleep` describes macOS's lid policy, while actual sleep is confirmed in the system log. The `t` timestamp records callback entry time using a monotonic clock. Comparing timestamps shows delivery order and intervals between callbacks. Physical lid closure time is not measured by a separate sensor.

### Results

- The Release build passed. A smoke run confirmed IOKit registration, initial open-lid state, manual marker, and clean shutdown.
- When run outside the sandbox, AC power and two online displays (one external) were confirmed. Inside the sandbox, CoreGraphics returned an unknown screen configuration.

| Power | External monitor | Log and result |
|---|---|---|
| AC | Connected | `LID_CHANGE closed=true` and `closed=false` arrived 19.62 s apart. Bits and I/O Registry matched. `causes_sleep=false`. No sleep notifications or matching `pmset` transition were found during the interval |
| AC | Disconnected | Close arrived 13.27 ms before `WILL_SLEEP`; IOKit acknowledgement succeeded. `pmset` recorded `Clamshell Sleep` and wake from lid. Two open notifications arrived within 0.15 ms before `WILL_POWER_ON`, followed by `HAS_POWERED_ON` |
| Battery | Connected | Close arrived 1.26 ms before `WILL_SLEEP`; IOKit acknowledgement succeeded. `pmset` recorded `Clamshell Sleep` and wake from lid. Two open notifications arrived within 0.46 ms, followed by `WILL_POWER_ON` and `HAS_POWERED_ON` |
| Battery | Disconnected | Close arrived 3.92 ms before `WILL_SLEEP`; IOKit acknowledgement succeeded. `pmset` recorded `Clamshell Sleep` and wake from lid. Two open notifications arrived within 0.36 ms, followed by `WILL_POWER_ON` and `HAS_POWERED_ON` |

In all four runs, close and open notification bits matched the read lid state. In the three runs with normal sleep, the close notification arrived 1.26–13.27 ms before `WILL_SLEEP`. These are observed intervals between callbacks; they do not establish a guaranteed time budget for actions before sleep. The external monitor was connected via HDMI; when AC was unplugged, macOS confirmed `Battery Power`.

When switching to battery with the lid open, IOKit sent a notification with bits `2`. It changes the lid-close sleep policy while keeping `closed=false`. Duplicate open notifications also arrive. Actions on close must track changes in the lid state bit, not just the notification type.

[Physical test event log](lid-0.2-events.log) and [matching pmset events](lid-0.2-pmset.log).

Task 0.2 passed verification across all four configurations. The [observer idle measurement](performance.md#task-02-lid-observer-at-idle) is complete and the observer was stopped.

## 0.3. Forced sleep and Desktop

In normal mode, Probe only observes. The experimental `--force-on-close` mode uses the open-to-closed lid transition. After a one-shot delay, the utility re-checks the lid, releases only its own idle-sleep assertion, opens `IOPMFindPowerManagement`, and calls `IOPMSleepSystem`. macOS allows this call from the current console user or root. Actual sleep is confirmed separately via `pmset -g log`. [Apple reference for IOPMSleepSystem](https://developer.apple.com/documentation/iokit/1557121-iopmsleepsystem).

```sh
swift build --package-path MacDeskKitProbe --configuration release
MacDeskKitProbe/.build/release/lid-probe --force-on-close --own-idle-assertion
```

This command requests real sleep when the lid closes. By default, one request is allowed with a one-second delay. `--delay-ms` changes the delay, and `--max-requests` limits the number of requests per run. Opening the lid or macOS entering normal sleep cancels the pending request. Optional `--retry-on-wake` is enabled only for a separate test. It allows a retry after an accepted request, system power-on, confirmed closed lid, and an awake external display. Retries are limited to three per minute and the overall run limit. The display check is an additional experimental guard; proving DarkWake behavior requires the actual system log.

### Current results

- The Release build passed. Checks covered help output, rejection of invalid options, startup with lid open, and releasing the own assertion on clean exit. No sleep request was issued in this automated run.
- Five consecutive cycles ran with AC power and HDMI active. In all five, Probe released its own assertion before requesting sleep, `IOPMSleepSystem` returned `0`, and macOS recorded `Software Sleep pid=46737` followed by a full wake on lid opening. In the first cycle, the owner confirmed the HDMI display turned off.
- In cycles two through five, a separate `caffeinate -i` process held an idle-sleep assertion simultaneously. The fifth cycle included a `DarkWake` citing `wifibt` in the log. macOS returned to sleep on its own and woke fully when the lid opened. Probe's retry mode was off.
- At the owner's request, the series stopped after the fifth cycle. Probe released its assertion on exit, and `caffeinate` terminated with Probe. Afterwards, `pmset -g assertions` no longer showed either assertion.

### Extended run with AC and HDMI

December 18, 2026, local time UTC+1. Probe was configured for one sleep request. Retry and test assertions were disabled. The lid closed at 15:24:45, the request was accepted at 15:24:46, and macOS recorded `Software Sleep pid=48724` at 15:24:52. The first full wake was recorded at 23:00:56 when the lid opened.

- The interval from sleep entry to full wake was **7 h 36 min 04 s**. Of that, **7 h 20 min 42 s** was sleep and **15 min 22 s** was background wakes based on `pmset` event boundaries.
- macOS recorded 36 DarkWake events: 30 cited `rtc/Maintenance` and 6 cited `wifibt`. Each lasted 10 to 133 seconds, after which macOS returned to sleep on its own. The log showed no full wakes before lid opening.
- macOS reported AC power and 79% charge at both sleep entry and lid opening. A run on AC does not measure battery drain.
- The Probe log ends at 18:32:22. On return, the process was no longer running; the exit reason is unknown. Sleep and subsequent wakes are confirmed by the system log, which covers the entire interval.

[Probe log](sleep-0.3-extended.log) · [Extended run system events](sleep-0.3-extended-pmset.log)

### Quick lid reopening

December 19, 2026, AC and HDMI connected. In the first run, macOS delivered lid open 5.71 s after close. By then the 5 s timer had expired, `IOPMSleepSystem` returned success, and Probe received `WILL_SLEEP`. No confirmed sleep record appears in the selected system log window. Whether HDMI turned off was not observed in this run.

In a repeat with a 15 s delay, lid open arrived after 2.56 s. Probe recorded `SLEEP_CANCELLED reason=lid_opened`. Observation continued past the original timer deadline, no sleep request was sent, and the system log showed no sleep transition during the interval. Both Probe processes stopped cleanly.

[5-second delay attempt](sleep-0.3-quick-open.log) · [Confirmed cancellation with 15-second delay](sleep-0.3-quick-open-retry.log)

### Desktop with HDMI and external mouse

December 19, 2026. With AC and HDMI connected, the lid stayed closed for 25.8 s. Passive Probe recorded one online display (the external one). After opening, macOS saw two again. Probe did not request sleep, and the system log showed no sleep or wake during the interval. The owner observed that the HDMI display stayed on and the external mouse responded with the lid closed. The keyboard was not tested separately. The image appeared cooler while closed and returned to normal after opening; the cause of the tint change was not investigated.

[Desktop log](sleep-0.3-desktop.log)

### Retry request after wake from mouse

December 19, 2026, AC and HDMI connected. Probe ran with a 3 s delay, retry enabled, and a limit of two requests per run. After the lid closed, macOS accepted the first request and entered sleep. The owner confirmed the HDMI display turned off and turned back on after using the external mouse.

At 14:27:50, macOS recorded a DarkWake and Probe did not send a retry. At 14:27:57, macOS transitioned to a full wake with the lid closed. After 3 s, Probe sent a second request with return code `0`. The system log records a transition to DarkWake, then another full wake 3 s later due to `HID Activity`. No third request was sent, matching the run limit. The lid stayed closed until 14:28:13. Probe stopped cleanly.

This confirmed sending a retry after a full wake and sending no retry on the observed DarkWake. Sustained deep sleep after a retry under continued input was not confirmed by this run.

[Probe log](sleep-0.3-rewake.log) · [System events](sleep-0.3-rewake-pmset.log)

### Closed-lid Bluetooth/HID isolation (December 20, 2026)

December 20, 2026, MacBook Air M4, macOS 27.2.1 (`26B131`), AC power, external monitor via HDMI, Bluetooth LE mouse Satechi M1, MacDeskKit in Normal profile with `retryOnWake` enabled.

| Interval | Satechi M1 mouse | External monitor | Unwanted full wakes |
|---|---|---|---:|
| 07:49–08:08 | Physically off | On | 0 |
| 08:14–09:44 | Physically off | On | 0 |
| 09:45–09:58 | On | On | 4 |
| 09:59–10:30 | On | Off by button, HDMI connected | 4 |
| 10:30–10:52 | On | On | 17 |

- **Mouse physically off:** 109 minutes total, **0** unwanted full wakes (only normal `rtc/Maintenance` and `wifibt` DarkWakes returning to `Maintenance Sleep`).
- **Mouse on:** 65 minutes total, **25** unwanted full wakes (plus 14 unwanted full wakes over 10 min 25 s in an earlier run). Turning the monitor off by button did not stop the wakes.
- **Identified source:** `pmset` wake logs cited `bluetooth-pcie/HID Activity` and `UserActivity Assertion`; current assertions identified Satechi M1 as a Bluetooth LE HID device (`bluetoothd`: `Bluetooth LE HID Activity`; `WindowServer`: `AppleUserHIDEventService product:Satechi M1 Mouse`).
- **Observed `retryOnWake` limitation (deferred future task):** After hitting the 3-retries-per-minute rate limit (`sleep_retry_skipped · rate_limit`), the MacBook remained in full wake with the lid closed for 745 s (~12.4 min, 09:46:56–09:58:20) and 1,781 s (~29.7 min, 10:01:05–10:30:20) because no subsequent wake callback fired while already awake.

### Public `IOBluetooth` disconnect probe (December 20, 2026)

Added a minimal `bt-probe` executable to [MacDeskKitProbe](../MacDeskKitProbe/Package.swift) using only public `IOBluetooth` APIs (`IOBluetoothDevice.pairedDevices()`, `isConnected()`, `closeConnection()`, and event-driven connect/disconnect notifications with no polling). Built in Release and run in the user session on MacBook Air M4, macOS 27.2.1 (`26B131`).

- **Step 1 (`bt-probe list`):** `IOBluetoothHostController.default()` reported `powerState=1`. `pairedDevices()` returned 7 devices, including `Satechi M1 Mouse` (`c6-3c-34-56-1f-00`, `connected=true`, `paired=true`). Both BLE HID devices (`Satechi M1 Mouse` and `Keychron B6 Pro`) reported `cod=0x000000`, `major=0`, `minor=0`, `service=0`, so `IOBluetooth` class fields cannot automatically identify BLE HID devices.
- **Steps 2–3 (`bt-probe disconnect c6-3c-34-56-1f-00 --watch-seconds 15`):** `closeConnection()` returned `0` (`kIOReturnSuccess`) in ~1 ms, but `isConnected()` remained `true` immediately after the call, `disconnect_events=0` was recorded over 15 seconds, and `isConnected()` was still `true` at the end of the run.
- **Early stop:** Per the agreed stop condition, the closed-lid sleep and reconnect steps were skipped because public `IOBluetoothDevice.closeConnection()` did not disconnect the system-managed Bluetooth LE HID mouse. Combined with `IOBluetoothHostController.powerState` being read-only and `CoreBluetooth` `cancelPeripheralConnection(_:)` only affecting app-local references, no public non-root Apple API was found to programmatically disconnect or suppress Bluetooth LE HID wakes before sleep.

### Status and deferred checks

The owner accepted the 0.3 results as sufficient to move to 0.4. Remaining sleep checks moved to stage 9, where a working build and daily-use reports are available.

The ten consecutive cycles criterion remains open. The extended run lasted 7 h 36 min and fell short of the eight-hour target in the approved plan. Separate checks are still needed for retry after a single input action without continued input and for rate limiting across multiple full wakes. The connection type of the mouse used in this run was not recorded. Desktop is confirmed for HDMI and an external mouse. [Conditions for using an external display with the lid closed](https://support.apple.com/en-ie/guide/macbook-air/apd8cdd74f57/mac).

Series data — [Probe log](sleep-0.3-series.log), [macOS sleep records](sleep-0.3-pmset.log), [assertion check](sleep-0.3-assertions.txt).

## 0.4. Dock Lock

The owner's target scenario: while the lid is open, the Dock stays on the pinned display (the MacBook screen by default). Connecting an external monitor and moving the pointer near its edge must not pull the Dock over. When the lid closes and the built-in display turns off, the Dock may move to the external display. When the lid opens with the MacBook as the pinned display, the Dock must return to it. Separate Spaces, the primary display setting, and normal pointer movement are preserved.

### Settings and public interfaces

| Mechanism | What it provides |
|---|---|
| Desktop & Dock, Dock position | Built-in edge selector: bottom, left, or right. No display selector is provided. Side placement changes the trigger edge and may reduce accidental jumps depending on display layout. [macOS 27 guide](https://support.apple.com/en-mt/guide/mac-help/mchlp1119/27/mac/27) |
| Displays have separate Spaces | Apple documents Dock availability on all displays when enabled and only on the primary display when disabled. The project requires keeping separate Spaces on. [macOS 27 guide](https://support.apple.com/en-mt/guide/mac-help/mchlp1119/27/mac/27) |
| AppKit and Quartz | `NSScreen.screensHaveSeparateSpaces`, `CGMainDisplayID`, and `NSScreen.visibleFrame` expose display and setting state. `CGWindowListCopyWindowInfo` provides window geometry snapshots. `NSApplication.didChangeScreenParametersNotification`, `CGDisplayRegisterReconfigurationCallback`, and `NSWorkspace.activeSpaceDidChangeNotification` notify about display and Space changes. [NSScreen](https://developer.apple.com/documentation/appkit/nsscreen), [Quartz Window Services](https://developer.apple.com/documentation/coregraphics/quartz-window-services), [AppKit notification](https://developer.apple.com/documentation/appkit/nsapplication/didchangescreenparametersnotification), [Quartz callback](https://developer.apple.com/documentation/coregraphics/cgdisplayregisterreconfigurationcallback%28_%3A_%3A%29), [NSWorkspace](https://developer.apple.com/documentation/appkit/nsworkspace/activespacedidchangenotification) |
| `NSDockTile` | Configures an app or minimized-window icon. No system Dock display selector exists. [Apple documentation](https://developer.apple.com/documentation/appkit/nsdocktile) |
| Accessibility | `AXMoved` depends on element notifications. The SDK describes `AXPosition` as generally read-only. Whether Dock emits `AXMoved` or accepts position writes is unconfirmed. [AXMoved notification](https://developer.apple.com/documentation/appkit/nsaccessibility-swift.struct/notification/moved), [AXObserver](https://developer.apple.com/documentation/applicationservices/1462089-axobserveraddnotification) |
| `CGEventTap` | Passive mode observes input. Active filtering can modify or drop events. Suppressing the gesture while keeping normal input requires a separate experiment. [Apple documentation](https://developer.apple.com/documentation/coregraphics/cgeventtapoptions?changes=_5) |

In the reviewed documentation and public headers of AppKit, CoreGraphics, and Accessibility, no API was found to assign the system Dock to a display, prevent it from moving, or return it to a chosen display while separate Spaces are enabled.

### Passive two-display run

December 19, 2026, MacBook Air M4, macOS 27.2.1 (`26B131`). A one-off Swift Probe was built with optimization and run in the graphical session. The sandbox did not grant access to the display list. Lid open, Dock at bottom, separate Spaces enabled. Built-in display (ID 1) was primary; external display (ID 3) was positioned above it. The owner moved the pointer to the bottom edge of the external monitor and visually confirmed the Dock moved.

| Metric | Before gesture | After gesture |
|---|---|---|
| Primary display and separate Spaces | ID 1, enabled | ID 1, enabled |
| `NSScreen.visibleFrame` in AppKit coordinates | ID 1: `(0, 77, 1470, 846)`, ID 3: `(-524, 956, 2560, 1410)` | Same values |
| Bounds of the only visible window with Dock PID, layer 20, Quartz coordinates | `(0, 0, 1470, 956)`, MacBook screen | `(-524, -1440, 2560, 1440)`, external screen |

Probe subscribed to AppKit screen notifications, NSWorkspace active Space notifications, and CoreGraphics reconfiguration callbacks (registration returned `0`). None of those handlers fired between the initial and final snapshots. The Dock process window geometry distinguished the two states in this run. This is an indirect signal; stability with auto-hide, full screen, or other layouts was not tested. Accessibility access was not granted: `AXIsProcessTrusted` returned `false`, and reading `AXChildren` returned `-25211` (`kAXErrorAPIDisabled`). Probe stopped cleanly.

Task 0.3 already established that in Desktop with the lid closed and HDMI, only the external display is active. Dock position was not measured in that run. Open items for 0.4 include AX notifications, Dock movement on lid close, return on lid open, and the overhead of a variant able to affect the Dock. Active event filtering had not yet been tested. Sleep tests remain at stage 9.

### Comparison with DockLock Lite and DockLock yihui

**DockLock Lite.** The FAQ describes two operations with different permission requirements. According to the author, since build 616 preventing accidental moves works without extra permission, whereas automatic return after launch, wake, or display changes and manual relocation require system access. For macOS 27.0–27.2, the author lists "Device Control and Data Access", and for 27.3+ "System & App Protection Override" for those extra features. Separate System Events automation handles Dock size, orientation, and auto-hide. Relocation in Lite depends on bottom orientation, separate Spaces, and an accessible bottom edge segment. The author describes a short C++ mouse path with minimal syscalls. The specific protection mechanism without extra access, APIs used, and any background polling are not disclosed by the FAQ. The author's comparative overhead claims were not reproduced. [DockLock FAQ](https://docklockpro.com/faq/), [DockLock permissions](https://docklockpro.com/system-app-protection-override/).

**DockLock yihui.** Reviewed architecture, Xcode project, event handler, display and relocation sources, entitlements, and license file. The repository uses MIT with copyright notice and permission text retained for substantial copies. MacDeskKit uses only the conceptual description. [Architecture](https://github.com/yihui-dev/docklock-yihui/blob/main/docs/ARCHITECTURE.md), [license](https://github.com/yihui-dev/docklock-yihui/blob/main/LICENSE).

| Area | What the sources confirmed |
|---|---|
| Jump prevention | Active `CGEventTap` at the user-session level, separate thread with `CFRunLoop`, mouse move and drag mask. Coordinates are clamped inside precomputed exposed-edge segments. Shared display borders are excluded, with a modifier bypass and special hot-corner handling. On each incoming event, the handler reads monotonic time, acquires `NSLock`, and checks geometry. [PointerGuard](https://github.com/yihui-dev/docklock-yihui/blob/main/App/Sources/System/PointerGuard.swift#L41), [geometry](https://github.com/yihui-dev/docklock-yihui/blob/main/DockLockCore/Sources/DockLockCore/EdgeGuard.swift) |
| Dock detection | Primary source is private `CoreDockGetRect` loaded via `dlsym`. Fallback reads Dock element geometry via Accessibility. Other operations use private CoreDock functions for orientation and auto-hide, and a private SkyLight symbol for screen-recording detection. [DockInspector](https://github.com/yihui-dev/docklock-yihui/blob/main/App/Sources/System/DockInspector.swift#L9), [UserActivity](https://github.com/yihui-dev/docklock-yihui/blob/main/App/Sources/System/UserActivity.swift#L39) |
| Forced relocation | Waits for pointer idle, replays an edge gesture via `CGEvent.post` or `IOHIDPostEvent`, checks the result with bounded retries, and restores the pointer. `IOHIDPostEvent` is declared in the SDK, deprecated since macOS 11, and requires user permission to post events. That app loads it dynamically and constructs the HID struct manually. [DockMover](https://github.com/yihui-dev/docklock-yihui/blob/main/App/Sources/System/DockMover.swift), [UserActivity](https://github.com/yihui-dev/docklock-yihui/blob/main/App/Sources/System/UserActivity.swift#L59) |
| Background work | Besides display and wake notifications, the controller starts repeating timers for Dock checks (1 s) and access checks (1.5 s) at launch. Extra timers run during relocation and follow modes. The fast input handler is event-driven; the controller uses polling. [AppController](https://github.com/yihui-dev/docklock-yihui/blob/main/App/Sources/AppController.swift#L325) |
| Permissions | The controller checks and requests Accessibility. App Sandbox is off in that project's configuration, and Apple Events entitlement is listed for automation. These reflect its own build and feature set. [AppController](https://github.com/yihui-dev/docklock-yihui/blob/main/App/Sources/AppController.swift#L119), [entitlements](https://github.com/yihui-dev/docklock-yihui/blob/main/App/Resources/DockLock.entitlements) |

### Mouse event access check

December 19, 2026, macOS 27.2.1 (`26B131`). A standalone Swift experiment was compiled with `-O` and run as a regular user in the graphical session. `.listenOnly` and `.defaultTap` were tested sequentially at `.cgSessionEventTap` with only `.mouseMoved` in the mask. The callback only counted invocations and returned the original event. `AXIsProcessTrusted`, `CGPreflightListenEventAccess`, and `CGPreflightPostEventAccess` returned `false`. The passive tap was created but stayed disabled after enabling and received zero calls in three seconds. The active tap returned `nil`. System permissions were neither requested nor changed. The exact refusal cause was not isolated; the result applies to that process and its permissions. [Creating an event tap](https://developer.apple.com/documentation/coregraphics/cgevent/tapcreate%28tap%3Aplace%3Aoptions%3Aeventsofinterest%3Acallback%3Auserinfo%3A%29?language=objc), [CoreGraphics access checks](https://developer.apple.com/documentation/coregraphics/cgpreflightlisteneventaccess%28%29).

### Candidate for the custom Swift Probe

- Separate jump prevention from Dock return. For prevention, test a narrow active session tap using public CoreGraphics. Start with passthrough to measure subscription cost. Then test passing normal motion through and suppressing only repeated downward movement at an already-reached exposed bottom edge of the external display. Clamping coordinates like yihui changes reachability of edge pixels and needs separate checking. Restrict the mask to mouse movement. Dragging and holding Option must preserve normal behavior. Store only aggregate counters for the lab run.
- Recompute geometry outside the callback on display changes and use verified IOKit lid events and wake notifications. Operate only under matching display layouts with the lid open and the built-in display available. On lid close in Desktop, let macOS choose the external display normally. Release the tap on disable, exit, or when no protected edge exists. The callback relies solely on precomputed data—no AX calls, preference reads, or window list lookups per movement.
- Diagnostic Quartz snapshots may be taken at launch, notification, or manual marker. Such snapshots do not guarantee detecting every jump, since the observed move happened without display or Space events. Automatic return on lid open remains an open task; check native macOS behavior first, then derive decisions from observed facts. Private CoreDock and SkyLight symbols, deprecated HID injection, modifying Dock preferences, and restarting Dock are excluded from the candidate.
- An active run requires event access for the specific test build. After granting standard permission, separately confirm tap creation and actual event delivery. Test open-lid jumps, shared-edge crossings, dragging, Option, Mission Control, hot corners, full screen, and stopping the filter. External-display transition and return on lid open are checked in Desktop without restarting the sleep test series. [Measurement method](performance.md#task-04-dock-lock).

### Standalone Dock Probe build

Added `dock-probe` to the [Swift package](../MacDeskKitProbe/Package.swift) with `baseline`, `passthrough`, and `filter` modes. All modes are time-bounded. If macOS disables the tap, the experiment exits. Output includes only access checks, configuration, and final event counters. Dock position is verified visually.

`filter` targets the current bottom-Dock layout. It passes through normal motion, dragging, and Option-held motion. From the remaining events, it drops only repeated downward motion when the pointer coordinate already equals the previous one and lies at the bottommost pixel of an exposed bottom edge on an external display. A 12-point zone near each bottom corner is left to native input. Coordinates are not rewritten. Filtering is active when the lid is open, separate Spaces are on, and the built-in display is available. Geometry updates on AppKit notifications and lid state via IOKit.

The Release build and geometry unit test passed. The test covers shared and exposed edges in a vertical display layout, first arrival at an edge, sliding along the edge, upward motion, a hot corner, and the built-in display. A two-second control run of the locally signed `.app` saw two displays and separate Spaces enabled. The first `passthrough` launch before granting permission returned `tap_creation_failed`.

After granting access to the local `.app`, all three access checks returned `true` and the active session tap registered successfully. In the first 75-second window, Probe received no mouse events. In the second control window with manual input, Probe received 1,161 events and passed all of them through unchanged. The owner reproduced the Dock jump to the external monitor and moved it back to the MacBook. At that moment on the MacBook Air M4, separate Spaces were enabled, Dock was at the bottom, the lid was open, and AC was connected.

In `filter` mode, the owner repeated the gesture at the exposed bottom edge of the external monitor and confirmed the Dock stayed on the MacBook. A Quartz snapshot after the gesture showed Dock window bounds `(0, 0, 1470, 956)`, matching the built-in display. Primary display and separate Spaces remained unchanged. One successful manual run confirms the result for the tested gesture and layout.

The filter processed 4,343 events and dropped 14 over 163.96 s. In the same window, the owner successfully dragged a window between the external monitor and MacBook. The Dock stayed on the MacBook when repeating the gesture with and without Option. The run ended cleanly with no tap-disable notification.

In a separate control window without the filter, the gesture with Option held also did not move the Dock, and after releasing Option the move happened again. All 3,732 events passed through. Dock position in that comparison cannot confirm filter bypass via Option. Directly verifying bypass requires an aggregate counter of events passed at a protected edge while Option is held. Mission Control, hot corners, and full screen were not tested in these windows.

### Closing and opening the lid in Desktop

December 19, 2026, 15:16:21–15:17:31 CET. On the MacBook Air M4, AC, an external monitor, and an external mouse were connected. Dock was at the bottom. Active Dock Probe started before lid close. The owner visually checked the Dock with the lid closed and after reopening before trying the bottom-edge gesture.

| Snapshot | Lid and display state | Visible Dock window geometry |
|---|---|---|
| Start | Open, MacBook ID 1 primary, external ID 3 connected | `(0, 0, 1470, 956)`, MacBook |
| 15:17:00 | Closed per `AppleClamshellState`, external ID 3 sole and primary | `(0, 0, 2560, 1440)`, external |
| 15:17:31 | Open per `AppleClamshellState`, two displays again and MacBook ID 1 primary | `(0, 0, 1470, 956)`, MacBook |

Separate Spaces remained enabled in all three snapshots. The owner confirmed the Dock appeared on the external display on close and returned automatically to the built-in display on open. Probe generated no input or relocation commands. No Sleep, Wake, or DarkWake records appeared in the system log during the interval. Both observers stopped cleanly. The passive observer did not record a reconfiguration callback, so one-off snapshots were used for each state.

In a second cycle with the same Probe, the owner again saw native Dock return and repeated the bottom-edge gesture after opening. The Dock stayed on the MacBook, confirmed by a Quartz snapshot. Over 106.09 s, the tap received 1,873 events and dropped none. Therefore this cycle confirms Dock placement, while re-arming protection after lid open remained unverified. The next Release Probe added aggregate counters for lid and screen notifications, filter enable/disable transitions, and final state. The build, geometry test, and smoke run of the new diagnostics passed.

## 0.5. Summary for approving the first application stage

| Capability | Status | Basis and choice |
|---|---|---|
| Lid events | Verified | IOKit delivered open and close across all four power and display configurations. Use an event-driven observer without polling. [Results](#02-lid-events) |
| Forced sleep | Verified in primary scenario | `IOPMSleepSystem` confirmed sleep in the system log across five consecutive runs. Cancellation on reopening before the delay expires is confirmed. Full series moved to stage 9. [Results](#03-forced-sleep-and-desktop) |
| Sleep retry | Limited | After a full wake with the lid closed, Probe sent a retry request. Sustained sleep after a single mouse action and rate limiting across multiple wakes still need verification on the working build. [Run](#retry-request-after-wake-from-mouse) |
| Desktop | Verified for HDMI and external mouse | On AC power, macOS kept the external display active with the lid closed. Use native macOS mode in the project. [Run](#desktop-with-hdmi-and-external-mouse) |
| Native Dock lock on a chosen display | Unavailable in reviewed interfaces | No built-in lock setting for separate Spaces or public Dock display assignment API was found. [Research](#04-dock-lock) |
| Dock Lock via event filter | Limited | The experiment prevented the reproduced jump and preserved dragging. Short active-motion measurements showed 1.8–2.1% of one core. Re-arming after lid open, Option bypass, reconnection behavior, and full energy budget remain unconfirmed. [Experiment](#standalone-dock-probe-build), [measurements](performance.md#short-comparison-during-continuous-motion) |
| Dock move and return in Desktop | Verified for the tested display pair | On lid close, the Dock moved to the external display; on open, it returned natively to the MacBook. This confirms Dock placement in that scenario. Filter re-arming is tested separately. [Snapshots](#closing-and-opening-the-lid-in-desktop) |

Proposal for owner approval: conclude the current Dock investigation with the stated limitations and keep the filter in Probe pending separate acceptance. Then move to stage 1 of the plan: a local Release build of the main MacDeskKit app, an AppKit menu bar icon, a lazy menu, and baseline measurement of the minimal build. After verifying stage 1, approve moving to Caffeine. Full sleep tests remain at stage 9. [Plan](../PLAN.md).
