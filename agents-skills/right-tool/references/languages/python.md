# Python Guardrails

Use this guardrail after the user approves Python. Write modern, typed Python 3.11+ with reproducible project metadata rather than unpinned scripts or over-engineered service stacks.

## Sweet Spot

- ML/AI training, inference, LLM evaluation/orchestration, and scientific or numerical pipelines (PyTorch, NumPy, SciPy, pandas, Polars).
- Data/ETL workflows, notebook-backed research, and orchestration over native C/C++/CUDA libraries.
- Internal automation, DevOps glue scripts, and typed backend APIs (FastAPI) or batteries-included CRUD apps (Django) where Python's ecosystem is a direct advantage.

## Skip When

- Distributing standalone single-binary CLIs to end users without a Python environment (use Go or Rust).
- Sub-10ms tail-latency proxies, high-fanout WebSocket brokers, or tight-memory concurrent daemons (use Go, Rust, or Elixir).
- Browser-first interactive web UIs (use TypeScript) or bare-metal/hard real-time systems (use C/C++ or Rust).

## Common AI Anti-Patterns

1. **Messy unpinned `requirements.txt` and global `pip install` -> Use `pyproject.toml` with `uv` (or stdlib `venv`).**
   Declare project metadata, Python version (`>=3.11`), and dependencies in `pyproject.toml`; isolate environments via `uv sync` / `uv run` or `python -m venv .venv`.

2. **Untyped nested `dict[str, Any]` passed across modules -> Add type annotations and structured models at boundaries.**
   Annotate function signatures using modern built-in generics (`list[str]`, `X | None`), use `dataclasses` (with `slots=True` / `frozen=True` where fitting) for internal domain data, and validate untrusted I/O with Pydantic at boundaries.

3. **Mutable default arguments (`def f(items=[])`) and bare `except:` -> Use `None` sentinels and catch specific exceptions.**
   Default mutable parameters to `None` (`items: list[str] | None = None`) and instantiate inside the function. Never catch bare `except:` (which traps `KeyboardInterrupt`/`SystemExit`); catch concrete exception types.

4. **Legacy `os.path` string math and manual `open()`/`close()` -> Use `pathlib.Path` and `with` context managers.**
   Compose filesystem paths with `Path` operators, always specify `encoding="utf-8"` for text I/O, and manage files, locks, and HTTP/DB sessions with `with` / `async with`.

5. **Pulling FastAPI + Celery + Redis for small scripts, CLIs, or cron tasks -> Match tooling to scope.**
   Use stdlib (`argparse`, `json`, `sqlite3`, `logging`, `csv`) or `typer`/`click` + `httpx` for CLIs and utilities; use Django for batteries-included CRUD monoliths and FastAPI when typed async HTTP APIs are actually needed.

6. **Blocking CPU or sync I/O inside `async def` handlers -> Keep simple scripts synchronous, and isolate blocking calls in async apps.**
   Do not introduce `asyncio` unless concurrent I/O justifies it; inside async services, use async drivers or offload blocking calls with `asyncio.to_thread` / worker processes.

7. **Global mutable module state and `print()` debugging -> Pass config explicitly and use `logging`.**
   Avoid import-time side effects and hidden singletons; construct clients/config in an explicit entrypoint and emit structured messages via `logging.getLogger(__name__)`.

## Idiomatic Layout & Minimal Tooling

```text
<project>/
├── pyproject.toml         # Dependencies, tool config (ruff, pytest, mypy/pyright)
├── src/<package>/         # Installable package code (or flat module for tiny scripts)
│   ├── __init__.py
│   └── cli.py / app.py    # Thin entrypoint
└── tests/                 # pytest test suite
```

- **Minimal tooling:** Python 3.11+ stdlib first (`pathlib`, `dataclasses`, `tomllib`, `sqlite3`, `argparse`, `logging`), `uv` for dependency/environment management, and `pytest` for tests.
- **Scale fit:** Use `src/<package>/` for installable apps and libraries to avoid accidental import shadowing; for single-file utilities, a flat script with PEP 723 inline metadata (`uv run`) or a single module + `pyproject.toml` is sufficient.

## Compiler & Verification Loop

Run tests and configured linters/type-checkers before finishing:

```sh
pytest                     # or: uv run pytest (or python -m unittest)

# When configured in pyproject.toml (prefix with `uv run` when using uv):
ruff check .
ruff format --check .
mypy .                     # or: mypy src (when using src/ layout) / pyright
```

- Run `ruff format .` if formatting fails, then re-run checks.
- Never silence type or lint failures with blanket `# type: ignore` or `# noqa` comments without a specific error code and short reason.
