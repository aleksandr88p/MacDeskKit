# MacDeskKit Roadmap

**English** | [Русский](ROADMAP.ru.md) · [Back to README](README.md)

This document outlines planned directions for MacDeskKit after v1.0.0. Items are **not** tied to specific future versions or release dates. Priorities and scope may change based on user feedback, technical feasibility, and macOS platform constraints.

## Planned directions

- **Automatic Bluetooth disconnect and restore research**: Investigate reliable, non-intrusive approaches within macOS constraints to prevent Bluetooth peripherals from waking a closed MacBook and restore connections cleanly on wake.
- **MacBook temperature and thermal state research**: Explore lightweight, public-API-friendly monitoring of thermal state and temperature context alongside sleep and workload diagnostics.
- **Expanded multi-monitor support**: Physical verification and refinement of **Cursor Portal** and **Dock Lock** on setups with three or more displays and complex display arrangements.
- **Dock Lock improvements**: Continue refining edge behavior, display targeting, and reliability while keeping energy overhead minimal and avoiding private APIs.
- **Custom profiles**: Let users create and edit custom profiles combining Caffeine modes, lid-close policies, and feature toggles.
- **Automatic profile switching**: Switch profiles automatically based on power source, connected displays, or time/context rules without introducing background polling.
- **Global keyboard shortcuts**: Optional user-defined hotkeys for toggling Caffeine, switching profiles, or triggering Sleep Now.
- **Apple Shortcuts integration**: Expose key MacDeskKit actions to Apple Shortcuts for automation workflows.
- **Extended sleep statistics**: Longer local history windows, clearer trend summaries, and improved wake-reason breakdowns while keeping all data local.

## Feedback

Have an idea or use case? Open a [Feature Request](https://github.com/aleksandr88p/MacDeskKit/issues/new?template=feature_request.yml) or report an issue via [Bug Report](https://github.com/aleksandr88p/MacDeskKit/issues/new?template=bug_report.yml).
