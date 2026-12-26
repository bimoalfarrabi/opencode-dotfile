# Elixir Guardrails

Use this guardrail after the user approves Elixir. Embrace immutable functional pipelines and OTP supervision rather than simulating OOP classes with processes.

## Sweet Spot

- Real-time messaging, presence, collaborative dashboards, notifications, and high-fanout WebSocket/PubSub systems (Phoenix Channels & LiveView).
- Soft-realtime backend services, telecom/IoT ingestion, and background job pipelines needing fault isolation and predictable latency under heavy concurrency.
- Interactive server-rendered web apps via Phoenix LiveView without maintaining a separate JavaScript SPA and state-sync layer.

## Skip When

- CPU-bound number crunching, image/video encoding, or tight numeric loops without Rust/C NIF offloading (use Rust, C/C++, or Go).
- Standalone single-binary end-user CLIs where BEAM startup and release packaging add unnecessary weight (use Go or Rust).
- Python-native ML/AI research ecosystems (use Python) or simple low-cost shared-hosting sites (use PHP).

## Common AI Anti-Patterns

1. **Imperative `if`/`else` chains and nested `case` pyramids -> Use pattern matching in function heads and `|>` pipelines.**
   Dispatch variants via multi-clause functions, guard clauses, and clean `|>` transformations over `Enum` (or `Stream` for lazy large sequences) rather than mutating accumulator flags.

2. **Using `GenServer` as an OOP class or code-organization wrapper -> Put domain logic in plain stateless modules.**
   Reserve `GenServer`, `Agent`, and OTP processes strictly for runtime state, concurrency boundaries, backpressure, or fault isolation—never wrap pure data logic in processes that become serialization bottlenecks.

3. **Defensive `try`/`rescue` around normal control flow -> Return `{:ok, value}` / `{:error, reason}` tuples and let Supervisors handle crashes.**
   Compose expected failures with `with` blocks and tagged tuples; reserve `rescue` for boundaries interfacing with raising external code, letting unexpected failures crash cleanly under OTP supervision.

4. **Raw `spawn` or `spawn_link` for background work -> Use supervised OTP trees (`Task.Supervisor`, `DynamicSupervisor`).**
   Never start unsupervised processes that leak or silently die; register long-lived workers in the application supervision tree and run ad-hoc async tasks under `Task.Supervisor`.

5. **Splitting Phoenix into a React/Next.js SPA + JSON API by default -> Use Phoenix LiveView or HEEx templates first.**
   LiveView handles real-time UI updates, forms, and presence over a single stateful socket; introduce a separate SPA only when the Anti-Overkill Web Rule in `references/decision-matrix.md` requires offline-first or heavy client-canvas state.

6. **Bypassing Ecto changesets or triggering N+1 queries -> Validate through changesets and preload explicitly.**
   Route external writes through dedicated Ecto changesets inside bounded Context modules, use explicit `Repo.preload/2` or query `preload:` clauses, and never leak `Repo` queries directly into templates.

7. **Blocking the scheduler or copying huge payloads across processes -> Isolate blocking work and pass references cleanly.**
   Avoid long synchronous NIFs or unchunked massive messages between processes; use ETS for high-read shared caches with a clear owning process.

## Idiomatic Layout & Minimal Tooling

```text
<app>/
├── mix.exs                # Project config, dependencies, OTP application entrypoint
├── config/                # compile-time and runtime.exs configuration
├── lib/
│   ├── <app>/             # Domain Contexts, Ecto schemas, OTP supervisors/workers
│   └── <app>_web/         # Phoenix LiveViews, controllers, components (web apps only)
└── test/                  # ExUnit tests (async: true where safe)
```

- **Minimal tooling:** Lean on OTP (`Supervisor`, `Registry`, `ETS`, `Task`), Phoenix (`PubSub`, `Presence`, `LiveView`), and Ecto; add `Oban` for durable PostgreSQL-backed background jobs before introducing Redis or external brokers.

## Compiler & Verification Loop

Run these commands after edits and resolve all compiler warnings before finishing:

```sh
mix format --check-formatted
mix compile --warnings-as-errors
mix test
```

- Run `mix format` if formatting fails, and run `mix credo --strict` or `mix dialyzer` when configured in `mix.exs`.
- Fix unused variables, unreachable clauses, and undefined function warnings rather than suppressing them.
