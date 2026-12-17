# MonitorDockBrightness — product spec

## Problem

Macs have no built-in control for an external monitor's brightness. Apps such as MonitorControl, Lunar and
BetterDisplay fill the gap by sending DDC/CI commands (the VESA standard for "set brightness", "set volume"…)
to the monitor.

Behind many USB-C docks those apps stop working. The dock contains a DisplayPort **MST hub** (often
Synaptics). On Apple Silicon, macOS drives the hub in single-stream mode and sends DDC/CI as plain
I2C-over-AUX, which these hubs drop: only the EDID read at address 0x50 gets through. The apps then fall
back to software dimming (a gamma or overlay trick), which leaves the backlight at full power and washes out
contrast. Long-standing reports: MonitorControl issue #1403, Dell TB16 forum threads, MacRumors threads.

## Insight

The same hubs still answer **MST sideband messages** (DisplayPort 1.2 §2.11) written to DPCD, even while
MST is off. One of those messages, `REMOTE_I2C_READ`/`REMOTE_I2C_WRITE`, carries an I2C transaction to a
downstream port. Tunnelling DDC/CI through it reaches the monitor. macOS exposes DPCD read/write through
private IOKit calls (`IODPDeviceReadDPCD`/`IODPDeviceWriteDPCD`). Proven by hand on an M4 Pro, a Humanscale
M/Connect dock (Synaptics branch device) and a Samsung S65VC: brightness read, set and read back.

## Users

1. Mac users whose monitor sits behind a USB-C dock or MST hub, where existing apps can't change real
   brightness. The reason this project exists.
2. Mac users with a directly connected monitor who want a small, fast, native brightness control. MonitorDockBrightness
   uses the ordinary DDC route for them, so it works for them too.

## Core journey

1. Install (`brew install --cask uzair166/tap/monitor-dock-brightness`) and open the app. An icon appears in the menu bar.
2. Click it. Each external display is listed by name with a brightness slider set to its real current value.
3. Drag the slider. The monitor's backlight follows within a frame or two, with no stutter or lag behind
   the pointer.
4. Press the keyboard brightness keys with the pointer on the external display. Its brightness changes in
   steps and a HUD shows the level. (Requires one Accessibility permission, asked for only when the user
   turns keys on.)
5. Quit and relaunch, or sleep and wake: nothing to set up again.

## Features considered

| Feature | Decision | Why |
|---|---|---|
| Brightness slider per display | **In** | The whole point |
| Works behind MST docks (sideband tunnel) | **In** | The differentiator |
| Direct DDC for directly connected monitors | **In** | Same code path, free coverage |
| Brightness keys + HUD | **In** | How people actually change brightness |
| Contrast and volume | **In, secondary** | Same mechanism, cheap; shown only if the monitor reports them |
| Launch at login | **In** | Expected of a menu bar utility |
| Built-in display in the list | **In, read-only link** | One place for all screens; uses the system's own control |
| CLI (`monitor-dock-brightness get/set/chg/list/doctor`) | **In** | Scripting, Shortcuts, and bug reports |
| Volume keys → monitor speakers | **In** | macOS greys out volume for DisplayPort audio; same DDC channel (VCP 0x62), small |
| Fine steps (⌥⇧ + key, quarter step) | **In** | Apple's own convention; one line of policy |
| Adjust all external displays together (⌃ + key; ⌥ alone is macOS's "open Displays settings") | **In** | Common multi-monitor wish; pure policy over existing channels |
| Software dimming fallback | **Later** | Only for monitors with no DDC at all; adds overlay complexity |
| Match the Mac's brightness (checkbox) | **In** (owner request) | External monitors follow the built-in display, incl. auto-brightness; push-based (D13) |
| Input switching, power, presets, schedules | **Out (v1)** | Feature creep; the CLI covers power users (any VCP code) |
| Restore brightness after wake | **Out** | Monitors keep their own value; nothing to restore |
| Resolution/HiDPI management | **Out** | Different product |

## Non-goals

- Changing dock or monitor firmware.
- Enabling MST mode on the hub (it would drop the display; we only send sideband messages).
- Supporting Intel Macs in v1 (different private API; existing tools already work there).

## Quality bar

- **Responsive:** a slider drag never queues stale writes; only the latest value is sent. Keys feel instant.
- **Idle cost zero:** no polling. Hardware is read when the popover opens or a display changes.
- **Truthful:** a slider shows the monitor's real value, or says it can't be read, and why, with what to do.
- **Safe:** we only read DPCD and write the sideband request buffer and its interrupt-acknowledge bit. No
  other DPCD writes. If private calls are missing (future macOS), the app says so and does nothing.

## Acceptance criteria (each is a test)

- `ddc_get_vcp_round_trip` / `ddc_rejects_bad_checksum` / `ddc_set_vcp_encodes_value_big_endian`
- `sideband_header_crc_matches_spec_vectors` / `sideband_body_crc_matches_spec_vectors`
- `sideband_reassembles_multi_chunk_reply` / `sideband_rejects_nak`
- `link_address_finds_sst_sink_port`
- `tunnel_reads_brightness_through_simulated_hub` / `tunnel_writes_then_reads_back`
- `router_prefers_direct_ddc_then_tunnel`
- `queue_coalesces_to_latest_value`
- `cli_get_set_chg_over_doubles`

## Name

**Monitor Dock Brightness**: names the problem in full: a monitor's brightness, through a dock. Chosen by the
owner from: Monitor Brightness for USB-C Hubs, Hub Monitor Brightness, Dock & Hub Monitor Control, USB-C
Monitor Brightness. Earlier candidates (Sidelit, Dockbright, HubBrightness) were rejected as unclear.
Free on Homebrew, npm and GitHub when chosen. Internal module names (`BrightnessCore`, `BrightnessKit`) are
product-neutral so a future rename touches only the app, CLI and docs.
