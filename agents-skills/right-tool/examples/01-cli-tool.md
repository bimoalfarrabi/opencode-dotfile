# Example 01: Markdown Link Checker CLI (Small Scale)

Demonstrates how `right-tool` prevents a default Node.js or Python script when single-binary distribution and concurrent I/O clearly favor Go or Rust.

## Prompt

> Build a fast CLI tool to scan a Markdown docs folder and report broken internal and external links in CI and on developer machines.

## Typical Default Agent Behavior

*Typical unguided behavior (illustrative, not a benchmark):* An agent without stack guardrails commonly runs `npm init -y` immediately, installs TypeScript, `tsx`, `axios`, `glob`, and `commander`, or writes a Python script requiring `requests` and a virtual environment. Every developer machine and CI runner now needs a matching runtime version and dependency install step just to lint Markdown links.

## With `right-tool` (Steps 1–3 Proposal)

Per [SKILL.md](../SKILL.md), the agent creates **zero files**, runs **no init commands**, extracts constraints, consults [decision-matrix.md](../references/decision-matrix.md), and stops with this proposal:

---

**Calibrated Scale:** Small — Single-purpose CLI utility with no persistence and one distribution artifact.

**Extracted Constraints:**
- Deployment & distribution: Single portable executable for developer machines (macOS/Linux/Windows) and CI runners without runtime setup.
- Concurrency & latency: Concurrent outbound HTTP `HEAD`/`GET` checks across dozens to hundreds of links with per-request timeouts; fast CLI startup.
- Workload shape: I/O-bound filesystem walking and HTTP checks with light Markdown link parsing.
- UI interactivity: Headless CLI (flags, stdout/stderr summary, non-zero exit code on broken links).
- Ecosystem & hardware: None specified; standard POSIX/Windows filesystem and TLS HTTP client needed.

**Recommended Stacks:**
1. **Go (stdlib `net/http`, `flag`, `io/fs`)** (Recommended)
   - **Fit:** Cross-compiles to a single static binary with zero runtime dependencies, handles bounded concurrent HTTP checks cleanly with goroutines and `context.Context`, and requires almost no third-party dependencies.
   - **Trade-off:** Larger binary size (~6–10 MB) than C, and Markdown edge cases require either a small parser dependency (`goldmark`) or scoped link-extraction rules.
2. **Rust (`clap`, `reqwest` or `ureq`, `pulldown-cmark`)**
   - **Fit:** Produces a compact static binary with fast Markdown parsing (`pulldown-cmark`) and strict compile-time error handling.
   - **Trade-off:** Slower compile cycles and heavier dependency tree (`reqwest`/`tokio` if async) for an I/O-bound tool where Go's stdlib already covers HTTP concurrency.

Which stack would you like to use? (Or specify another language/framework.)

---

*(Hard stop: the agent ends its turn and waits for the user's choice.)*

## After User Picks Go (Step 4 Execution Summary)

Once the user replies `"Go"`, Step 4 loads **only** [references/languages/go.md](../references/languages/go.md) and applies **only** the `Small` section of [references/handoff-templates.md](../references/handoff-templates.md).

### Handoff & Architectural Decisions

- **Proportional Planning:** Outputs a concise 1-page Project Brief in the response (no repo doc bloat) covering flags (`--dir`, `--timeout`, `--concurrency`, `--skip-external`), exit codes (`0` clean, `1` broken links, `2` usage/IO error), and a flat root layout:
  ```text
  mdlinkcheck/
  ├── go.mod
  ├── main.go
  ├── scanner.go
  ├── checker.go
  └── checker_test.go
  ```
- **Anti-Patterns Avoided (from `go.md`):**
  - Starts flat at the repo root—no `utils/` package and no forced `controllers/services/repositories` folders.
  - Uses stdlib `net/http` with explicit `http.Client{Timeout: ...}` and `flag` instead of heavy CLI/HTTP frameworks.
  - Propagates `context.Context` and bounds worker concurrency with a semaphore / `sync.WaitGroup` so goroutines cannot leak on cancellation.
  - Wraps errors explicitly with `fmt.Errorf("scan %s: %w", path, err)` and adds table-driven tests (`t.Run`) against `httptest.NewServer`.

### Verification Loop Run Before Finishing

```sh
gofmt -w .
go vet ./...
go test -race ./...
go build ./...
```
