# Ruby Guardrails

Use this guardrail after the user approves Ruby. Lean into Rails conventions and concise Ruby object design rather than layering Java or TypeScript boilerplate onto the codebase.

## Sweet Spot

- Rapid CRUD web applications, SaaS MVPs, marketplaces, and internal admin back-offices (Rails).
- Server-rendered interactive web UIs using Hotwire (Turbo + Stimulus) without splitting into a separate SPA repository.
- Developer scripts, build/release automation, and readable DSL-driven CLI gems.

## Skip When

- Sub-10ms tail-latency network proxies, CPU-bound media/numeric processing, or tight memory budgets (use Go, Rust, or C/C++).
- Distributing a standalone single-binary CLI to end users without a Ruby runtime (use Go or Rust).
- ML/AI model training and numerical data pipelines (use Python).

## Common AI Anti-Patterns

1. **Bolting JS/Java DTO, Repository, and Factory layers onto Rails -> Embrace Rails conventions.**
   Use ActiveRecord models, strong parameters, migrations, and RESTful controllers directly; avoid abstracting ActiveRecord behind redundant repository wrappers.

2. **Defaulting to a React/Next.js SPA + Rails JSON API -> Use server-rendered ERB + Hotwire/Turbo first.**
   Use Turbo Frames and Turbo Streams for dynamic updates; introduce a separate SPA only when the Anti-Overkill Web Rule in `references/decision-matrix.md` justifies rich client-side state.

3. **Hidden N+1 queries inside views and loops -> Eager-load associations explicitly.**
   Use `includes`, `preload`, or `eager_load` when iterating over associated records, avoid querying inside partials, and assert query budgets on hot endpoints.

4. **Reinventing auth, queues, mailers, or caching -> Use built-in framework primitives.**
   Use Rails 8 built-in authentication (`bin/rails generate authentication`) or Devise, Active Job (Solid Queue or Sidekiq), Action Mailer, and `Rails.cache` (Solid Cache) instead of custom infrastructure.

5. **Fat controllers or sprawling God models -> Keep controllers thin and extract focused POROs.**
   Controllers handle params, authorization, and HTTP responses; models own persistence and domain invariants. Extract plain Ruby objects (`app/services/` or domain namespaces) or narrow concerns when multi-model workflows outgrow a single model.

6. **Bare `rescue Exception` or monkey-patching core classes -> Rescue `StandardError` and scope extensions cleanly.**
   Rescuing `Exception` traps `Interrupt` and signal handlers; rescue specific error subclasses. Avoid patching `String`, `Array`, or `Hash` globally; use explicit helper modules or refinements.

7. **Pulling Rails for tiny scripts or CLI tools -> Use plain Ruby + Bundler for non-web tasks.**
   A standalone script or CLI gem needs only `Gemfile`, `bin/`, and `lib/` with `# frozen_string_literal: true` and Ruby stdlib (`optparse`, `json`, `net/http`, `fileutils`, `csv`).

## Idiomatic Layout & Minimal Tooling

**Rails web app:**
```text
<app>/
├── Gemfile
├── app/{controllers,models,views,jobs,services}/
├── config/routes.rb
├── db/{migrate/,schema.rb}
└── test/                  # Minitest (Rails default) or spec/ (RSpec)
```

**Plain Ruby script / gem:**
```text
<tool>/
├── Gemfile
├── bin/<tool>             # Executable entrypoint
├── lib/<tool>.rb          # Core classes and modules
└── test/                  # Minitest or spec/ (RSpec)
```

- **Minimal tooling:** Start with default Rails components (SQLite/PostgreSQL, Hotwire, Solid Queue/Cache) before adding Redis, Elasticsearch, or custom JS build chains.

## Compiler & Verification Loop

Run the commands matching the project type and fix all failures before finishing:

```sh
# Rails application
bundle exec rubocop        # when configured in Gemfile
bin/rails db:migrate:status
bin/rails test             # or: bundle exec rspec

# Plain Ruby script / gem
find lib -name '*.rb' -exec ruby -c {} +
bundle exec rubocop        # when configured in Gemfile
bundle exec rake test      # or: bundle exec rspec
```

- Run `bundle exec rubocop` whenever RuboCop is configured in the `Gemfile` without disabling rules globally; skip it on minimal standalone scripts without RuboCop, and verify migrations apply cleanly on a fresh test database.
