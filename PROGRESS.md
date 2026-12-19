# Development status

Updated December 19, 2026. A local MacDeskKit.app preview is available with a menu, profiles, Caffeine, lid policy, reports, and experimental Dock Lock. The owner approved daily use and manual report sharing. Long sleep tests remain in stage 9.

## Completed and verified

| Work | Result |
| --- | --- |
| Repository check | Before the initial documentation work, the working tree was empty and `main` had no commits. |
| Tools | The environment had macOS 27.2.1, arm64, Swift 6.2.3, and Command Line Tools. `xcrun` could not find `xctrace`. |
| Initial lid check | `ioreg` could read `AppleClamshellState`. The SDK includes the lid event and sleep-request APIs. |
| Initial log check | `pmset -g log` returned Sleep and Wake records. History completeness, DarkWake reasons, and battery measurements were still open after the initial check. |
| Initial metrics check | One `top` run showed CPU, MEM, IDLEW, and POWER. Reviewed `powermetrics` help before taking a baseline. |
| Initial documentation | Created the seven requested files and checked Markdown links, agent instructions, and the main `.gitignore` patterns. |
| 0.1. Baseline without MacDeskKit | Five minutes of stabilization and 15 min 18 s of capture on M4. Verified 180 samples and the configurations before and after the run. Mean system CPU was 11.42%. [Conditions and raw data](docs/performance.md) |
| 0.2. Lid observer | The separate Swift package built in Release. Verified IOKit registration, initial state, configuration markers, and shutdown. Opening and closing events arrived in all four configurations. `pmset` confirmed three sleeps. At idle, all 180 samples showed 0.0% CPU and 0 Idle Wake Ups, with a 3,297 KB footprint. The observer was stopped. [Feasibility](docs/feasibility.md) · [Measurements](docs/performance.md) |
| 0.3. Sleep and Desktop | Verified Probe's Release build, arguments, and assertion cleanup on exit. The system log confirmed five consecutive sleeps, four with a separate idle-sleep assertion active. A longer run recorded 7 h 36 min before lid opening, 36 DarkWakes, and no full wake before opening. Reopening with a 15 s delay cancelled the request. HDMI and an external mouse worked in Desktop with the lid closed. A second request after full wake with the lid closed was confirmed, followed by another full wake attributed to HID activity. All test processes were stopped. [Results](docs/feasibility.md) |
| 0.4. Dock Lock | The owner reproduced a Dock jump to the external monitor with the lid open. Passive Probe saw the Dock process's window geometry change while separate Spaces and the primary display stayed the same. The display and active-Space subscriptions recorded no event for the jump. No built-in selector or public Dock display API was found in the review. [Results](docs/feasibility.md#04-dock-lock) |
| 0.4. Comparable apps and input access | Reviewed the Lite FAQ and the yihui source and MIT license. Verified its event filter, timers, and private calls. With the initial M4 permissions, a passive tap stayed disabled and an active tap could not be created. Prepared an active-input measurement method. [Comparison](docs/feasibility.md#comparison-with-docklock-lite-and-docklock-yihui) · [Method](docs/performance.md#task-04-dock-lock) |
| 0.4. Dock Probe build | Built a separate Swift Probe with baseline, passthrough, and external-edge downward motion filtering. The Release build, geometry test, and two-display baseline run passed. [Build and checks](docs/feasibility.md#standalone-dock-probe-build) |
| 0.4. Active tap with permission | After granting access, Probe received and passed through 1,161 events in the control run and the owner reproduced the jump. With the filter on, the Dock stayed on the MacBook and window dragging between displays worked. Probe handled 4,343 events and dropped 14. [Build and checks](docs/feasibility.md#standalone-dock-probe-build) |
| 0.4. Active-input overhead | In 15-second windows, Probe CPU averaged about 1.8% of one core with the mouse and 2.0–2.1% with the trackpad. The no-tap control was 0.015–0.020%. Away from screen edges, the filter ran at roughly the same cost as passthrough in these runs. [Measurements](docs/performance.md#short-comparison-during-continuous-motion) |
| 0.4. Lid in Desktop | Closing the lid moved the Dock to the only external display. Opening returned it to the MacBook. The owner and Quartz snapshots confirmed both positions. Separate Spaces stayed enabled and the log showed no sleep. In a second cycle the Dock stayed on the MacBook after the gesture, with no dropped events recorded. Added diagnostics to verify that the filter rearms. [Snapshots](docs/feasibility.md#closing-and-opening-the-lid-in-desktop) |
| Local preview | Built and verified the ad-hoc-signed app. The graphical session launched with the menu icon and Normal profile. Verification checked menu creation, two assertions in Work, one in Background, release on pause, and reading the system log. Three app tests and the Probe geometry test passed. After permission was granted, the app journal recorded Dock Lock as `active`. |
| First local preview sleep cycle | On December 19, the owner closed the lid at 16:06:32. In Normal, MacDeskKit (PID 58542) requested sleep at 16:06:33. macOS recorded `Software Sleep pid=58542` at 16:06:38 and wake on lid opening at 16:06:46, for 8 seconds of sleep. When both displays returned, the app recorded Dock Lock as `active` at 16:06:47. |
| English documentation and bilingual guide | Added English and Russian README guides with language links, quick-start steps, a profile matrix, a menu and settings reference, and instructions for copying reports. Translated the project Markdown documents and checked relative links and section anchors. |

## Open questions

- How much lead time does the lid handler get in other conditions? In three runs, the event preceded `WILL_SLEEP` by 1.26–13.27 ms.
- How consistently does sleep work with an external monitor and AC? How do repeated wakes and Desktop behave in daily use?
- How reliably does the active `CGEventTap` prevent Dock moves across input scenarios and display arrangements? The energy budget and reconnection behavior still need testing.
- What are the actual CPU, memory, Energy Impact, Idle Wake Ups, and battery costs on MacBook Air M4? Is the battery measurement precise enough to resolve the app's overhead?
- How complete is sleep history reconstructed from the system log without elevated privileges?

## Current work

**Daily testing of the local build.** The owner's report confirmed one short Normal sleep cycle. Check extended sleep, Desktop, and Dock-jump prevention after opening the lid. Dock acceptance also needs Option testing, idle and edge overhead measurements, reconnection, and display-mode transitions. [Probe findings and limitations](docs/feasibility.md#05-summary-for-approving-the-first-application-stage)

Sleep testing continues at stage 9 with the working build and local reports. The completed tests include five consecutive Probe cycles and a separate 7 h 36 min run. Ten cycles, a run of at least eight hours, and reliable sleep retry after one input action are still pending.
