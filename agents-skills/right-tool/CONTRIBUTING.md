# Contributing to `right-tool`

`right-tool` is a pure Markdown Agent Skill repository. Contributions focus on making stack selection sharper and language guardrails more accurate for real-world coding agents.

## Two Ways to Contribute

### 1. Roast or Refine an Existing Guardrail

Senior practitioners in any of the 10 supported ecosystems are encouraged to open issues or PRs against `references/languages/*.md`:

- **Flag outdated idioms:** Legacy framework APIs, deprecated stdlib patterns, or superseded toolchain commands.
- **Catch command footguns:** Verification commands that break across POSIX shells, OSes, language versions, or minimal setups lacking optional linters.
- **Add missing LLM anti-patterns:** Concrete mistakes you repeatedly see AI coding agents make in your language—and the exact idiomatic rule that prevents them.
- **Tighten the decision matrix:** Sharpen workload trade-offs or add concrete mismatch examples in [references/decision-matrix.md](references/decision-matrix.md).

### 2. Add a New Language Guardrail

Want to add support for another language (e.g., Zig, Swift, Gleam, OCaml, Scala, Haskell, or Dart/Flutter)? Follow this checklist:

1. **Create `references/languages/<lang>.md`** (lowercase hyphenated filename, **65–100 lines** target) using the exact 5-section structure below.
2. **Register the file in [SKILL.md](SKILL.md)** under Step 4's guardrail list (keeping `SKILL.md` within 120–180 lines).
3. **Update [references/decision-matrix.md](references/decision-matrix.md):** Add the language to relevant Workload-to-Stack Matrix row(s) (or add an archetype where it is a clear primary/alternative fit) and add it to the Language Guardrail Index.
4. **Update [README.md](README.md):** Add one row to the Supported Language Guardrails table and update the Repository Structure tree.

#### Required 5-Section Guardrail Template

````markdown
# <Language> Guardrails

Use this guardrail after the user approves <Language>. <1 concise sentence setting the idiomatic posture.>

## Sweet Spot

- <3–4 concrete workloads where this language wins decisively.>

## Skip When

- <3 concrete constraints where another language fits better (name the better fit).>

## Common AI Anti-Patterns

1. **<Specific LLM mistake> -> <Concrete idiomatic rule>.**
   <1–2 lines explaining the exact behavioral rule or replacement idiom.>
... (6–7 total items)

## Idiomatic Layout & Minimal Tooling

```text
<compact community-standard directory tree>
```

- **Minimal tooling:** <stdlib-first defaults and when to add third-party packages.>

## Compiler & Verification Loop

```sh
<exact build, format, lint, and test commands>
```

- <Notes on optional linters (only when configured) and cross-platform/version caveats.>
````

## Writing Strong Anti-Pattern Entries

- **Name the exact mistake:** Target recurring LLM habits (e.g., porting TS/Java layering, unsafe shortcuts, outdated APIs), not subjective style debates.
- **State the concrete replacement:** Pair every anti-pattern with the exact stdlib API, language construct, or layout pattern the agent should write instead.
- **Keep density high:** Aim for 6–7 high-impact entries (1–2 lines of rationale each) rather than an exhaustive style guide.
- **Avoid command footguns:** Test verification commands across shells/versions and clearly mark optional third-party tools as "when configured".

## Quality & Anti-Slop PR Checklist

Every PR must satisfy all of the following before merging:

- [ ] **Pure Markdown only:** Do not add `package.json`, Node/Python scripts, build pipelines, or runtime code.
- [ ] **Concrete behavioral rules only:** Every sentence in `SKILL.md` and `references/` must directly shape what an agent does or avoids. Cut generic advice ("write clean, maintainable code").
- [ ] **Zero marketing hype or overclaims:** No promotional buzzwords, empty superlatives, or absolute reliability claims (such as claiming zero defects or replacing senior engineering review).
- [ ] **Accurate, portable verification commands:** Verify commands against POSIX `sh` and common OS/version quirks; scope optional third-party linters to projects where they are configured.
- [ ] **Target line budgets respected:** `SKILL.md` stays 120–180 lines; each language guardrail stays 65–100 lines.
- [ ] **Links verified:** Every relative Markdown link resolves to an existing file in the repository, and no orphan language files exist outside `SKILL.md` and `references/decision-matrix.md`.

## Opening a PR

Keep pull requests focused on one guardrail or one decision-matrix improvement at a time. In the PR description, include:

1. **Observed failure mode:** The concrete AI mistake, command footgun, or outdated idiom being addressed.
2. **Behavior change:** Which rule or command changed and why it applies broadly across projects.
3. **Verification:** Confirmation of line counts, relative links, and any CLI commands tested locally.
