# CPUBar

A macOS menu bar app that shows CPU load and temperature on Apple Silicon.

<img src="docs/screenshot.png" alt="CPUBar panel opened from the menu bar" width="383"> <img src="docs/widget.png" alt="Large CPUBar widget on the desktop" width="304">

- **Menu bar:** CPU load and average die temperature (or just one of them).
- **Panel:** load and temperature history for the last 3 minutes, per-core load grouped by core type (Super / Performance / Efficiency), and other temperatures: the hottest spot on the die, SSD, battery, and the `TVA0` and `TAOL` SMC sensors.
- **Desktop widget** in three sizes: load and temperature with their history, fed by the running app every 2 seconds. Add it via right-click on the desktop → Edit Widgets.
- **[Other Macs](#other-macs):** see the load and temperature of your other Macs on the same network, too.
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

## Other Macs

<img src="docs/nearby.png" alt="CPUBar panel listing two Macs and showing the load and temperature of the other one" width="384">

The panel can also show your other Macs on the same local network. Each needs CPUBar 1.2.0 or later:

1. On one Mac, open the panel and click **Create Key** next to *Other Macs*. The key is copied to the clipboard.
2. On the other Mac, copy that key to its clipboard (with the same Apple account, Universal Clipboard does it for you) and click **Paste**.
3. If macOS asks whether CPUBar may find devices on your local network, allow it.

The Macs then appear at the top of the panel; click one to see its details. To add another Mac, click **Copy Key** and paste the key there.

The Macs talk to each other directly, without any server, and the connection is encrypted with the key. Anyone on your network who has the key can see the readings, so treat it like a password. Readings are sent only while a panel is open, and without a key CPUBar doesn't use the network at all. **Turn Off** removes the key from that Mac.

If the Macs don't find each other, check that they are on the same network and that it lets devices see each other; guest and office Wi-Fi often doesn't.

## Building

Requires Xcode (Swift 6) and macOS 14 or later.

```sh
./build.sh           # builds build/CPUBar.app, including the widget extension
./build.sh install   # also installs it to ~/Applications and launches it
```

## Releasing

Push a tag like `v1.2.0`. The [Release workflow](.github/workflows/release.yml) builds the app, signs it with Developer ID, notarizes it and attaches the DMG to a new GitHub release. Locally, `scripts/release.sh` builds the same DMG given the environment variables listed at its top.

When GitHub has no macOS runner free, cancel the workflow run and publish the pushed tag from a Mac with the signing files instead: `scripts/publish.sh 1.2.0`.
