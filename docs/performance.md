# MacDeskKit performance measurements

## Task 0.1. System baseline without MacDeskKit

December 18, 2026. MacBook Air M4 (`Mac16,12`), 16 GB, macOS 27.2.1 (`26B131`). On AC power, battery at 80% at the start, Low Power Mode off. Lid open. The built-in primary display (2560 × 1664) and an external display (2560 × 1440) were detected in extended mode. The built-in display system brightness before measurement was 32768 of 65536. External display brightness and backlight state throughout the window were not measured. Active network interface: `en0`.

The development session remained open. At startup, Finder, Terminal, and WindowServer were detected. Existing system idle-sleep assertions included `coreaudiod`, `powerd`, and `sharingd`. MacDeskKit, `caffeinate`, and checked third-party keep-awake utilities were not found. Background processes were not stopped, power settings were not changed, and no extra assertions were added. For comparing future builds, keep this configuration or re-capture the control under the new conditions.

### How to repeat

1. Capture power state with `pmset -g batt` and `pmset -g custom`, display state with `system_profiler SPDisplaysDataType`, and active assertions with `pmset -g assertions`. Confirm MacDeskKit is not running.
2. Wait five minutes. Start collecting overall system statistics without per-process rows:

   ```sh
   /usr/bin/top -l 181 -s 5 -n 0 -stats pid,command,cpu,mem,idlew,power
   ```

3. Use the first sample as the starting point and the remaining 180 for statistics. Compute CPU from the `user` and `sys` fields, which `top` prints as percentages of total system load. In this output, `top` drops the leading zero in hundredths of a percent; for example, `4.1%` in the raw data reads as 4.01%. Verify this interpretation by checking that `user + sys + idle` is close to 100%. Take `PhysMem used` directly from `top` with its rounding. Compute the 95th percentile using nearest rank. After the run, re-capture power and display topology.

Raw data — [configuration before and after](baseline-0.1-environment.txt), [brightness and assertion sources before the run](baseline-0.1-display.txt), [full top output](baseline-0.1-top.txt).

### Result

Window from 12:23:31 to 12:38:49 (UTC+1), 15 min 18 s. Of 181 samples, 180 were included in statistics. Intervals between timestamps ranged from 5 to 6 seconds. At the end, the Mac remained on AC power at 80% charge with the same display configuration.

| System metric | Mean | Median | P95 | Max |
|---|---:|---:|---:|---:|
| CPU, `user + sys` | 11.42% | 10.87% | 14.45% | 24.47% |
| `PhysMem used`, rounded by `top` | 15G | 15G | 15G | 15G |

This is a single run in an active working session, including the collector's own overhead. Occasional peaks and rounded system memory are for context. The MacDeskKit budget is checked using per-process metrics in future builds.

### Limits of comparison

System CPU and memory describe the entire Mac. Without a MacDeskKit process, its CPU, physical footprint, Idle Wake Ups, and Energy Impact are not applicable. Those metrics will appear in comparisons with application builds. Battery controls and overnight A/B tests are scheduled separately.

## Task 0.2. Lid observer at idle

December 18, 2026. Same Mac model and macOS, lid open, and two displays connected. Power was switched from battery to AC during the five-minute stabilization period. AC power and 80% charge were confirmed before and after the observation window. No lid or power events occurred in the observer log during the window.

`top -l 181 -s 5 -pid <PID> -stats pid,command,cpu,mem,idlew,power` recorded 181 samples of the Release process from 12:54:34 to 13:09:50 (UTC+1). The first sample was excluded from statistics.

| Process metric | Result |
|---|---|
| CPU | 0.0% in every one of the 180 samples at `top` precision |
| Memory in `top` | 3,297 KB in every sample |
| Physical footprint on exit | 3,297 KB, peak 3,329 KB |
| Idle Wake Ups | 0 in every sample |
| `POWER` in `top` | 0.0 in every sample |

`POWER` is kept as the `top` index. There was no separate Activity Monitor measurement. This run characterizes the passive observer at idle. Event handling and the future app are tested separately. After the run, `pmset -g assertions` showed no Probe assertions. The observer exited normally.

[Full top output](lid-0.2-top.txt) · [Power, footprint, and assertions](lid-0.2-idle-context.txt)

## Task 0.4. Dock Lock

The first launch of the active filter stopped due to missing access. After granting permission on the target M4, short manual runs were executed, alternating periods of motion with pauses for owner feedback. The DockLock Lite FAQ comparison with other utilities was not reproduced separately. [Permission check](feasibility.md#mouse-event-access-check), [DockLock author methodology](https://docklockpro.com/faq/).

| Experimental window | Duration | Process CPU | Share of one core over window | Events |
|---|---:|---:|---:|---:|
| Passthrough, no events | 75.00 s | 0.003 s | 0.004% | 0 |
| Passthrough, manual gesture | 100.86 s | 0.187 s | 0.185% | 1,161 |
| Filtering, manual gesture and dragging | 163.96 s | 0.626 s | 0.382% | 4,343, dropped 14 |
| Passthrough, gesture with and without Option | 120.00 s | 0.552 s | 0.460% | 3,732 |

Process CPU was computed from the `getrusage` delta at the start and end of each window. Event counts and durations varied. These values characterize mixed windows. The cost of the filter itself and the load during continuous mouse and trackpad use require comparable measurements. A short `top` sample for the filter showed a single 0.9% CPU reading with 0.0% in the other samples. These data are not an acceptance energy measurement.

After confirming that events arrive, compare three modes of the same Release Probe: no tap, active tap passing events through unchanged, and active tap with filtering. The first mode provides the control, the second shows event delivery and handling cost, and the third adds the cost of restriction itself.

- Keep the same displays, power, background tasks, and duration. In each mode, separately compare idle, continuous mouse motion, continuous trackpad motion, and repeated approaches to the exposed edge of the external display. If mouse polling rate is configurable, record it separately. Alternate mode order and repeat the same movements.
- Use `top` for Probe, WindowServer, and Dock. Compare mean, median, P95, and max CPU, Idle Wake Ups, physical footprint, and Energy Impact per the plan method. Record each tool's CPU scale and measurement duration. Capture received, modified, and dropped event counts from Probe's final counters. Do not store coordinates or keystrokes.
- Compare idle against the approved budget. For active input, record the difference per process and verify that rapid input does not trigger tap disables, noticeable lag, or dropped drags. Base the suitability decision on functional scenarios and repeatable M4 measurements. [Plan](../PLAN.md), [budget](../REQUIREMENTS.md).

### Short comparison during continuous motion

December 19, 2026, MacBook Air M4, macOS 27.2.1, AC power, two displays, lid open. The owner moved the pointer around the center of the built-in display, away from edges. Modes of the same Release Probe were run sequentially for 15 seconds each. Intensity was measured via the delta of the aggregated HID `mouseMoved` counter before and after each run. Probe CPU used the `getrusage` delta over the run-loop interval.

| Device and mode | HID movements | Probe events | Probe CPU, % of one core | WindowServer CPU, mean via `top` |
|---|---:|---:|---:|---:|
| Mouse, no tap | 1,900 | — | 0.015% | 47.58% |
| Mouse, passthrough | 1,901 | 1,900 | 1.797% | 47.03% |
| Mouse, filter | 1,831 | 1,833 | 1.761% | 47.43% |
| Trackpad, no tap | 1,850 | — | 0.020% | 49.55% |
| Trackpad, passthrough | 1,789 | 1,789 | 1.991% | 48.95% |
| Trackpad, filter, repeat | 1,889 | 1,839 | 2.090% | — |

In the mouse series, movement counts differed by less than 4%. Measured CPU of the standalone process rose to about 1.8% of one core with the active tap. In the trackpad series, the first filter window (530 HID movements, 586 tap events, 0.687% CPU) was repeated due to lower intensity. At comparable movement counts, Probe used about 2% of one core. HID events were sampled around process launch while the tap counts them inside the run-loop window, so totals may differ slightly.

Near the center of the screen, the filter did not drop events. Mean WindowServer CPU values were close across measured windows for each device. Each mode had six two-second samples, which is not enough to evaluate small differences. Mean Dock CPU in these samples ranged from 0.00% to 0.82%. System collection for the trackpad ended before the repeated filter window. Edge load, stability, full idle, and energy consumption measurements remain open.

## Local MacDeskKit build

A short check of normal startup in `Normal` on the same MacBook Air M4, lid open, Dock Lock off. Four `top` samples at 2-second intervals showed 0.0% CPU and about 25 MB in `MEM`. The Idle Wake Ups counter did not increase between samples. `pmset -g assertions` showed no MacDeskKit assertions. This sample checks startup at idle. A full comparative load and battery drain measurement is still pending.
