# CPUBar

A macOS menu bar app that shows CPU load and temperature on Apple Silicon.

<img src="docs/screenshot.png" alt="CPUBar panel opened from the menu bar" width="383"> <img src="docs/widget.png" alt="Large CPUBar widget on the desktop" width="304">

- **Menu bar:** CPU load and average die temperature (or just one of them).
- **Panel:** load and temperature history for the last 3 minutes, per-core load grouped by core type (Super / Performance / Efficiency), and other temperatures: the hottest spot on the die, SSD, battery, and the `TVA0` and `TAOL` SMC sensors.
- **Desktop widget** in three sizes: load and temperature with their history, fed by the running app every 2 seconds. Add it via right-click on the desktop → Edit Widgets.
- Optional launch at login.
- English and Czech UI, following the system language.

Temperatures are read through the private `IOHIDEventSystem` API and from the SMC, without root privileges. Apple doesn't document the `TVA0` and `TAOL` sensors; `TVA0` appears to track the ambient temperature.

## Install

Download the latest `CPUBar-<version>.dmg` from [Releases](https://github.com/mCzolko/CPUBar/releases/latest), open it and drag CPUBar to Applications. The app is signed and notarized by Apple. It needs a Mac with Apple Silicon and macOS 14 or later.

Or with [Homebrew](https://github.com/mCzolko/homebrew-tap):

```sh
brew tap mczolko/tap
brew trust mczolko/tap
brew install --cask cpubar
```

## Building

Requires Xcode (Swift 6) and macOS 14 or later.

```sh
./build.sh           # builds build/CPUBar.app, including the widget extension
./build.sh install   # also installs it to ~/Applications and launches it
```

## Releasing

Push a tag like `v1.2.0`. The [Release workflow](.github/workflows/release.yml) builds the app, signs it with Developer ID, notarizes it and attaches the DMG to a new GitHub release. Locally, `scripts/release.sh` builds the same DMG given the environment variables listed at its top.

When GitHub has no macOS runner free, cancel the workflow run and publish the pushed tag from a Mac with the signing files instead: `scripts/publish.sh 1.2.0`.
