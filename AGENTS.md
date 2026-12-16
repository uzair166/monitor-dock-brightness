# Working on HubBrightness

Read `docs/SPEC.md` (what and why) and `docs/ARCHITECTURE.md` (how) first. The board is `tasks/todo.md`:
work one task at a time, finish it properly (verified and committed), then take the next. Add tasks as you find
them.

## Non-negotiables

1. **Test first.** Write a failing test, watch it fail for the right reason, write the minimum code, refactor.
   A compiler error is not a failing test.
2. **Functional core, imperative shell.** Protocol and policy decisions (packet encoding, CRCs, parsing, route
   choice, coalescing, value mapping) are pure functions in `HubBrightnessCore`: no IO, no clock, no globals.
   Shells load, call the core, apply effects.
3. **Every external effect sits behind a port** (`DPCDBus`, `I2CBus`, `DisplayCatalog`, clock). Each port has a
   real adapter, an in-memory double and **one contract suite run against both**. A double enforces every
   rule the real thing has; the contract proves it.
4. **Deep modules.** Small public surface, rich private implementation. Default to `internal`/`private`; make
   things `public` deliberately. No pass-through layers.
5. **Define errors out of existence.** Types that can only be built valid (`VCPCode`, `HubPort`,
   `DPCDWrite`), idempotent operations, normalise instead of reject. Errors that remain are enum cases, never
   strings.
6. **Verify, don't assume.** Prove claims with a test, a build, a live hardware check or a measurement, and
   say how. Performance claims need a before/after number.
7. **Bugs are fixed at the root, as a class:** name the class, weigh 2–3 fixes, write the reproducing test,
   fix every instance, record why.
8. **Decide deliberately.** Real design choices list the options and the reason for the pick in
   `docs/ARCHITECTURE.md` (or the spec).

## Swift

- Swift 6 language mode, strict concurrency, no warnings. UI state on `@MainActor`; hardware IO on actors,
  never on the main thread.
- Bound every hardware wait (timeouts, retry limits). Handle missing private symbols, sleep/wake, hot-plug and
  late replies.
- Minimal comments: names, types and small functions carry meaning. Comments only for architecture and a
  non-obvious *why* (a spec section, a measured limit, a hardware quirk).
- No dependencies unless they clearly beat writing it ourselves; the app should have none.

## Tests

- Swift Testing. One behaviour per test, through the public surface. Fresh world per test: no shared state,
  no sleeps (inject the clock), no ordering.
- Enumerate inputs: parameterised cases named after the rule they check; property-style loops for codecs.
- Hardware contract suites also run against real hardware with `HUBBRIGHTNESS_HARDWARE=1`.
- `scripts/check.sh` runs everything deterministic. Run it before calling a task done.

## Safety

- DPCD writes are limited by type to the sideband request buffer and its acknowledge bit. Never add a general
  DPCD write.
- Never write firmware, never toggle MST mode.

## Git

Conventional commits (`feat(core): …`). Atomic commits that pass `scripts/check.sh`. Keep build output,
personal machine details (serial numbers, local paths) and credentials out of Git.
