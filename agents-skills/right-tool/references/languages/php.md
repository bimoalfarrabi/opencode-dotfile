# PHP Guardrails

Use this guardrail after the user approves PHP. Write modern, strictly typed PHP 8.2+ rather than legacy untyped PHP or Java/JS-style boilerplate.

## Sweet Spot

- Content sites, e-commerce platforms, SaaS MVPs, and agency or CRUD web applications (Laravel, Symfony).
- Server-rendered interactive web apps using Blade + Livewire (or Inertia) without maintaining a separate SPA + API codebase.
- Cost-effective deployments on commodity VPS, serverless PHP (Bref), or shared hosting where request-isolated execution keeps ops simple.

## Skip When

- Long-lived high-fanout WebSockets, stateful in-memory game/chat servers, or sub-10ms network proxies (use Elixir, Go, or Rust).
- CPU-bound media encoding, numerical simulation, or embedded/desktop native apps (use Rust, C/C++, or C#).
- Standalone single-binary CLIs distributed to end users without a PHP runtime (use Go or Rust).

## Common AI Anti-Patterns

1. **Legacy untyped PHP -> Use modern PHP 8.2+ strict types and language features.**
   Start PHP files with `declare(strict_types=1);` and use typed properties, constructor property promotion, `readonly` classes/properties, backed `enum`s, and `match` expressions instead of untyped arrays and `switch` chains.

2. **String-interpolated SQL or raw unescaped output -> Parameterize every query and escape output at the view boundary.**
   Never concatenate untrusted input into SQL; use PDO prepared statements, Eloquent query bindings, or Doctrine DQL parameters. Escape HTML via Blade `{{ }}` or `htmlspecialchars(..., ENT_QUOTES | ENT_SUBSTITUTE, 'UTF-8')`.

3. **Splitting Laravel into a React/Next.js SPA + JSON API by default -> Use Blade + Livewire or Inertia first.**
   Keep routing, session auth, and validation in one monolith; introduce a standalone SPA only when the Anti-Overkill Web Rule in `references/decision-matrix.md` justifies rich client-side state.

4. **Hidden Eloquent/Doctrine N+1 queries -> Eager-load relationships explicitly.**
   Use `with()` / `load()` in Eloquent (or explicit `JOIN FETCH` in Doctrine) before looping over relations, and enable `Model::preventLazyLoading(!app()->isProduction())` during development and tests.

5. **Pointless Java/JS `ServiceInterface` + `RepositoryInterface` wrappers -> Keep controllers thin with idiomatic framework primitives.**
   Use Laravel Form Requests for validation, Policies for authorization, and focused single-purpose Action classes (`app/Actions/`) only when multi-step workflows outgrow a controller.

6. **Mixed HTML/SQL/business logic in root `.php` files or global state (`extract()`, superglobals) -> Isolate entrypoints and use Composer PSR-4 autoloading.**
   Keep `public/index.php` as the sole web-exposed entrypoint, read request data through typed Request objects, and organize domain code under `src/` (or `app/`) mapped in `composer.json`.

7. **Silent error suppression (`@`) or broad `catch (Throwable $e) {}` -> Handle failures explicitly and log structured context.**
   Never suppress warnings with `@`; let unexpected exceptions surface to the framework exception handler and catch only recoverable error types.

## Idiomatic Layout & Minimal Tooling

**Laravel app:** `app/{Http/Controllers,Http/Requests,Models,Actions,Policies}/`, `routes/`, `database/migrations/`, `resources/views/`, `tests/`.

**Plain PHP / Composer library or micro-app:**
```text
<project>/
├── composer.json          # PSR-4 autoloading ("App\\": "src/")
├── public/index.php       # Sole web-exposed entrypoint (if web app)
├── src/                   # Strictly typed PSR-4 classes
└── tests/                 # PHPUnit or Pest tests
```

- **Minimal tooling:** Composer PSR-4 + stdlib PDO for small apps; standard Laravel/Symfony defaults (queues, scheduler, cache) before adding extra brokers or external JS build stacks.

## Compiler & Verification Loop

Run portable syntax checks, tests, and configured static analysis before finishing:

```sh
find . -path ./vendor -prune -o -path ./node_modules -prune -o -name '*.php' -exec php -l {} \;
./vendor/bin/phpunit       # or: ./vendor/bin/pest (or php artisan test)
```

- When configured in `composer.json`, also run `./vendor/bin/phpstan analyse` (or Psalm) and `./vendor/bin/pint --test` (or `php-cs-fixer`).
- Verify database migrations cleanly against the test database (`php artisan migrate:fresh --env=testing` or Laravel's `RefreshDatabase` trait—never run `migrate:fresh` against a local dev database).
