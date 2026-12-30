# Building screens


Read `src/ui/README.md`, the actual component sources in `src/ui`, `src/nav/routes.ts`, `src/lib/app/README.md` and the loaders in `src/lib/app`.

- Replace the stubs in your `src/screens/<area>/index.tsx`, keeping every route name. Register each route there with its options. Use `useNav`, `useParams`, `useSheetPayload`, `openMedia`, `openSearch`.
- Match the behavior and options of the corresponding old screens in `../apps/web/src`. Preserve every user-facing option. Follow the layout in `docs/design/`.
- Build only from `@/ui` components and theme tokens. No hardcoded accent colors. Consistent 16pt margins. Glass only on floating chrome.
- Cover loading, empty and error states. Use `confirm` for destructive actions and `toast` for feedback.
- Sheets: `SheetScreen`. Pass data through `{ payload }`. To leave a sheet for a pushed screen, go back and then navigate.
- Do not edit `src/ui`, `src/nav`, `src/App.tsx` or `Modules`. You may fix or extend the specific `src/lib/app` loaders assigned to you when they are incomplete or wrong compared with the old page. Report kit gaps and work around them locally.
- NitroUI: no raw strings directly inside `View`; guard `&&` with booleans. Keep rows light and memoize where lists are long.
- Check with `bun run typecheck` and `bun test`. Parallel workers should leave native builds to the integrator.
