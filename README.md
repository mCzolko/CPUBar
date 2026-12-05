# CPUBar

A macOS menu bar app that shows CPU load and temperature on Apple Silicon.

<img src="docs/screenshot.png" alt="CPUBar panel opened from the menu bar" width="383">

- **Menu bar:** CPU load and average die temperature (or just one of them).
- **Panel:** load and temperature history for the last 3 minutes, per-core load grouped by core type (Super / Performance / Efficiency), and other temperatures: the hottest spot on the die, SSD, battery, and the `TVA0` and `TAOL` SMC sensors.
- Optional launch at login.
- English and Czech UI, following the system language.

Temperatures are read through the private `IOHIDEventSystem` API and from the SMC, without root privileges. Apple doesn't document the `TVA0` and `TAOL` sensors; `TVA0` appears to track the ambient temperature.

## Building

Requires Xcode (Swift 6) and macOS 14 or later.

```sh
./build.sh           # builds build/CPUBar.app
./build.sh install   # also installs it to ~/Applications and launches it
```
