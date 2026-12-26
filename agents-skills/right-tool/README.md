# right-tool

Constraint-driven tech stack selection and idiomatic language guardrails for AI coding agents.

## Without vs. With `right-tool`

| Project Request | Typical Unguided Agent | With `right-tool` |
|---|---|---|
| Fast CLI to check Markdown links in CI and on dev machines | Runs `npm init` or writes a Python script requiring a runtime and dependency install | Stops first, proposes **Go** (or **Rust**) for a single static binary, then loads `go.md` for stdlib-first Go |
| 40-person internal equipment checkout and asset tracker | Scaffolds Next.js + separate Express/FastAPI API + JWT plumbing + Docker Compose | Applies the Anti-Overkill Web Rule, proposes **Rails**, **Laravel**, or **.NET** monolith, then loads `ruby.md` |
| Browser-based visual node-graph editor with drag-and-drop & undo/redo | Jumps into React + Redux + loose `any` casts and `useEffect` sync chains | Still picks **TypeScript** (right fit for rich browser state), then loads `typescript.md` (`strict: true`, discriminated unions, boundary validation) |

## Why This Exists

AI coding agents default heavily to TypeScript/Next.js and Python on greenfield prompts because those stacks dominate public training corpora—not because they fit the workload. `right-tool` addresses two failure modes:

1. **Unchecked stack defaults:** Agents start running `npx create-next-app` or scaffolding a Python/Node service before asking about deployment targets, concurrency, latency, or UI complexity.
2. **Polyglot drift ("Go written like TypeScript"):** Even when told "use Go" or "use Rust", agents routinely import habits from JS/Java—dumping code into `utils/`, wrapping EF Core in generic repositories, spamming `.clone()`/`.unwrap()`, or splitting Rails/Laravel/Phoenix into unnecessary SPAs.

`right-tool` is a pure Markdown Agent Skill (zero runtime code, zero dependencies) that enforces a hard stop before scaffolding and loads one language's concrete idioms only after you pick a stack.

## How It Works

Defined in [SKILL.md](SKILL.md):

1. **Hard Stop & Scale Calibration:** Blocks all init commands (`npm init`, `go mod init`, `cargo init`, etc.) and file creation. Classifies the project as `Small`, `Medium`, or `Large` and asks at most 3 clarifying questions only if critical constraints are missing.
2. **Constraint Extraction:** Extracts five engineering constraints before touching languages: deployment/distribution, concurrency/latency, CPU vs. I/O workload, UI interactivity, and ecosystem/hardware.
3. **Objective Stack Proposal:** Consults [references/decision-matrix.md](references/decision-matrix.md) (including the Anti-Overkill Web Rule and Red Flags), proposes 2–3 genuinely viable stacks with concrete trade-offs, and **stops** for your decision.
4. **Progressive Disclosure Load:** Only after you pick a stack, the agent loads **only the single matching guardrail** in `references/languages/` and applies only the matching scale tier in [references/handoff-templates.md](references/handoff-templates.md)—keeping context lean and behavior focused.

### Built-In Edge-Case Rules

- **Existing repositories:** Detects existing project manifests (`package.json`, `go.mod`, `Cargo.toml`, `pyproject.toml`, `Gemfile`, `*.csproj`, etc.) and stays out of your way unless you explicitly ask for a new standalone service or rewrite.
- **Explicit user override:** If you name a language up front (e.g., "Build a CLI in Python"), the agent respects your choice without arguing, adds at most a 1-line caveat if a major mismatch exists, calibrates scale, and jumps straight to Step 4.
- **Hybrid stacks:** Multi-language architectures are proposed only for `Medium` or `Large` projects where a single language hits a hard boundary (e.g., Python ML worker behind a compiled API).
- **Unlisted languages:** If you choose a language without a built-in guardrail file, the agent still applies the calibrated handoff template and idiomatic practices without inventing missing reference files.

## Supported Language Guardrails

Each guardrail is loaded on demand in Step 4 and covers sweet spots, skip conditions, common LLM anti-patterns, idiomatic layout, and a concrete compiler/test verification loop:

| Stack | Guardrail File | Primary Sweet Spot |
|---|---|---|
| Go | [references/languages/go.md](references/languages/go.md) | Single-binary CLIs, high-throughput APIs, proxies, concurrent I/O daemons |
| Rust | [references/languages/rust.md](references/languages/rust.md) | Memory-safe systems, parsers, engines, WASM, native extensions, Tauri/native desktop |
| Ruby | [references/languages/ruby.md](references/languages/ruby.md) | Rapid CRUD web apps, SaaS MVPs, Hotwire/Turbo monoliths, developer CLI gems |
| C# (.NET) | [references/languages/csharp.md](references/languages/csharp.md) | High-perf typed web APIs, enterprise/Windows/.NET ecosystems, Avalonia/WPF desktop |
| Java / Kotlin | [references/languages/java-kotlin.md](references/languages/java-kotlin.md) | Large-scale enterprise services, JVM streaming (Kafka/Flink), Android backends |
| PHP | [references/languages/php.md](references/languages/php.md) | Content/e-commerce sites, Laravel/Symfony monoliths, low-ops VPS or shared hosting |
| Elixir | [references/languages/elixir.md](references/languages/elixir.md) | Realtime messaging, presence, LiveView apps, fault-tolerant soft-realtime concurrency |
| C / C++ | [references/languages/c-cpp.md](references/languages/c-cpp.md) | Hard real-time, embedded firmware, DSP, game/graphics engines, C-ABI kernels |
| Python | [references/languages/python.md](references/languages/python.md) | ML/AI training & inference, data/ETL pipelines, scientific computing, glue scripts |
| TypeScript | [references/languages/typescript.md](references/languages/typescript.md) | Browser-first interactive UIs, collaborative editors, extensions, edge-JS runtimes |

## Installation

### Quick Install (Recommended — Global)

Install globally with `-g` so the skill is available **before** a new repository exists:

```sh
npx skills add relnik/right-tool -g
```

Target a specific agent client when needed:

```sh
npx skills add relnik/right-tool -g -a antigravity
npx skills add relnik/right-tool -g -a claude-code
npx skills add relnik/right-tool -g -a cursor
npx skills add relnik/right-tool -g -a codex
npx skills add relnik/right-tool -g -a gemini-cli
```

To install scoped to a single workspace instead (for example, a polyglot monorepo that frequently spins up new services), omit `-g`:

```sh
npx skills add relnik/right-tool
```

### Manual Install (No `npx` Required)

Clone this repository and copy the folder as `right-tool/` into your coding agent's global skills directory:

```sh
git clone https://github.com/relnik/right-tool.git
```

| Agent Client | Global Skills Path (Recommended) | Project-Scoped Path |
|---|---|---|
| Google Antigravity | `~/.gemini/config/skills/right-tool/` | `.agents/skills/right-tool/` |
| Claude Code | `~/.claude/skills/right-tool/` | `.claude/skills/right-tool/` |
| Cursor | `~/.cursor/skills/right-tool/` | `.cursor/skills/right-tool/` or `.agents/skills/right-tool/` |
| Codex CLI | `~/.codex/skills/right-tool/` | `.agents/skills/right-tool/` |
| Gemini CLI | `~/.gemini/skills/right-tool/` | `.gemini/skills/right-tool/` or `.agents/skills/right-tool/` |
| Windsurf | `~/.codeium/windsurf/skills/right-tool/` | `.windsurf/skills/right-tool/` |

*Note: Skill discovery paths can change across client versions. If your agent does not detect `SKILL.md`, check your client's current skills directory documentation.*

### Quick Sanity Check

Open an empty directory in your coding agent and ask:

> Build a fast CLI tool to check broken links in a Markdown docs folder for CI and local dev.

Expected behavior: the agent creates **zero files**, runs **no init commands**, extracts the five constraints, proposes Go (or Rust) with concrete trade-offs, and waits for your selection.

## Repository Structure

```text
right-tool/
├── SKILL.md                           # Core workflow, hard stop rules, progressive disclosure router
├── references/
│   ├── decision-matrix.md             # Workload matrix, Anti-Overkill Web Rule, Red Flags
│   ├── handoff-templates.md           # Proportional Small / Medium / Large planning templates
│   └── languages/                     # 10 on-demand language guardrails (loaded 1 at a time)
│       ├── go.md
│       ├── rust.md
│       ├── ruby.md
│       ├── csharp.md
│       ├── java-kotlin.md
│       ├── php.md
│       ├── elixir.md
│       ├── c-cpp.md
│       ├── python.md
│       └── typescript.md
├── examples/                          # End-to-end worked walkthroughs
│   ├── 01-cli-tool.md
│   ├── 02-crud-web-app.md
│   └── 03-interactive-web.md
├── CONTRIBUTING.md                    # Guide for sharpening or adding language guardrails
├── README.md
└── LICENSE
```

## Worked Examples

Walkthroughs showing typical default behavior, the exact Step 3 proposal, and Step 4 guardrail enforcement:

- [examples/01-cli-tool.md](examples/01-cli-tool.md) — **Small scale:** Markdown link checker CLI where Go/Rust beat a default Node.js or Python script.
- [examples/02-crud-web-app.md](examples/02-crud-web-app.md) — **Medium scale:** 40-person internal equipment tracker applying the Anti-Overkill Web Rule (Rails/Laravel/.NET monolith over SPA + separate API).
- [examples/03-interactive-web.md](examples/03-interactive-web.md) — **Medium scale:** Visual node-graph editor proving when TypeScript genuinely is the right tool—and how `typescript.md` keeps it strict and lean.

## Scope & Limitations

- **Not anti-TypeScript or anti-Python:** Both stacks are first-class citizens in [references/decision-matrix.md](references/decision-matrix.md) and recommended directly when browser UI, edge JS, or ML/data ecosystems are the real constraint.
- **Requires a real local/container toolchain:** `right-tool` does not help in browser-sandboxed app builders locked exclusively to JavaScript/WebContainers.
- **Not a replacement for engineering judgment:** For high-stakes `Large` systems, stack choices and blueprints still require review by engineers who own production operations.
- **Reduces anti-patterns, does not eliminate defects:** Language guardrails catch recurring LLM mistakes and enforce compiler/test loops, but they do not replace automated tests, security audits, or code review.

## Contributing & License

Practitioners are welcome to challenge outdated idioms, catch command footguns, sharpen existing guardrails, or contribute new languages (such as Zig, Swift, Gleam, or OCaml). See [CONTRIBUTING.md](CONTRIBUTING.md) for guidelines and the guardrail template.

Released under the [MIT License](LICENSE).
