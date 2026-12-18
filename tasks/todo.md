# MonitorDockBrightness task board

One task at a time. Each task is done only when it is verified (test, build or live check) and committed.
New tasks are added as they are discovered.

## Phase 0 — Foundations
- [x] T1 Write the product spec (problem, users, core journey, scope, non-goals) — docs/SPEC.md
- [x] T2 Decide the architecture (options weighed, choice recorded) — docs/ARCHITECTURE.md
- [x] T3 Engineering rules for this repo (adapted from the owner's principles) — AGENTS.md
- [x] T4 Package skeleton: SwiftPM targets, Swift 6 strict concurrency, check script, CI

## Phase 1 — Core (pure, test-first)
- [x] T5 DDC/CI packets: encode get/set VCP, decode replies, checksums, error cases
- [x] T6 MST sideband messages: header + CRC4, body + CRC8, chunk reassembly
- [x] T7 LINK_ADDRESS reply parsing: find the hub port with a sink
- [x] T8 REMOTE_I2C_READ / REMOTE_I2C_WRITE bodies and reply parsing

## Phase 2 — Hardware boundary (ports + doubles + contracts)
- [x] T9 DPCD port + simulated MST hub double + contract suite
- [x] T10 Direct I2C port + DirectDDC shell + double (hardware: only the "blocked by hub" path is verifiable here — see T12)
- [x] T11 Real sideband adapter over the private IOKit calls (resolved at runtime, fail closed); contract passes on real dock
- [x] T11a Reply detection robust to stale window and lost ready flag (D10), SidebandTunnel shell
- [x] T12 Display discovery: match hardware services to screens (EDID identity)
- [x] T13 Route selection: direct DDC first, MST tunnel second, software dimming last
- [x] T14 Serial per-display command queue: latest value wins, bounded retries, timeouts

## Phase 3 — CLI
- [x] T15 `monitor-dock-brightness` CLI (list / get / set / chg), tested end to end over doubles

## Phase 4 — App design (each element its own piece of work)
- [x] T16 UI concepts: at least three options for the overall shape, one chosen with reasons
- [x] T17 Design: menu bar icon
- [x] T18 Design: the popover (display rows, sliders, states)
- [x] T19 Design: brightness-key HUD
- [x] T20 Design: settings + first-run permission flow
- [x] T21 Design: app icon + logo (drawn in code), name everywhere (Finder, Launchpad, Spotlight, About panel), first-launch moment so opening the downloaded app feels like a real app (owner request)

## Phase 5 — App build (one element per task)
- [x] T22 App shell: menu bar item, popover, launch at login
- [x] T23 Popover: live display list with brightness slider
- [x] T24 Popover: contrast / volume, unsupported states, errors that lead to an action
- [x] T25 Brightness keys: media-key capture, display under the pointer
- [x] T26 HUD
- [x] T26a Volume keys → monitor speakers (VCP 0x62, mute 0x8D) — verified with sound routed to the monitor (volume ±1 step, mute toggles)
- [x] T26b Fine steps (⌥⇧) and all-displays (⌃, since ⌥ is macOS's) modifiers
- [x] T26c Sync with the Mac's brightness (owner request, later): a Settings checkbox "Match the Mac's brightness".
  Options to weigh: (1) observe the built-in display's brightness via the private DisplayServices
  `DisplayServicesGetBrightness` + its change notification (instant, private API, fail closed like D3);
  (2) poll CoreDisplay brightness every ~1 s (simple, laggy, wakes the CPU — against "idle cost zero");
  (3) only mirror when the user presses brightness keys (no observation, but misses Control Center slider
  and auto-brightness). Also decide the mapping (same %, or an offset/curve calibrated by the user, since
  external panels are usually brighter at the same %) and pacing (auto-brightness changes slowly and often:
  coalescing + 100 ms pacing already cover it). Prototype (1), measure CPU at idle and latency.
- [x] T27 Settings window
- [x] T28 Sleep/wake, hot-plug and display reconfiguration (sleep/wake verified on hardware; unplug/replug needs the owner)
- [x] T29 Walk the core journey on real hardware; measure latency

## Owner checks
- [x] Dock unplug/replug: keys and slider recover (second replug, with logging: press logged and applied).
  The first replug left keys unresponsive in a build without logging; not reproduced since. Key presses and
  decisions are now logged, and the event tap is re-validated after every display change.
- [x] npm publish (T34)

## Next release
- Event-tap re-validation after display changes and key-path logging (in main, not yet in 0.2.0)

## Phase 6 — Ship
- [x] T30 README (problem, how it works, compatibility, install), LICENSE, CONTRIBUTING, SECURITY
- [x] T31 Public GitHub repo + CI green
- [x] T32 Signed + notarized release ZIP
- [x] T33 Homebrew cask in uzair166/homebrew-tap (0.2.0; tap CI green for both casks on macos-15)
- [x] T34 npm package — 0.1.0 and 0.2.0 published by the owner; verified from the registry (zip digest matches)
- [x] T35 Compatibility reporting: a `monitor-dock-brightness doctor` output people can paste into issues
- npm package shipped a stale 0.1.0 zip next to 0.2.0 (pack script now clears vendor/; size only, install was correct)

## Found in owner testing (2026-12-17)
- [ ] T36 Keys silently did nothing after installing the Homebrew build: Accessibility is tied to the signature,
  so a differently signed copy (dev → Developer ID) had none, and macOS didn't re-show its prompt after a reset.
  Fix: when keys are on but permission is missing, the popover shows a line + "Allow in System Settings" button
  (opens the pane, explains the + button); Settings explains the macOS 27 pane name ("System & App Protection
  Override"). Test with the trust state injected.
- [x] T37 Dim below 0 % (owner request): the brightness slider and keys continue past the backlight's minimum
  into software dimming (gamma, not an overlay), only once the backlight is at 0. Options weighed in D14.
