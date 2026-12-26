# Rust Guardrails

Use this guardrail after the user approves Rust. Model ownership, lifetimes, and failure modes directly in the type system rather than porting garbage-collected OOP patterns.

## Sweet Spot

- Memory-safe systems software, parsers, compilers, databases, network proxies, and high-speed single-binary CLIs.
- CPU/memory-bound engines, WebAssembly modules, and native extensions behind Python or JavaScript hosts.
- Cross-platform desktop cores (Tauri pairing Rust with OS WebView, or `egui`/`iced` for pure-Rust UI) and reliable daemons with strict memory budgets.
- Concurrent services where predictable tail latency without GC pauses is a hard requirement.

## Skip When

- Building a short-lived CRUD SaaS MVP with rapidly shifting requirements where borrow-checker ceremony slows domain discovery (use Ruby/Rails, PHP/Laravel, Go, or C#).
- The core work is ML/data-science experimentation (use Python) or heavy browser DOM state (use TypeScript).
- Target hardware mandates proprietary C/C++ SDKs without viable Rust target support (use C/C++).

## Common AI Anti-Patterns

1. **Spamming `.unwrap()` and `.expect()` in production paths -> Propagate errors with `?` and handle `Option`/`Result` explicitly.**
   Use `?`, `match`, `ok_or_else`, or fallback combinators in production code. Reserve bare `.unwrap()` for tests; in production code, use `.expect("concise invariant reason")` only when an invariant is statically proven by construction.

2. **Fighting the borrow checker by spamming `.clone()` or `Arc<Mutex<T>>` everywhere -> Redesign ownership boundaries.**
   Borrow by reference, split structs along independent borrow fields, or pass ownership through channels (`std::sync::mpsc` / `tokio::sync::mpsc`) instead of wrapping every value in shared locks.

3. **Taking owned parameters (`String`, `Vec<T>`, `PathBuf`) -> Accept borrowed slices (`&str`, `&[T]`, `&Path`).**
   Take owned types in function signatures only when the function stores, consumes, or moves ownership; borrowed slices avoid forced caller allocations.

4. **Deep OOP trait hierarchies and premature `Box<dyn Trait>` -> Prefer enums, composition, and static dispatch.**
   Model closed sets of variants with `enum` and exhaustive `match`; reach for trait objects only when open runtime polymorphism is genuinely needed.

5. **Ad-hoc `Box<dyn Error>` or string errors across crates -> Use `thiserror` for libraries and `anyhow` for binaries/apps.**
   Libraries expose typed error enums (`#[derive(thiserror::Error)]`) that callers can match; applications attach context (`.context(...)`) and report errors cleanly at `main`.

6. **Pulling `tokio` into synchronous CLIs or small utilities -> Stay synchronous with `std` until async I/O concurrency is required.**
   Async colors function signatures and slows compile times; sequential `std::io` or OS threads (`std::thread::scope`) are simpler for CLIs and CPU-bound tools.

7. **Stringly-typed structs and unchecked state transitions -> Parse inputs once at the boundary into validated types.**
   Encode invariants in newtypes, enums, and builders so invalid states fail at parse time rather than deep inside business logic.

## Idiomatic Layout & Minimal Tooling

```text
<project>/
├── Cargo.toml
├── src/
│   ├── main.rs            # Thin entrypoint: CLI parse, wiring, top-level error exit
│   ├── lib.rs             # Core API exposed for unit and integration tests
│   └── <module>.rs        # Domain modules (avoid generic utils.rs)
└── tests/                 # Black-box integration tests
```

- **Minimal crate defaults:** `clap` (derive) for CLIs, `serde` + `serde_json` for serialization, `thiserror` (libs) / `anyhow` (apps), `tracing` for structured logs, and `axum` + `tokio` only for concurrent network services.
- Keep `Small` projects as a single crate; introduce Cargo `[workspace]` splits only for multi-crate `Medium` or `Large` systems.

## Compiler & Verification Loop

Run these commands after edits and resolve all compiler and lint warnings before finishing:

```sh
cargo fmt --check
cargo clippy --all-targets -- -D warnings
cargo test
cargo build
```

- Run `cargo fmt` when formatting fails, then re-run `cargo clippy --all-targets -- -D warnings` and `cargo test`.
- Never silence Clippy with broad `#[allow(...)]` attributes unless a concrete reason is documented inline.
