# Example 02: Internal Equipment Tracker (Medium Scale — Anti-Overkill Web Rule)

Demonstrates the Anti-Overkill Web Rule from [decision-matrix.md](../references/decision-matrix.md): choosing a server-rendered monolith over a split SPA + REST API for standard CRUD workflows.

## Prompt

> Build an internal equipment checkout and asset inventory tracker for a 40-person office with login, approval status, and audit history.

## Typical Default Agent Behavior

*Typical unguided behavior (illustrative, not a benchmark):* An agent without stack guardrails frequently scaffolds a Next.js or Vite React frontend plus a separate Express or FastAPI backend, JWT refresh plumbing, CORS middleware, a client state manager, and Docker Compose—creating two build pipelines and duplicated validation schemas for a 40-user internal form-and-table tool.

## With `right-tool` (Steps 1–3 Proposal)

Per [SKILL.md](../SKILL.md), the agent creates **zero files**, extracts constraints, applies the Anti-Overkill Web Rule in [decision-matrix.md](../references/decision-matrix.md), and stops with this proposal:

---

**Calibrated Scale:** Medium — Multi-workflow internal web app with authentication, relational state, approvals, and audit logging.

**Extracted Constraints:**
- Deployment & distribution: Single internal web deployment (container or small VM) for ~40 office users.
- Concurrency & latency: Low request volume; standard sub-200ms database-backed page loads.
- Workload shape: I/O-bound relational CRUD, status transitions, and append-only audit records.
- UI interactivity: Standard forms, filterable inventory tables, and approval buttons—no offline canvas or complex client state (triggers the Anti-Overkill Web Rule favoring a server-rendered monolith).
- Ecosystem & hardware: No specialized hardware or ML dependencies stated; team preference unknown.

**Recommended Stacks:**
1. **Ruby on Rails (Server-Rendered ERB + Hotwire/Turbo + PostgreSQL or SQLite)** (Recommended)
   - **Fit:** Ships migrations, ORM, built-in authentication generator (Rails 8+), form handling, and progressive interactivity (Turbo Frames/Streams) in one cohesive monolith with minimal boilerplate.
   - **Trade-off:** Higher memory footprint per worker than compiled backends and requires familiarity with Rails conventions.
2. **PHP (Laravel + Blade/Livewire + PostgreSQL/MySQL)**
   - **Fit:** Integrated Eloquent ORM, Policies for role-based approval checks, Form Requests, and Livewire interactivity with straightforward VPS or container deployment.
   - **Trade-off:** Requires discipline to stay within Eloquent/Livewire conventions and avoid pulling in redundant JS build pipelines.
3. **C# (.NET Razor Pages + EF Core + PostgreSQL/SQL Server)**
   - **Fit:** Strong compile-time typing, mature auth/identity integration, and a clean fit if the office already runs on Windows, Microsoft Entra ID, or Azure.
   - **Trade-off:** Slightly more initial type/view-model ceremony than Rails or Laravel for a small internal CRUD app.

Which stack would you like to use? (Or specify another language/framework.)

---

*(Hard stop: the agent ends its turn and waits for the user's choice.)*

## After User Picks Ruby on Rails (Step 4 Execution Summary)

Once the user replies `"Rails"`, Step 4 loads **only** [references/languages/ruby.md](../references/languages/ruby.md) and applies **only** the `Medium` section of [references/handoff-templates.md](../references/handoff-templates.md).

### Handoff & Architectural Decisions

- **Proportional Planning:** Presents a concise Medium Project Plan in the response covering the 4 core workflows (asset catalog, checkout request, manager approval/return, audit log), 4 relational entities (`users`, `assets`, `checkouts`, `audit_events`), server-rendered monolith routes, and 3 incremental milestones.
- **Anti-Patterns Avoided (from `ruby.md`):**
  - Uses ERB + Hotwire/Turbo instead of splitting into a React SPA + JSON API.
  - Uses Rails 8 built-in authentication (`bin/rails generate authentication`) and ActiveRecord directly—no hand-rolled JWTs and no JS/Java-style `AssetRepository` or DTO wrappers.
  - Eager-loads associations (`Checkout.includes(:asset, :user)`) on inventory/history tables to prevent N+1 queries.
  - Keeps controllers thin and extracts a focused PORO (`Checkouts::Approve`) to update checkout status and write the `audit_events` record inside one database transaction.

### Verification Loop Run Before Finishing

```sh
bundle exec rubocop        # when configured in Gemfile
bin/rails db:migrate:status
bin/rails test
```
