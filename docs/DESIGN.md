# Design

The bar: it should feel like a part of macOS Apple forgot to ship. Native controls, system materials, no
branding inside the UI, nothing to learn.

## T16. Overall shape

| Option | For | Against |
|---|---|---|
| **A. Menu bar icon + popover with a slider per display** | Where Mac users look for "a setting I change often"; mirrors Control Center's Display module | One more menu bar icon |
| B. Brightness keys + HUD only, no visible UI | Zero clutter | Undiscoverable; nowhere to show errors or contrast/volume |
| C. Control Center / WidgetKit control | Lives in the system's own place | Control widgets have toggles and buttons, no sliders; can't read live hardware values |
| D. A normal window app | Room for everything | Wrong weight for a one-slider job |

**Chosen: A, with keys + HUD (B) layered on, and a "Show in menu bar" switch** for people who only use keys
(opening the app again shows Settings). C isn't possible for sliders; D is too heavy.

Built with SwiftUI `MenuBarExtra` in window style: the system draws the panel and its material, so it matches
the current macOS look (including Liquid Glass) without custom drawing.

## T17. Menu bar icon

Options: SF Symbol `sun.max`; `display` with a sun badge; a custom monitor-and-sun glyph.
**Chosen: `sun.max`** (template image). It reads as "brightness" at 16 pt, adapts to light/dark and tinted
menu bars, and needs no asset. `display` variants become unreadable at menu bar size.

## T18. Popover

```
┌──────────────────────────────────────┐
│ S34C65xV                    Via dock │   name (headline) · route (secondary, small)
│ ☀︎ ━━━━━━━━━●──────────────── ☀︎  36% │   slider, sun.min / sun.max ends, value (monospaced)
│ › Contrast & Volume                  │   disclosure, closed by default, remembered
│                                      │
│ Built-in Display                     │
│ Use the keyboard or Control Center.  │   secondary text, no slider (macOS owns it)
│──────────────────────────────────────│
│ Settings…                       Quit │
└──────────────────────────────────────┘
```

- Width 300 pt (Control Center module width). Rows reflow; never scrolls with ≤ 3 displays.
- Values are read from the monitor when the popover opens (≈100 ms, shown as a still slider, no spinner;
  values fill in). The slider is live: writes are coalesced and paced underneath (ARCHITECTURE D6, D10).
- Considered: one combined slider for all displays (rejected: monitors differ); showing the built-in
  display's slider (rejected: macOS owns it and the private API to set it is unrelated).
- **States**, each leading to an action:
  - *Reading* — slider disabled, last value dimmed.
  - *Didn't answer* — "Turn on DDC/CI in the monitor's menu, then" [Try Again].
  - *No control channel* — "macOS can't send settings to this display (DisplayLink, AirPlay, Sidecar)."
    [Learn More] opens the README section.
  - *macOS unsupported* (private API missing) — one line + [Check for Updates] link to Releases.
  - *Setting unsupported* — that row is simply not shown (contrast/volume only appear if the monitor
    reports them).
- Keyboard: arrow keys move the focused slider by 1 %, ⌥-arrows by 10 %; Tab moves between rows.

## T19. Brightness-key HUD

Options: Apple's private OSD framework (fragile across releases); a classic centred square; **a capsule
near the top-right of the target screen** in the style of current macOS HUDs.
**Chosen: capsule** — a non-activating `NSPanel` (ignores mouse, all Spaces, above full-screen apps) with
`sun.max` + a level bar + no number, fading out after 1.2 s; it appears on the screen that changed.
Reduce Motion: no slide, fade only.

## T20. Settings

One small window, three groups:
- **General:** Open at login · Show in menu bar
- **Keyboard:** Brightness keys control the display under the pointer (asks for Accessibility only when
  switched on; shows the permission state and a button to open System Settings if denied) · Volume keys
  control monitor speakers · Step size (Fine / Normal)
- **About:** version, link to the project, "Copy diagnostics" (the `doctor` report).

## T21. App icon

A rounded-square macOS icon: a monitor silhouette lit from a sun rising behind it. Drawn in code
(`scripts/draw-icon.swift`) so it is reproducible, like Limitwen's.
