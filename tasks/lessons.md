# Lessons

## 2026-12-16 — Verify UI with the same input a person gives
**What happened:** synthetic clicks with `cliclick` didn't open the popover, and I started adding a
launch flag to open it programmatically. The owner pointed out real clicks worked and the test process was
wrong. Measured: `cliclick` maps y = −1426 to −2354 on a screen above the main display.
**Rule:** when a UI check fails but a person's real interaction works, the test tool is the suspect. Measure
where the input actually lands before changing the app. UI checks post CoreGraphics events at Accessibility
coordinates (`scripts/ui/click.swift`) and never rely on test-only code paths in the app.
