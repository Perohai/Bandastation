# Testing TGUI with Bun

Run the frontend suite from the repository root with `tools/build/build.bat tgui-test`
on Windows or `tools/build/build.sh tgui-test` on Linux. For the pre-PR checks,
see the [full TGUI build](../README.md#important-memo).

With dependencies installed and Bun on your path, run a focused test from
`tgui/` so Bun loads [bunfig.toml](../bunfig.toml).

```sh
bun test ./packages/tgui/constants.test.ts
bun test ./packages/tgui/interfaces/Radio.test.tsx
```

Use `bun tgui:test` from the same directory for the full suite.

## Choosing a test

- For a data transformation, use a nearby `.test.ts` with `describe`, `it` and
  `expect` from `bun:test`. See [constants.test.ts](../packages/tgui/constants.test.ts)
  for a minimal example.
- For an interaction, use a nearby `.test.tsx` with React Testing Library.
  Exercise the real control and check what the user sees or which action it sends.
  [Radio.test.tsx](../packages/tgui/interfaces/Radio.test.tsx) shows how to
  test an interactive interface.

[happydom.ts](../happydom.ts) registers Happy DOM, loads the
[BYOND mocks](../packages/tgui/__mocks__/setup.ts) and runs React Testing Library
cleanup after each test. Check actual dimensions and rendering in
[browser preview](preview.md). Verify DM permissions, state changes and other
server effects in a DM test or an in-game scenario.
