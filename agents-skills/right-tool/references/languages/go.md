# Go Guardrails

Use this guardrail after the user approves Go. Write direct, stdlib-first Go rather than porting TypeScript or Java enterprise layers.

## Sweet Spot

- Single-binary CLIs, DevOps tooling, and cross-compiled utilities distributed without an external runtime.
- High-throughput HTTP/gRPC APIs, reverse proxies, load balancers, and long-running network daemons.
- Concurrent I/O pipelines, queue workers, and infrastructure controllers needing predictable memory and fast startup.
- Small-to-large backend services where simple deployment and low operational overhead beat framework magic.

## Skip When

- The project depends on Python ML/data-science libraries (use Python) or complex browser DOM state (use TypeScript).
- Bare-metal embedded budgets, hard real-time zero-GC deadlines, or C-ABI kernel/DSP hot paths apply (use Rust or C/C++).
- Rapid batteries-included CRUD web UIs with built-in admin/ORM conventions are the main bottleneck (use Ruby/Rails or PHP/Laravel).

## Common AI Anti-Patterns

1. **Dump packages (`utils/`, `helpers/`, `common/`) -> Name packages by domain or capability.**
   Put cohesive types and functions into focused packages (`auth`, `store`, `render`). Grab-bag packages obscure ownership and invite circular imports.

2. **Forced TS/Java layering (`controllers/services/repositories`) on small apps -> Start flat and split on real boundaries.**
   Keep small CLIs or focused services in `main` or 2–3 packages; add layers only when multiple transports or storage backends genuinely exist.

3. **Using `panic` for expected errors or ignoring errors with `_` -> Return and wrap errors explicitly.**
   Check every returned `error` and wrap with context (`fmt.Errorf("load config %s: %w", path, err)`) so callers can inspect via `errors.Is` and `errors.As`. Reserve `panic` for unrecoverable programmer invariants.

4. **Defaulting to Gin, Fiber, or Echo for basic APIs -> Prefer stdlib `net/http` (Go 1.22+).**
   Go 1.22+ `http.ServeMux` supports method and path parameters (`mux.HandleFunc("GET /items/{id}", h)`) directly; add a third-party router only when concrete middleware or routing needs outgrow stdlib.

5. **Producer-side interfaces (`UserService` next to one `userServiceImpl`) -> Accept interfaces, return structs.**
   Return concrete types from constructors and define small 1–3 method interfaces in the consumer package only where mocking or multiple implementations are needed.

6. **Dropping `context.Context`, leaking goroutines, or sharing unsynchronized state -> Propagate `ctx`, bound lifetimes, and synchronize access.**
   Pass `ctx context.Context` as the first parameter for I/O and cancellation, own goroutine lifetimes with `sync.WaitGroup`, `errgroup.WithContext`, or shutdown channels, and guard shared maps/slices with `sync.Mutex` or channels.

7. **Reflection-heavy ORMs for straightforward SQL -> Prefer parameterized SQL and explicit scanning.**
   Use `database/sql` with `pgx` or `sqlc` for predictable queries and compile-time clarity instead of reflection-heavy ORMs that hide SQL and complicate query tuning.

## Idiomatic Layout & Minimal Tooling

```text
<project>/
├── go.mod
├── cmd/<app>/main.go      # Thin entrypoint: flag/env parsing, wiring, signal handling
├── internal/<domain>/     # Private application packages (unimportable externally)
└── internal/<domain>/*_test.go
```

- **Small CLIs or single-purpose tools:** Place `main.go` and sibling `.go` / `_test.go` files directly in the repo root; skip `cmd/` and `internal/` until multiple packages are justified.
- **Stdlib-first defaults:** `net/http`, `encoding/json`, `log/slog`, `flag`, `database/sql`, `testing`, `embed`. Add dependencies only for real gaps (e.g., `cobra` for multi-subcommand CLIs, `pgx` for PostgreSQL).
- **Zero-value design:** Design structs so their zero value is usable or provide a single explicit `New(...)` constructor with no global mutable singletons.

## Compiler & Verification Loop

Run these commands after edits and fix every error before finishing:

```sh
gofmt -w .
go vet ./...
go test -race ./...
go build ./...
```

- Write table-driven tests with `t.Run` subtests for edge cases, and run `golangci-lint run` when installed in the workspace environment.
- Keep `-race` enabled by default; fall back to `go test ./...` ONLY when CGO or a C compiler is unavailable in the host environment, and note that limitation explicitly. Never skip failing tests or silence `go vet` findings.
