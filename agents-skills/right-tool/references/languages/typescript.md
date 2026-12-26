# TypeScript Guardrails

Use this guardrail after the user approves TypeScript. Write strict, modern, minimal TypeScript—leveraging the type system and native platform APIs without legacy JS bloat or premature architecture sprawl.

## Sweet Spot

- Browser-first interactive applications, collaborative editors, offline-capable clients, and complex client-side UI state.
- Full-stack web apps where sharing validation schemas and types between a rich frontend and a thin BFF/API materially reduces contract drift.
- Browser extensions, VS Code extensions, Figma plugins, and edge-JS runtimes (Cloudflare Workers, Deno Deploy).

## Skip When

- Single-binary end-user CLIs, low-memory system daemons, or CPU-bound engines (use Go, Rust, or C/C++).
- Standard CRUD forms/admin apps where a server-rendered monolith (Rails, Laravel, Phoenix LiveView) ships with less moving-parts overhead unless the team is TypeScript-only.
- ML/AI model training and scientific data pipelines (use Python).

## Common AI Anti-Patterns

1. **Loose `tsconfig.json`, `any` escapes, and blind `as Foo` casts -> Enable `strict: true` and narrow from `unknown`.**
   Enable `"strict": true` (and `"noUncheckedIndexedAccess": true` where practical). Treat external JSON, HTTP payloads, and `process.env` as `unknown` and validate at boundaries with Zod, Valibot, or a Standard Schema validator.

2. **Deep OOP class hierarchies and abstract factories -> Prefer discriminated unions, plain functions, and `readonly` data.**
   Model domain states with tagged unions (`{ status: "ok"; data: T } | { status: "error"; reason: string }`) and exhaustive `switch` checks using a `never` guard instead of inheritance trees.

3. **Pulling legacy libraries (`moment`, `lodash`, `axios`, `uuid`) -> Use native Web and Node 20+ APIs.**
   Use native `fetch`, `URL`/`URLSearchParams`, `Intl.DateTimeFormat`/`Intl.NumberFormat`, `crypto.randomUUID()`, `structuredClone`, array methods, and `node:test` before adding third-party utility packages.

4. **Premature monorepos, Redux/global-store sprawl, and microservice splits -> Start as a single package with colocated modules.**
   Keep state local or URL-driven before adding a global client store, and do not split frontend and backend into separate services or Turborepo workspaces on `Small` or early `Medium` apps without a concrete multi-package consumer.

5. **`useEffect` fetch waterfalls and duplicated derived state in React UIs -> Load data at the server/route boundary and derive values inline.**
   Compute derived values directly during render instead of syncing state inside `useEffect`, and use framework loaders/server components or a dedicated query client rather than manual `useEffect` + `fetch` chains.

6. **Swallowing rejected promises or throwing raw strings -> Handle async errors explicitly with typed `Error` subclasses or result unions.**
   Always `await` or attach rejection handling, narrow `catch (err: unknown)` with `err instanceof Error`, and propagate `AbortSignal` into cancellable `fetch` calls.

7. **Silencing compiler errors with `@ts-ignore`, `@ts-nocheck`, or `!` non-null assertions -> Fix the underlying type contract.**
   Use proper control-flow narrowing or type predicates; if an escape hatch is unavoidable, use `@ts-expect-error` with an inline justification.

## Idiomatic Layout & Minimal Tooling

```text
<project>/
├── package.json           # Explicit scripts: typecheck, test, lint, build
├── tsconfig.json          # strict: true, noUncheckedIndexedAccess: true, moduleResolution: bundler/nodenext
├── src/                   # Feature/domain modules (avoid catch-all utils.ts dumps)
└── tests/ (or *.test.ts)  # node:test or Vitest tests
```

- **Minimal tooling:** Prefer native Node 20+/22+ (`node --test`, built-in `fetch`) or Vite + Vitest for web builds; avoid adding Babel, Webpack, or custom build chains when `tsc`, Vite, or framework defaults suffice.
- **Module hygiene:** Use ESM (`"type": "module"` in `package.json`) on new projects, keep `moduleResolution` consistent with the target runtime (`bundler` for Vite/frameworks, `nodenext` for Node ESM), and avoid mixing CommonJS `require()`.

## Compiler & Verification Loop

Run type-checking, tests, and configured lint/format checks before finishing:

```sh
npx tsc --noEmit           # or: pnpm exec tsc --noEmit
npm test                   # e.g. npx vitest run, npx tsx --test, or node --test (compiled JS / Node 22.6+ type stripping)

# When configured in package.json:
npm run lint               # e.g. eslint / biome check .
```

- Run the configured formatter check (`prettier --check .` or `biome format`) when present in `package.json`.
- Never ship code that fails `tsc --noEmit` or introduces new `any` casts to pass type-checking.
