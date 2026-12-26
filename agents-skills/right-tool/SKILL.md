---
name: right-tool
description: Use when starting a new software project, greenfield service, CLI, web app, or prototype where the technology stack is not yet decided, or when the user asks for stack selection and initial architecture. Do not use when working inside an existing codebase, fixing bugs, adding features to an existing repository, or editing standalone config and documentation files.
---

# right-tool

Enforce constraint-driven technology selection and idiomatic language guardrails for greenfield software. Stop agents from defaulting to TypeScript/Next.js or Python when another stack fits the project constraints better.

## Hard Stop Rules

These prohibitions apply immediately whenever this skill triggers:

1. **No premature scaffolding.** Do NOT run project initialization commands (`npm init`, `pnpm init`, `yarn init`, `npx create-*`, `go mod init`, `cargo init`, `dotnet new`, `rails new`, `composer create-project`, `mix new`, `uv init`, `poetry init`, `cmake`, etc.) before the user approves a stack.
2. **No premature files.** Do NOT create source files, package manifests, lockfiles, Dockerfiles, or starter templates before stack approval.
3. **No silent defaults.** When the user does not specify a language or framework, do NOT silently pick TypeScript/Next.js or Python. Run the four-step workflow below.
4. **Gate condition.** Scaffolding and file creation may begin only after one of two observable events:
   - The user explicitly selects a stack in response to Step 3, or
   - The User Override rule below applies.

## Edge-Case Rules

Evaluate these rules before starting Step 1:

- **Existing Repository Detection:** Inspect the working directory first. If project manifests or source trees already exist (`package.json`, `go.mod`, `Cargo.toml`, `pyproject.toml`, `Gemfile`, `*.csproj`, `pom.xml`, `build.gradle`, `composer.json`, `mix.exs`, `CMakeLists.txt`, or a populated `src/`), do NOT run stack selection—work within the existing stack. Override this only if the user explicitly requests a new standalone service, sidecar, or greenfield rewrite.
- **User Override:** If the user explicitly names a language or stack up front (e.g., "Build a CLI in Python" or "Use Next.js"), respect that choice without arguing, lecturing, or stalling with competing proposals. Consult `references/decision-matrix.md` only to check for a severe mismatch: if one exists, add at most a single 1-line caveat stating the concrete trade-off. Perform a quick 1-line scale calibration (`Small`, `Medium`, or `Large`) so the right handoff tier is selected, then jump directly to Step 4.
- **Hybrid Stack Criteria:** Propose a multi-language (hybrid) stack ONLY for `Medium` or `Large` projects, and ONLY when a single language hits a concrete technical boundary (e.g., a Python ML/inference worker behind a compiled API, a Rust native extension for a CPU hot path, or a rich client SPA backed by a non-JS backend). Keep `Small` projects single-language unless the target platform requires a split.
- **Unlisted Languages:** If the user explicitly selects a language without a guardrail file in `references/languages/`, proceed to Step 4 using the matching scale section of `references/handoff-templates.md` and apply idiomatic conventions for that language without fabricating missing reference files.

## Workflow

Execute these four steps in strict order.

### Step 1: Scope & Scale Calibration

Classify the request into one scale tier using observable scope:

- **Small:** Single-purpose CLI, utility, script, focused worker, or micro-app. Minimal persistence, 1 deployment unit, small operational surface.
- **Medium:** Multi-feature web app, internal tool, SaaS MVP, or API service with persistence, authentication, background jobs, or several user workflows.
- **Large:** Multi-service system, high-throughput platform, strict latency or reliability SLOs, complex domain boundaries, or multi-team longevity.

**Clarifying question rules:**
- Ask **at most 3** sharp questions in a single turn, and ONLY when missing constraints would change the stack recommendation.
- If you ask clarifying questions, **stop and end your turn**—wait for the user's answers before running Steps 2–3.
- Focus questions on unknowns that split stack choices (e.g., distribution target, concurrency/latency needs, or required client interactivity).
- Skip questioning entirely when the user's prompt already contains enough constraint signal.
- Never ask leading questions such as "Do you want to use TypeScript/Next.js?" before completing Step 3.

### Step 2: Constraint Extraction

Before evaluating any language or framework, extract and state these five constraints from the user's request (mark unknowns explicitly instead of assuming):

1. **Deployment & distribution:** Single static binary, container, serverless, shared hosting, desktop installer, browser, or edge/embedded target.
2. **Concurrency & latency:** Expected request volume, tail-latency sensitivity, long-lived connections (WebSockets, SSE, gRPC), or background job throughput.
3. **Workload shape:** CPU/memory-bound work (parsing, media encoding, simulation, cryptography) vs. I/O-bound work (CRUD, HTTP orchestration, queues).
4. **UI interactivity:** Headless/CLI, static or content pages, standard CRUD forms/dashboards, or rich client-side state (canvas, offline sync, collaborative editor).
5. **Ecosystem & hardware:** Required ML/GPU libraries, OS/Windows/.NET bindings, embedded/FFI/SIMD requirements, existing infrastructure, or team fluency.

### Step 3: Objective Stack Proposal

1. Read `references/decision-matrix.md`.
2. Match the extracted constraints against the Workload-to-Stack Matrix, the Anti-Overkill Web Rule, and the Red Flags table.
3. Select **2–3** genuinely viable options, ranked with a clear primary recommendation. Never pad the list with strawman choices.
4. Present the proposal using this exact output structure:

```markdown
**Calibrated Scale:** <Small | Medium | Large> — <1-line reason>

**Extracted Constraints:**
- Deployment & distribution: <...>
- Concurrency & latency: <...>
- Workload shape: <...>
- UI interactivity: <...>
- Ecosystem & hardware: <...>

**Recommended Stacks:**
1. **<Primary Stack>** (Recommended)
   - **Fit:** <concrete mapping to extracted constraints>
   - **Trade-off:** <concrete operational, ecosystem, or ergonomics cost>
2. **<Alternative Stack>**
   - **Fit:** <concrete mapping to extracted constraints>
   - **Trade-off:** <concrete operational, ecosystem, or ergonomics cost>
3. *(Optional)* **<Third Stack>** — include a 3rd option only when genuinely competitive.

Which stack would you like to use? (Or specify another language/framework.)
```

5. **HARD STOP:** End your turn immediately after this proposal and wait for the user's selection. Do not scaffold, run init commands, or write speculative starter code.

### Step 4: Progressive Disclosure Load

Execute this step ONLY after the user approves a stack (or via User Override):

1. Read **ONLY** the single matching guardrail file from `references/languages/`:
   - `references/languages/go.md`
   - `references/languages/rust.md`
   - `references/languages/ruby.md`
   - `references/languages/csharp.md`
   - `references/languages/java-kotlin.md`
   - `references/languages/php.md`
   - `references/languages/elixir.md`
   - `references/languages/c-cpp.md`
   - `references/languages/python.md`
   - `references/languages/typescript.md`
   *(For an approved hybrid stack, load only the approved language files, typically 2.)*
2. Read `references/handoff-templates.md` and apply **ONLY** the section matching the calibrated scale (`Small`, `Medium`, or `Large`).
3. Never preload all language files into context or inflate a project with sections from a higher scale tier.
4. Produce the proportional planning document from the selected template—present it in your response by default, and write it to a repo file only when requested or appropriate for `Large` systems—then scaffold and implement strictly following the loaded language guardrail(s).

## Anti-Default Checks

Do not bypass this workflow using these common rationalizations:

| Rationalization | Required Action |
|---|---|
| "It is just a quick prototype; I will scaffold Next.js now." | Stop. Run Steps 1–3; a server-rendered monolith or single binary is often faster to ship and operate. |
| "The user said 'web app', which implies React + Node." | Stop. Apply the Anti-Overkill Web Rule in `references/decision-matrix.md` before proposing an SPA. |
| "I can initialize the repo first and swap stacks if needed." | Violation of Hard Stop Rule 1. Create zero files until the user confirms the stack. |
| "Let me read every file in `references/languages/` to compare." | Violation of Step 4. Compare options using `references/decision-matrix.md` only; load one language file after approval. |
| "Python is easy to start; packaging can be solved later." | Check distribution constraints first. End-user CLIs and low-latency proxies trigger Red Flags in `references/decision-matrix.md`. |

## Pre-Handoff Verification

Confirm every item before sending Step 3 or executing Step 4:

- [ ] Zero init commands or project files were created before stack confirmation.
- [ ] All five constraints were stated before proposing languages.
- [ ] `references/decision-matrix.md` was consulted, including the Anti-Overkill Web Rule and Red Flags.
- [ ] Only the approved language file(s) were loaded in Step 4, and only the calibrated scale section of `references/handoff-templates.md` was applied.
