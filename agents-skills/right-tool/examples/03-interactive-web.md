# Example 03: Visual Node-Graph Editor (Medium Scale — TypeScript Is the Right Tool)

Demonstrates that `right-tool` is constraint-driven, not anti-TypeScript: when rich browser-side state and sub-100ms canvas interactions are the core problem, TypeScript is recommended directly.

## Prompt

> Build a browser-based visual workflow and node-graph editor with drag-and-drop nodes, keyboard shortcuts, undo/redo history, and JSON export.

## Typical Default Agent Behavior

*Typical unguided behavior (illustrative, not a benchmark):* An unguided agent picks React/TypeScript immediately without verifying constraints, often scaffolding an unnecessary Next.js backend or monorepo, reaching for Redux + `lodash` + `uuid`, scattering `any` / `as WorkflowGraph` casts on JSON import, and syncing graph state through brittle `useEffect` chains.

## With `right-tool` (Steps 1–3 Proposal)

Per [SKILL.md](../SKILL.md), the agent creates **zero files**, extracts constraints, checks both the Anti-Overkill Web Rule and "When TypeScript or Python IS the Right Tool" in [decision-matrix.md](../references/decision-matrix.md), and stops with this proposal:

---

**Calibrated Scale:** Medium — Multi-feature client-side interactive application with graph editing, keyboard handling, command history, and schema-validated import/export.

**Extracted Constraints:**
- Deployment & distribution: Static browser web app (no backend persistence requested; JSON import/export in-browser).
- Concurrency & latency: Sub-16ms frame responsiveness during pointer drag, selection, pan/zoom, and instant undo/redo.
- Workload shape: Primarily stateful UI/DOM/SVG/Canvas interaction; light client-side graph validation unless graphs scale to thousands of nodes.
- UI interactivity: Rich client-side visual editor with drag-and-drop, shortcuts, and local undo/redo history (explicitly justifies an SPA under the Anti-Overkill Web Rule).
- Ecosystem & hardware: Browser runtime is primary; native Web APIs (`PointerEvents`, `File`, `Blob`, `crypto.randomUUID`, `structuredClone`) apply directly.

**Recommended Stacks:**
1. **TypeScript (Vite + React with SVG/Canvas graph layer, single-package static app)** (Recommended)
   - **Fit:** Executes natively in the browser, models nodes/edges/commands cleanly with discriminated unions, and avoids any server round-trips or backend deployment overhead.
   - **Trade-off:** Very large graphs (thousands of nodes with heavy auto-layout/simulation) can hit main-thread JS performance limits unless moved to a Web Worker or WASM.
2. **TypeScript UI + Rust/WASM Graph Engine (Hybrid)**
   - **Fit:** Keeps UI rendering in TypeScript while offloading heavy graph validation, topological sorting, or force-directed layout to deterministic compiled WASM.
   - **Trade-off:** Adds Rust toolchain, `wasm-bindgen` glue, and cross-boundary serialization overhead that is unnecessary for typical tens-to-hundreds-node workflows.

Which stack would you like to use? (Or specify another language/framework.)

---

*(Hard stop: the agent ends its turn and waits for the user's choice.)*

## After User Picks TypeScript (Step 4 Execution Summary)

Once the user replies `"TypeScript"`, Step 4 loads **only** [references/languages/typescript.md](../references/languages/typescript.md) and applies **only** the `Medium` section of [references/handoff-templates.md](../references/handoff-templates.md).

### Handoff & Architectural Decisions

- **Proportional Planning:** Presents a concise Medium Project Plan in the response defining the single-package static client architecture, core graph state (`WorkflowGraph`, `Node`, `Edge`, `HistoryStack`), pure reducer/command model for undo/redo, JSON schema contract, and 3 implementation milestones.
- **Anti-Patterns Avoided (from `typescript.md`):**
  - Configures `"strict": true` and `"noUncheckedIndexedAccess": true` in `tsconfig.json` with zero `any` or blind `as` casts.
  - Models editor actions and node variants as discriminated unions with exhaustive `switch` (`never` guard).
  - Validates imported JSON from `unknown` using Zod/Valibot at the file-import boundary instead of trusting `JSON.parse(...) as WorkflowGraph`.
  - Uses native `crypto.randomUUID()` and `structuredClone()` instead of pulling `uuid` or `lodash`, skips unnecessary backend/monorepo/Redux sprawl, and derives computed graph summaries inline during render instead of `useEffect` state sync.

### Verification Loop Run Before Finishing

```sh
npx tsc --noEmit
npx vitest run
npm run lint               # when configured in package.json
```
