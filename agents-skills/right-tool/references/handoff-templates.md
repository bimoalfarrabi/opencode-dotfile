# Handoff Templates

Apply **ONLY** the section matching the project scale calibrated in Step 1 (`Small`, `Medium`, or `Large`). Fill every required field with concrete project details—no placeholder text, no inflated sections from a higher tier.

---

## Small

**Target length:** 1 page (concise project brief).
**Use for:** Single-purpose CLIs, utilities, scripts, focused workers, or single-unit micro-apps.

````markdown
# Project Brief: <Project Name>

## Goal & Non-Goals
- **Goal:** <1-2 sentences stating the exact problem solved and primary output.>
- **Non-Goals:**
  - <Explicitly excluded feature or scope boundary>
  - <Explicitly excluded operational complexity>

## Stack & Guardrails
- **Chosen Stack:** <Language + minimal libraries/framework>
- **Rationale:** <1-2 sentences tying the choice to extracted constraints>
- **Loaded Guardrail:** `references/languages/<lang>.md`

## Interface Contract
- **Inputs:** <CLI flags/args, stdin, config file, or HTTP endpoints>
- **Outputs:** <stdout/stderr format, exit codes, files written, or JSON/HTML response>
- **Error Handling:** <Expected failure modes and how errors surface to the caller>

## File Layout
```text
<project-root>/
├── <manifest file>
├── <entrypoint>
├── <core module(s)>
└── <test file(s)>
```

## Verification
- **Build / Run:** `<exact command>`
- **Test:** `<exact command>`
- **Acceptance Check:** <1 concrete end-to-end check proving the core behavior works>
````

---

## Medium

**Target length:** 2–4 pages (concise PRD + Data/API + Architecture + Implementation Plan).
**Use for:** Multi-feature web apps, internal tools, SaaS MVPs, or API services with persistence, auth, or background jobs.

```markdown
# Project Plan: <Project Name>

## 1. Concise PRD
- **Problem:** <Concrete user or operational problem>
- **Target Users:** <Primary user roles>
- **Core Workflows:**
  1. <Workflow 1: trigger -> action -> outcome>
  2. <Workflow 2: trigger -> action -> outcome>
  3. <Workflow 3: trigger -> action -> outcome>
- **Out of Scope (v1):**
  - <Deferred capability 1>
  - <Deferred capability 2>

## 2. Stack & Operational Footprint
- **Chosen Stack:** <Language, framework, database, queue/cache if required>
- **Web Architecture (if web app; omit for headless APIs/workers):** <Server-rendered monolith OR justified SPA+API per Anti-Overkill Web Rule>
- **Deployment Target:** <Single binary, container, PaaS, shared hosting, etc.>
- **Loaded Guardrail(s):** `references/languages/<lang>.md`

## 3. Data Model & Interface Contract
### Core Entities
| Entity | Key Fields | Relationships / Constraints |
|---|---|---|
| `<entity>` | `<id, columns, types>` | `<FKs, unique constraints, indexes>` |

### Endpoints / Commands
| Route / Command | Auth | Request / Input | Response / Side Effect |
|---|---|---|---|
| `<METHOD /path>` | `<public / session / token>` | `<payload or params>` | `<status, output, DB write>` |

## 4. Architecture Overview
- **Module Boundaries:** <How domain logic, persistence, and transport/UI are separated>
- **Sync vs. Async Work:** <What runs in-request vs. background jobs/cron>
- **Auth & Security Posture:** <Session/token model, input validation, secret handling>
- **Failure & Retry Behavior:** <Transaction boundaries, external call timeouts, idempotency>

## 5. Implementation Plan
1. **Milestone 1 — Skeleton & Persistence:** <Init project, schema/migrations, health/smoke check>
   - *Verify:* `<build + migration + test command>`
2. **Milestone 2 — Core Vertical Slice:** <End-to-end implementation of primary workflow + auth>
   - *Verify:* `<integration test command>`
3. **Milestone 3 — Remaining Workflows & Hardening:** <Secondary workflows, validation, error states, logging>
   - *Verify:* `<full test suite + lint/typecheck command>`
```

---

## Large

**Target length:** Comprehensive technical blueprint (Full PRD + System Architecture + DB Schema + Phased Plan).
**Use for:** Multi-service systems, high-throughput platforms, strict SLO/compliance workloads, or long-lived multi-team products.

```markdown
# System Blueprint: <Project Name>

## 1. Full PRD
- **Objective:** <Business or technical outcome and measurable success criteria>
- **Actors & Personas:** <Human roles, external systems, internal services>
- **Functional Requirements:**
  - **FR-1:** <Specific verifiable behavior>
  - **FR-2:** <Specific verifiable behavior>
- **Non-Functional Requirements:**
  - **Throughput & Latency:** <Target RPS, p95/p99 latency budgets>
  - **Availability & Durability:** <Uptime SLO, RPO/RTO targets>
  - **Security & Compliance:** <Authn/authz model, encryption, audit logging, regulatory scope>
- **Explicit Non-Goals:** <Clear boundaries preventing scope creep>

## 2. Stack & Hybrid Boundaries
### Per-Component Stack
| Component | Stack | Constraint Justification | Guardrail File |
|---|---|---|---|
| `<component>` | `<lang + framework>` | `<why this stack fits this boundary>` | `references/languages/<lang>.md` |

- **Inter-Service Protocol:** <HTTP/JSON, gRPC, message broker, or direct DB boundary + schema ownership>

## 3. System Architecture
- **Topology & Data Flow:** <Request path, write path, read path, async event/queue flow>
- **State & Caching:** <Primary stores, read replicas, cache invalidation strategy>
- **Failure Modes & Isolation:** <Timeouts, circuit breakers, backpressure, dead-letter queues, graceful degradation>
- **Observability:** <Structured logs, metrics/SLIs, distributed tracing, alert triggers>
- **Deployment & Rollback:** <CI/CD pipeline, blue-green/canary strategy, backward-compatible rollout rules>

## 4. Database & Storage Schema
### Logical Schema
| Table / Store | Primary Key | Key Columns & Types | Indexes & Access Patterns |
|---|---|---|---|
| `<table>` | `<PK>` | `<columns>` | `<composite/unique/partial indexes>` |

- **Consistency Model:** <ACID transactions, outbox pattern, eventual consistency boundaries>
- **Migration & Retention Policy:** <Expand-and-contract migrations, partitioning, archival/TTL>

## 5. API & Contract Specifications
- **External API:** <Versioning scheme, pagination, rate limiting, error envelope>
- **Internal Contracts / Events:** <Protobuf/OpenAPI/JSON Schema definitions, idempotency keys, ordering semantics>
- **Access Control:** <RBAC/ABAC boundaries, tenant isolation rules>

## 6. Phased Implementation Plan
### Phase 0: Foundation & Walking Skeleton
- **Scope:** Repo structure, CI/CD, observability baseline, initial migrations, minimal end-to-end request path.
- **Exit Criteria:** `<Automated build, lint, unit/smoke tests passing in CI>`

### Phase 1: Core Domain Slices
- **Scope:** <Primary business workflows implemented end-to-end with contract tests>
- **Exit Criteria:** `<Integration tests, auth boundary tests, schema migration dry-run>`

### Phase 2: Async Pipelines & Secondary Capabilities
- **Scope:** <Background workers, event consumers, reporting/admin, retry/DLQ handling>
- **Exit Criteria:** `<Failure-injection tests, idempotency verification>`

### Phase 3: Hardening, Load Testing & Rollout
- **Scope:** <Load/soak testing against NFR targets, security review, runbooks, phased production rollout>
- **Exit Criteria:** `<p95/p99 latency and error budgets met under target load; rollback verified>`
```
