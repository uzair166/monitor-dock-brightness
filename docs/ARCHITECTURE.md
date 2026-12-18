# Architecture

Functional core, imperative shell. Every protocol decision is a pure function over bytes; hardware access sits
behind two small ports, each with a real adapter, an in-memory double and one contract suite run against both.

```
 MonitorDockBrightness app (SwiftUI + AppKit)      monitor-dock-brightness CLI
        │                               │
        └──────────── BrightnessKit ───────┘     displays, routes, per-display command queue (shell)
                          │
          ┌───────────────┼────────────────┐
   DPCDBus port      I2CBus port      DisplayCatalog port      (hardware boundary)
   (MST sideband)    (direct DDC)     (screens ↔ services)
          │               │                │
   IODPDevice*       IOAVService*      CoreGraphics + IORegistry   (private IOKit, resolved with dlsym)
                          │
                    BrightnessCore  — pure: DDC/CI packets, sideband framing + CRCs, LINK_ADDRESS parsing,
                                   route choice, coalescing policy, value mapping
```

## Decisions

### D1. Native Swift, not a web shell
Options: Swift + SwiftUI/AppKit; Tauri; Electron. A menu bar utility must start instantly and idle at ~0% CPU
and a few MB. Only native meets that, and the hardware calls are C APIs anyway. **Swift 6, strict concurrency,
SwiftPM** (no Xcode project: reproducible command-line builds, same as Limitwen).

### D2. Reaching the monitor: three routes, tried in order
1. **Direct DDC** — `IOAVServiceWriteI2C/ReadI2C` at 0x37. What MonitorControl/m1ddc do; works when the monitor
   is connected without an MST hub.
2. **Sideband tunnel** — DPCD writes of `REMOTE_I2C_WRITE/READ` to the hub's downstream port. Works behind
   Synaptics-style MST hubs that drop plain DDC.
3. **Unsupported** — shown truthfully with a reason; no silent software dimming in v1.

Alternatives considered: only the tunnel (loses direct-connected users); enabling MST mode on the hub (drops
the video link — rejected as unsafe); dock firmware changes (out of scope, risky).
The route is chosen once per display by a probe (a VCP 0x10 read) and cached until the display set changes.

### D3. Private APIs are resolved at runtime
`IOAVService*` and `IODPDevice*` are unexported in SDK headers. We resolve them with `dlsym` at startup into a
`PrivateIOKit` value that is either complete or absent. If absent (a future macOS removes them), the app shows
"This version of macOS isn't supported yet" and never crashes. No other code knows these symbols exist.

### D4. Safety envelope for DPCD
Writes are restricted by type: the DPCD adapter accepts only `DOWN_REQ` (0x1000…) and the `DOWN_REP_MSG_RDY`
acknowledge bit in 0x2003. Any other address is unrepresentable in the port's API, so the app cannot
accidentally reconfigure the hub.

### D5. Matching screens to hardware services
Options: (a) IORegistry parent paths; (b) EDID identity (vendor, product, serial) from the service vs.
`CGDisplayVendorNumber/ModelNumber/SerialNumber`; (c) order of enumeration. (c) is wrong with two monitors.
(a) is undocumented and changes between macOS releases. **(b)**, with the IORegistry location
(`dispext0`, `dispext1`…) as a tiebreak for identical twin monitors.

### D6. Concurrency: one serial queue per display, latest value wins
DDC transactions take ~40–60 ms; a slider emits 60+ values a second. Options: send every value (lags seconds
behind); debounce (feels late); **coalesce** — while a write is in flight keep only the newest pending value,
send it as soon as the bus is free. Implemented as an `actor DisplayChannel` per display; the coalescing rule
itself is a pure function in the core with its own tests.

### D7. Brightness keys
Options: `CGEventTap` on `NX_SYSDEFINED` aux-control events (needs Accessibility; proven by MonitorControl);
global hotkeys via Carbon (can't see media keys); IOHID seizing (needs Input Monitoring, more invasive).
**CGEventTap**, enabled only when the user turns keys on, so a fresh install asks for no permissions. The key
acts on the display under the pointer; the built-in display is passed through untouched.

### D8. HUD
Options: Apple's private OSD framework (fragile, changes across releases); **a custom non-activating
`NSPanel`** styled with system materials. Chosen: custom panel — stable, accessible, ours to test.

### D9. State and persistence
`UserDefaults` for preferences only (keys on/off, step size, launch at login via `SMAppService`). Monitor values
are never cached as truth: they are read from hardware when shown.

## Testing strategy
- Core: Swift Testing, table-driven and property tests (CRC vectors, packet round-trips, chunking).
- Ports: a **simulated MST hub** (`SimulatedHub`) that parses real sideband frames and forwards DDC/CI to a
  `SimulatedMonitor`; a `SimulatedI2C` for direct DDC. One contract suite per port runs against the double,
  and against real hardware when `MDB_HARDWARE=1`.
- Shell: acceptance tests drive `BrightnessKit` and the CLI over the doubles.
- UI: built app is walked by hand on real hardware for each UI task (documented in the PR/commit).

### D10. Detecting sideband replies (found on real hardware)
The first hardware run of the contract failed, and the prototype tool had failed at random. Measured causes:
1. The DOWN_REP window keeps its last contents after acknowledgement, so the window alone can't say "new".
2. The reply-ready flag (DPCD 0x2003 bit 4) is sometimes already cleared when we look: macOS's display
   coprocessor services the same interrupt. A reply was seen in the window with the flag down.
3. Frames with a bad checksum are answered with NAK / CRC_FAILURE, not ignored.

Options: trust the flag (loses replies); trust window changes (stale and late chunks look new); **accept a
chunk only when it is new by either signal AND decodes with valid CRCs, carries our sequence bit and answers
this request type**, alternating sequence bits per request and retrying with the other bit on timeout.
Implemented as the pure `SidebandExchange` state machine; the simulated hub reproduces all three behaviours
(`loseReadyFlags()`), and the same contract passes on the simulator and on the real dock (5/5 runs).

### D11. AppKit status item + popover, SwiftUI content
Options: SwiftUI `MenuBarExtra` (window style); **`NSStatusItem` + `NSPopover` hosting SwiftUI**. The first
build used `MenuBarExtra`, and it could not be opened programmatically (for verification, or from "reopen
app"), gives no anchor to position the HUD, and no focus control. AppKit owns the item and popover; every
view inside is SwiftUI. UI checks click the real icon with posted CoreGraphics events (`scripts/ui/`), the same
input a person gives, and capture the popover window by number.

### D12. One sideband mailbox lock per process
"Copy Diagnostics" builds its own tunnel while the app's monitor queue may use another, and a hub has one
mailbox. Measured with a simulated hub that takes several polls to answer: two tunnels reading brightness and
contrast concurrently never returned a wrong value (D10's sequence/reply-type checks and the DDC reply's VCP
code catch crossed replies), and a process-wide lock made no measurable time difference (1.02 s per 200
reads either way). Kept the process-wide lock: it removes interleaving inside the app by construction at no
cost. Separate processes (app + CLI) can't share it and rely on D10 plus retries.
Follow-up: the SwiftUI `App` lifecycle was dropped too. Its `Settings` scene opened the Settings window at
every launch of this menu-bar-only app. `main.swift` runs an AppKit delegate and a small controller owns the
Settings window, so launch shows nothing (first launch and "open again" show the popover).

## Measured performance (M4 Pro, Samsung S65VC behind a Humanscale M/Connect dock)
| What | Result |
|---|---|
| Route probe (direct attempt fails, tunnel answers) | ~90 ms (was 251 ms before tuning) |
| `monitor-dock-brightness get brightness` end to end | ~185 ms |
| 60 Hz slider drag, 31 values | 7–8 writes, ends on the last value 100–200 ms after release, 5/5 runs |
| Idle | 0.0 % CPU over 30 s; 0.13 s CPU since launch; ~57 MB RSS |
| Menu bar icon after launch | ~220 ms |

### D13. Matching the Mac's brightness (owner request)
Options: (1) DisplayServices' brightness change notifications (push, private API); (2) poll the built-in
brightness every second (simple, but wakes the CPU and lags); (3) mirror only our own key presses (misses
Control Center, the Touch Bar and auto-brightness). **Chosen: (1)**, resolved with `dlsym` and absent if
missing (D3), so idle cost stays zero. Prototype on macOS 27: the notification carried the new value and
arrived immediately. Mapping is the same percentage; bursts from auto-brightness go through each monitor's
coalescing queue. Verified on hardware: Mac 0.6 → monitor 60 %, 0.2 → 20 %, nothing follows once off.

### D14. Dimming below the backlight's minimum (owner request)
Options: a black overlay window (blocks or complicates clicks, screenshots and full-screen apps; a classic
"dimmer" app trick), the gamma/colour-curve table (what the GPU sends; no windows involved), or lowering
contrast over DDC (hardware, but small range). **Chosen: gamma**, scaling the display's current curve so a
calibrated profile keeps its shape. The slider and keys run −100…100: 0…100 is the backlight; below 0 the
backlight sits at its minimum and the picture scales linearly to pure black at −100 (owner: "like you can't
see anything"). Key steps stop at 0 when crossing it. Verified: macOS restores the curve when the process exits,
so a crash can't leave a screen dark; another process can read the change, which is how it was measured.
Below 0 is app-only: the CLI can't hold a curve after it exits.
