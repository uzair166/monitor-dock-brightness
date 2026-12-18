# Lessons

## 2026-12-16 — Verify UI with the same input a person gives
**What happened:** synthetic clicks with `cliclick` didn't open the popover, and I started adding a
launch flag to open it programmatically. The owner pointed out real clicks worked and the test process was
wrong. Measured: `cliclick` maps y = −1426 to −2354 on a screen above the main display.
**Rule:** when a UI check fails but a person's real interaction works, the test tool is the suspect. Measure
where the input actually lands before changing the app. UI checks post CoreGraphics events at Accessibility
coordinates (`scripts/ui/click.swift`) and never rely on test-only code paths in the app.

## 2026-12-17 — Test input must only touch the app under test
**What happened:** to dismiss the popover I posted a click at an arbitrary point (700, 900) on the built-in
screen, next to the Dock; it activated Finder. Earlier, moving the pointer with the click tool clicked once
on the external screen.
**Rule:** UI scripts click only at coordinates read from the app's own windows or status item. Dismiss with
the keyboard (Escape), move the pointer with `scripts/ui/move.swift`, never "click somewhere empty".

## 2026-12-18 — A failed target lookup must stop the script, never click a default
**What happened:** `open-popover.sh` couldn't find the menu bar icon (Accessibility lookup failed), kept going
with empty coordinates and clicked (0, 0): the Apple menu on the owner's MacBook screen.
**Rule:** every UI script validates the coordinates it is about to click and exits if they're missing or
zero-sized. Clicks only ever go to positions read from the app under test.
