# MacDeskKit v0.1 development plan

The owner approved this plan on December 18, 2026. The first target is a local build for the MacBook Air M4. Stage 0 precedes application development. The owner approves stage transitions. See [REQUIREMENTS.md](REQUIREMENTS.md).

## Stage 0. System feasibility

Run technical experiments in MacDeskKit Probe. Measure each experimental handler. Record test conditions, macOS versions, results, permissions, and limitations in [feasibility.md](docs/feasibility.md). Keep measurements in [performance.md](docs/performance.md).

| Task | Work | Acceptance criteria |
| --- | --- | --- |
| 0.1. Baseline | Measure the system without MacDeskKit. Record the OS, power and display state, connected monitors, background apps, and tools. | A reproducible baseline and raw measurements are available. |
| 0.2. Lid events | Check `AppleClamshellState` and `IOPMrootDomain` notifications on close, open, and wake. Test AC and battery power with and without an external monitor. | Event order and availability before sleep are recorded in all four configurations. Event-driven operation is demonstrated or its limitation documented. |
| 0.3. Sleep and Desktop | Test `IOPMSleepSystem`. If needed, compare with `pmset sleepnow` and then Apple Events. Test own and third-party assertions, Bluetooth peripherals, rapid reopening, full wake with the lid closed, and native closed-display mode. | The system log confirms sleep with AC and HDMI and release of own assertions. Cancellation on opening and native Desktop behavior are confirmed on the target Mac. Remaining tests move to stage 9. |
| 0.4. Dock | Review built-in settings and public APIs. Check event-driven detection and whether the Dock can be moved back while preserving Spaces, the primary display, and pointer behavior. | A solution passes functional and energy checks, or the limitation and deferral decision are documented. |
| 0.5. Findings and technology choices | Summarize lid events, sleep, sleep retry, Desktop, Dock Lock, and Dock restoration. Mark each capability as verified, limited, or unavailable. | Measurements, evidence, and limitations are available. Share the technology choices with the owner before approving the next stage. |

The owner accepted task 0.3 based on the [Probe results](docs/feasibility.md). On the working build at stage 9, return to the full sleep test: ten consecutive cycles, a separate run of at least eight hours, and reliable sleep retry after one mouse action, including rate limiting. Review any daily-use reports the owner shares. These checks can take place after task 0.4 begins.

Agree on a time with the owner before tests that put the Mac to sleep. Record the lid event time, command, request result, confirmed sleep, and wake separately. Confirm actual sleep in the system log.

If built-in Dock controls are insufficient, run a separate `CGEventTap` experiment. Compare the same scenarios with and without the tap at idle, during mouse movement, and during trackpad movement. Test display transitions, dragging, Option, full screen, Mission Control, hot corners, wake, display reconnection, disabling the prototype, and exit. Inclusion in the app requires separate owner approval even after a successful experiment. Defer Dock Lock if it interferes with normal use, is unreliable, or consumes too much energy.

## Application stages

| Stage | Work | Acceptance criteria |
| --- | --- | --- |
| 1. Foundation | Local Release build, icon, and lazily built menu. | The build launches on the target Mac. Measure the cost of the minimal icon and interface. |
| 2. Caffeine | Two assertion modes, durations, and response to disconnecting power. | The display and Mac follow the selected mode. Timer expiry releases assertions. |
| 3. Sleep and lid | Lid policies, Sleep Now, delay, and bounded retry. | Stage 0 scenarios work in the app. Rapid reopening cancels pending sleep. The report distinguishes request and confirmation. |
| 4. Profiles | Five built-in profiles, saved choice, and sleep-policy precedence. | Verify every row of the requirements matrix and restore the selection after relaunch. |
| 5. Main menu | Add controls and status indicators. | Core actions are available from the menu bar. A closed menu stays idle. |
| 6. Diagnostics | 10- and 24-hour reports, text copying, action journal, and current assertions. | Reports distinguish app requests, system sleep, full wake, and DarkWake. Reasons appear when available. Verify on-demand loading, retention, and labels for missing data. |
| 7. Dock Lock, if approved | Display selection, saved arrangements, restoration, and disable. | Stage 0 Dock scenarios pass and the feature meets the overhead targets. |
| 8. Settings | Settings window, localization, appearance, launch at login, and reset. | Verify English and Russian, system appearance, launch at login, reset, pause, and quit. |
| 9. Extended testing | Daily use, deferred sleep checks from task 0.3, battery use, repeated window opening, and display reconnection. | Memory stays within bounds and battery overhead is within budget. Quitting releases resources. |
| 10. Local v0.1 | Repeat critical scenarios and prepare the local `.app`. | Required features and checks pass on M4. Document limitations. v0.1 can ship if Dock Lock is deferred. |

The owner later approved a combined local preview for daily testing, including experimental Dock Lock. That build provides test coverage for several stages. Each stage's acceptance criteria still apply. [Decision 017](DECISIONS.md).

## Resume point

- **Completed in the current iteration:**
  - Closed Bluetooth research and implemented deferred `retryOnWake` (10-minute interval, max 5 attempts per continuous lid-closed period, reset on lid open; [Decision 022](DECISIONS.md), [Decision 023](DECISIONS.md)).
  - Isolated Dock Lock corner-margin bypass and reduced `cornerMargin` from `12` to `2` pt ([Decision 024](DECISIONS.md)); Dock Lock is now in daily-use testing with the temporary manual diagnostic tool retained.
  - Simplified the menu bar to the monochrome apple-and-gear mark (keeping the current profile inside the menu), kept the color app icon, fixed Spotlight icon refresh in `Scripts/build-app.sh`, and added the color app emblem to `README.md` and `README.ru.md`.
- **Remaining agreed work order (each step pending owner approval):**
  1. Remove the temporary manual Dock Lock diagnostic tool once daily-use testing is complete.
  2. Update README screenshots after visual confirmation.
  3. Prepare a public DMG release.

## Energy measurement method

- Compare the system without the app, a minimal icon build, and a minimal build with lazy UI. After adding each background module, compare both builds and test the feature on and off. Investigate results above the requirements threshold before moving to the next background module.
- Measure a Release build outside the debugger. Stabilize for five minutes, then sample every five seconds for 15 minutes with menus and windows closed. Match power, display configuration, brightness, network, and background work.
- Use `top` for CPU and Idle Wake Ups, `footprint` for physical footprint, and Activity Monitor for Energy Impact. For cumulative wake counters, compute the change per unit time. Record mean, median, P95, and maximum CPU, memory, and wakes. Treat Energy Impact as a relative metric. Use `powermetrics`, `vmmap`, or Instruments to investigate where available.
- Check idle with features off and in Normal, indefinite and timed Caffeine, Background with the display off, use with an external monitor, open menus and diagnostic views, and behavior after 20 Settings opens, several sleep cycles, and eight hours of operation. Measure Dock Lock under active input separately.
- For idle drain, run at least three pairs of two-hour battery measurements with and without the app, alternating the order. Report percentage points per hour. If precision is too low, extend the runs and report uncertainty. Compare several nights of at least eight hours on battery using charge, Wake, and DarkWake. For Caffeine, use macOS `caffeinate` as a control with equivalent assertions and display state.

Custom profiles, automation rules, global shortcuts, one-week history, charts, and export are planned after v0.1. GitHub Releases distribution belongs to a future public release.
