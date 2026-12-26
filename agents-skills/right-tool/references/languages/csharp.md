# C# (.NET) Guardrails

Use this guardrail after the user approves C# / .NET. Write modern SDK-style .NET 8+ code instead of legacy `.NET Framework` ceremony or redundant enterprise abstraction layers.

## Sweet Spot

- High-throughput strongly typed web APIs, enterprise backends, background workers, and cloud/Azure services.
- Windows-native tooling, cross-platform desktop apps (Avalonia; WPF for Windows-only), and Unity/game tooling.
- Server-rendered web apps (Razor Pages, Blazor SSR) and structured monoliths needing strong IDE, debugger, and profiling support.

## Skip When

- Tiny zero-dependency single-file shell glue scripts (use Python or Go) or bare-metal embedded targets (use C/C++ or Rust).
- Browser-first rich client UIs dominated by the JavaScript/TypeScript DOM ecosystem (use TypeScript).
- Python-native ML/AI training and notebook workflows (use Python).

## Common AI Anti-Patterns

1. **Legacy `.NET Framework` config or `Startup.cs` ceremony -> Use SDK-style `.csproj` (.NET 8+) and minimal `Program.cs`.**
   Configure DI, middleware, and Minimal API endpoints directly in top-level `Program.cs` using `WebApplication.CreateBuilder(args)`. Never generate `packages.config` or `Web.config` boilerplate.

2. **Wrapping EF Core `DbContext` in generic `IRepository<T>` + `IUnitOfWork` -> Use `DbContext` directly (or focused vertical handlers).**
   `DbContext` already implements unit of work and `DbSet<T>` is a repository. Generic wrappers hide `IQueryable` projections, block `.AsNoTracking()` read optimizations, and add dead boilerplate.

3. **Sync-over-async blocking (`.Result`, `.Wait()`, `.GetAwaiter().GetResult()`) -> Stay `async`/`await` all the way down.**
   Blocking on tasks causes thread-pool starvation and deadlocks under load; keep HTTP handlers, background workers, and I/O calls asynchronous end-to-end.

4. **Dropping `CancellationToken` in async APIs -> Accept and forward `CancellationToken ct = default`.**
   Propagate tokens from endpoints and hosted services into EF Core (`ToListAsync(ct)`), `HttpClient`, and stream calls so cancelled requests release database and socket resources immediately.

5. **Mutable DTO classes and disabled nullability -> Enable `<Nullable>enable</Nullable>` and use `record` types.**
   Model immutable requests, responses, and value objects with `public sealed record ...` or `readonly record struct`. Fix nullable compiler warnings (`CS86xx`) rather than suppressing them with `!`.

6. **Adding MediatR, AutoMapper, and 5-project Clean Architecture splits to small apps -> Start with one project and vertical slices.**
   Use Minimal APIs (or focused controllers) and explicit static mapping methods; split assemblies or add mediator libraries only when team and domain boundaries justify them.

7. **Leaking unmanaged resources or `new HttpClient()` per request -> Use `using`/`await using` and `IHttpClientFactory`.**
   Dispose streams, DB connections, and `HttpResponseMessage` deterministically, reuse pooled HTTP handlers via `IHttpClientFactory`, and avoid catching bare `Exception` for normal validation flow.

## Idiomatic Layout & Minimal Tooling

```text
<Solution>/
├── <App>.sln
├── src/<App>/
│   ├── <App>.csproj       # SDK-style: <TargetFramework>net8.0</TargetFramework> (or current .NET LTS), <Nullable>enable</Nullable>
│   ├── Program.cs         # Composition root, DI registration, endpoint mapping
│   └── Features/          # Vertical slices (endpoints, handlers, models)
└── tests/<App>.Tests/     # xUnit (or NUnit/MSTest) unit & WebApplicationFactory tests
```

- **Small CLIs or utilities:** Skip the `src/` + `.sln` multi-folder wrapper; place `<App>.csproj` and `Program.cs` cleanly at the root with one test project if needed.
- **Built-in defaults first:** `Microsoft.Extensions.DependencyInjection`, `ILogger<T>`, `System.Text.Json`, Minimal APIs, `IHttpClientFactory`, and EF Core or Dapper before adding third-party frameworks.

## Compiler & Verification Loop

Run these commands after edits and fix every compilation error and nullable warning before finishing:

```sh
dotnet build
dotnet test --no-build
dotnet format --verify-no-changes
```

- If `dotnet format --verify-no-changes` reports diffs, run `dotnet format` to auto-fix formatting and re-run the verification commands.
- Treat nullable reference warnings (`CS86xx`) as defects to resolve, not warnings to suppress.
