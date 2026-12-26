# Decision Matrix

Use this rubric in Step 3 of `SKILL.md` to map extracted engineering constraints to 2–3 viable stacks. Do not pad proposals with weak alternatives, and do not reject TypeScript or Python when their actual strengths match the workload.

## Workload-to-Stack Matrix

| Archetype | Primary Fit | Strong Alternative | Why Not Default JS/Python |
|---|---|---|---|
| CLI tools, DevOps utilities & single-binary distribution | **Go** | **Rust** | Node/Python require runtime installation, venv/node_modules management, and slow cold start for short-lived invocations; Go/Rust ship one static binary. |
| High-throughput APIs, proxies & network services | **Go** | **Rust** or **C# (.NET)** | Node's single-threaded event loop stalls on CPU work and Python's GIL/memory-per-worker limits concurrency efficiency under high load. |
| Systems software, parsers, compilers, databases & WASM | **Rust** | **C/C++** | GC pauses, high memory overhead, and lack of deterministic resource control make JS/Python unsuitable for low-level systems workloads. |
| Hard real-time, embedded firmware, DSP, game engines & C-ABI kernels | **C/C++** | **Rust** | Managed runtimes and interpreters cannot meet deterministic timing, bare-metal memory budgets, or direct hardware/SDK integration. |
| Rapid CRUD web apps, SaaS MVPs & internal admin back-offices | **Ruby (Rails)** | **PHP (Laravel)** or **C# (.NET)** | JS/TS and micro-framework Python stacks (FastAPI/Flask) typically require assembling ORM, migrations, auth, queues, and frontend build pipelines separately; Rails/Laravel ship integrated defaults. |
| Content sites, e-commerce & low-cost / shared-hosting web apps | **PHP (Laravel / Symfony)** | **Ruby (Rails)** | Shared and commodity hosting run PHP natively with request isolation and minimal ops; Node/Python need persistent process managers and higher RAM. |
| Realtime messaging, presence, soft-realtime state & fault-tolerant concurrency | **Elixir (Phoenix / OTP)** | **Go** | Millions of lightweight isolated processes, supervision trees, and built-in PubSub avoid extra external broker and state-sync infrastructure needed in JS/Python. |
| Enterprise backends, Windows/.NET ecosystems & high-perf typed APIs | **C# (.NET)** | **Java / Kotlin** | Strong AOT/JIT throughput, mature typed DI/ORM tooling, and first-class Windows/Azure/desktop integration beat dynamically typed Python and fragmented JS backends. |
| Large-scale enterprise services, JVM streaming (Kafka/Flink) & Android backends | **Java / Kotlin** | **C# (.NET)** or **Go** | Mature JVM observability, virtual threads, strict static contracts, and native streaming library ecosystems outperform JS/Python in long-lived large orgs. |
| Cross-platform desktop apps with native OS/hardware access | **Rust (Tauri: Rust core + OS WebView; `egui`/`iced` for pure-Rust UI)** or **C# (Avalonia; WPF for Windows-only)** | **C++ (Qt)** | Electron bundles Chromium per app (150+ MB RAM idle); Python desktop packaging (PyInstaller) is brittle and produces bloated binaries. |
| ML/AI training, data science, numerical pipelines & quick glue scripts | **Python** | **Rust + Python** (hybrid) | Python is the primary fit here; forcing JS loses native bindings to PyTorch, NumPy, SciPy, CUDA, and data ecosystems. |
| Browser-first interactive apps, complex client editors & VS Code/browser extensions | **TypeScript** | **Go / Rust API + TypeScript UI** | TypeScript is the primary fit here; browsers execute JS/WASM directly and sharing validation/types across heavy client state avoids duplication. |

## Anti-Overkill Web Rule

Default to a **server-rendered monolith** (HTML over the wire with progressive enhancement such as HTMX, Turbo, LiveView, Livewire, or plain forms) before proposing a split SPA (React/Next.js/Vue) + JSON API architecture.

**Choose a server-rendered monolith when:**
- The UI is primarily CRUD forms, tables, dashboards, reports, settings, or content pages.
- One team or solo developer owns both backend and frontend.
- Fast initial page load and straightforward SEO matter without SSR hydration complexity.
- You want one repository, one build/deploy artifact, and one source of truth for validation and auth sessions.

**An SPA + API split is justified ONLY when at least one of these holds:**
- **Rich local state:** Collaborative canvas, spreadsheet, IDE, audio/video editor, complex drag-and-drop graph, or local-first offline sync.
- **High-frequency client interactivity:** Sub-100ms optimistic UI mutations across deeply nested client state that cannot tolerate round-trips.
- **Multi-client API from day one:** Native mobile apps, external partner integrations, or CLI clients actively consuming the same versioned API alongside the web UI.

If none of those apply, proposing Next.js + separate REST/GraphQL backend + Docker Compose for a standard CRUD app is architectural bloat.

## When TypeScript or Python IS the Right Tool

Avoiding automatic defaults does not mean avoiding good fits. Recommend TypeScript or Python directly when the constraints call for them:

### TypeScript Is the Right Tool When
- The product lives primarily in the browser and requires rich client-side state or real-time DOM manipulation.
- Building browser extensions, VS Code extensions, Figma plugins, or edge-JS runtimes (Cloudflare Workers, Deno Deploy).
- End-to-end shared types between a heavy TypeScript frontend and a thin BFF/API materially reduce contract drift.
- The user's team already operates exclusively in TypeScript and the workload is standard I/O-bound web logic without strict binary/memory constraints.

### Python Is the Right Tool When
- The core workload depends on ML/AI, data science, or scientific libraries (PyTorch, JAX, scikit-learn, NumPy, SciPy, pandas, Polars, Hugging Face).
- Building data/ETL pipelines, notebook-driven exploration, or LLM evaluation/orchestration workflows.
- Writing short-lived internal automation, DevOps glue, or one-off migration scripts where startup time and packaging do not matter.
- Wrapping existing C/C++/CUDA libraries where Python acts as the orchestration layer over native compute.

## Red Flags

Reject or explicitly challenge these combinations when they appear in your reasoning:

| Proposed Stack | Workload / Constraint | Concrete Failure Mode |
|---|---|---|
| Next.js + separate Express/FastAPI backend + Redis | 3-form internal CRUD tool or admin panel | Two codebases, CORS/auth token plumbing, hydration bugs, and 3x deployment overhead for static forms. |
| Python (or Node.js) | CLI distributed to end users who lack a dev environment | Broken PATHs, runtime version mismatches, multi-hundred-MB PyInstaller/pkg bundles, and sluggish startup. |
| Python (pure) | Sub-10ms tail-latency network proxy or high-fanout WebSocket broker | GIL contention, high memory per process, and unpredictable latency spikes under concurrent load. |
| Rust | 2-week CRUD SaaS MVP with rapidly changing product requirements | Borrow-checker friction and slower compile/iteration cycles delay domain discovery with little runtime benefit. |
| C/C++ | Internet-facing JSON API with no hardware or legacy C++ requirement | Memory safety exposure, manual dependency management, and slow feature delivery with no justifying constraint. |
| Electron / Node.js | Always-on background system daemon or lightweight tray utility | 150–300 MB idle RAM footprint for a task a 10 MB Go/Rust/C# binary handles cleanly. |
| Microservices + Kafka + Kubernetes | Single-team Small or Medium project | Distributed failure modes, network serialization overhead, and local dev friction before product-market fit. |
| PHP / Ruby (pure) | CPU-bound video transcoding, 3D rendering, or real-time simulation | Request-oriented interpreted runtimes bottleneck on tight numeric loops; delegate hot paths to Rust/C++/Go. |

## Language Guardrail Index

Load **only** the file matching the user-approved stack in Step 4:

| Stack | Guardrail File |
|---|---|
| Go | `references/languages/go.md` |
| Rust | `references/languages/rust.md` |
| Ruby | `references/languages/ruby.md` |
| C# (.NET) | `references/languages/csharp.md` |
| Java / Kotlin | `references/languages/java-kotlin.md` |
| PHP | `references/languages/php.md` |
| Elixir | `references/languages/elixir.md` |
| C / C++ | `references/languages/c-cpp.md` |
| Python | `references/languages/python.md` |
| TypeScript | `references/languages/typescript.md` |
