<p align="center">
  <img src="docs/images/icon.png" width="128" alt="Monitor Dock Brightness icon">
</p>

<h1 align="center">Monitor Dock Brightness</h1>

<p align="center">
  Control your external monitor's real brightness from your Mac, even when it's plugged in through a USB-C dock or hub.
</p>

---

## The problem

Macs can't change an external monitor's brightness, so apps like MonitorControl, Lunar and BetterDisplay
send it the standard DDC/CI commands instead. **Plug the monitor in through a USB-C dock and those apps
stop working.** Many docks contain a DisplayPort MST hub (often made by Synaptics) that drops the commands.
The apps fall back to dimming the picture in software, which leaves the backlight at full power and washes
out contrast.

If you've seen "DDC not supported", "DDC communication failure" or brightness that only works when you plug
the monitor straight into the Mac, this is for you.

## How it works

Those hubs still answer the DisplayPort **sideband** messages they use to manage multiple screens, even
while that mode is off. One of those messages carries an I2C transfer to a downstream port. Monitor Dock
Brightness tunnels the monitor's DDC/CI commands through it, so the commands reach the monitor and its
**real backlight** changes.

Directly connected monitors use the ordinary DDC route, so the app works for them too.

## Features

- A menu bar slider for each external display, showing the monitor's real value
- Contrast and volume, when the monitor supports them
- Keyboard brightness keys for the display under the pointer, with an on-screen level
  (⌥⇧ for quarter steps, ⌃ for every external display)
- Volume and mute keys drive the monitor's speakers when sound plays through it
- **Match the Mac's brightness**: turn it on and your monitors follow the built-in display, including
  Control Center and auto-brightness
- **Dim below 0 %** for night use: past the backlight's minimum, the slider and keys keep darkening the
  picture, down to pure black (undone the moment you raise it or quit)
- A command-line tool for scripts and Shortcuts
- No polling: the app does nothing while you're not using it (0 % CPU at idle)

## Install

```sh
brew install --cask uzair166/tap/monitor-dock-brightness
```

Then open **Monitor Dock Brightness**; it lives in the menu bar. To use the brightness keys, turn them on in
Settings and allow the app under **System Settings › Privacy & Security › Accessibility**.

Requires macOS 14 or later on Apple silicon.

## Command line

The CLI ships inside the app (`Monitor Dock Brightness.app/Contents/MacOS/monitor-dock-brightness`); the
Homebrew cask links it onto your `PATH`.

```sh
monitor-dock-brightness list                 # displays, how they're reached, brightness
monitor-dock-brightness set brightness 40    # percent
monitor-dock-brightness set brightness +10   # relative
monitor-dock-brightness get contrast
monitor-dock-brightness set volume 30 --display 2
monitor-dock-brightness doctor               # report for bug reports
```

## Compatibility

| | |
|---|---|
| Tested | M4 Pro MacBook Pro · Humanscale M/Connect dock (Synaptics hub) · Samsung ViewFinity S65VC |
| Should work | Apple silicon Macs with docks or hubs that contain a DisplayPort MST hub; directly connected monitors with DDC/CI |
| Won't work | DisplayLink docks, AirPlay, Sidecar (macOS gives no control channel); monitors with DDC/CI switched off |

**Did it work with your dock and monitor, or not?** Please open an issue with the output of
`monitor-dock-brightness doctor` (or Settings › Copy Diagnostics). It contains no serial numbers.

## Safety

The app only ever writes to the hub's sideband message buffer and acknowledges its replies. It never changes
the hub's configuration, never switches MST mode on, and never touches firmware. It leaves at least 100 ms
between commands to a monitor, because monitors drop commands that arrive faster than that.

## Building

```sh
scripts/check.sh            # build + all deterministic tests
scripts/build.sh release    # build/Monitor Dock Brightness.app
MDB_HARDWARE=1 xcrun swift test --filter Hardware   # contract tests against a real dock (briefly changes brightness)
```

Read `docs/SPEC.md`, `docs/ARCHITECTURE.md` (decisions D1–D12, with measurements) and `AGENTS.md`
(engineering rules) before contributing.

## License

MIT. Use it for anything.
