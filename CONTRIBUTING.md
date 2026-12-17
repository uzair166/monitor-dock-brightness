# Contributing

Thanks for helping. The most useful contribution is a **compatibility report**: open an issue with your
Mac, dock and monitor models, and the output of `monitor-dock-brightness doctor`.

For code:

1. Read `AGENTS.md` (engineering rules), `docs/SPEC.md` and `docs/ARCHITECTURE.md`.
2. Write the failing test first. Protocol and policy logic lives in `BrightnessCore` as pure functions;
   hardware sits behind ports with simulated doubles in `BrightnessTesting`.
3. Run `scripts/check.sh`. If you changed anything that talks to hardware, also run the hardware contract
   (`MDB_HARDWARE=1 xcrun swift test --filter Hardware`) and say which dock and monitor you used.
4. Keep commits small, using Conventional Commits (`fix(kit): …`).

New docks sometimes behave differently (see ARCHITECTURE D10 for what one hub taught us). If yours does, the
simulated hub should learn the behaviour too, so the tests reproduce it.
