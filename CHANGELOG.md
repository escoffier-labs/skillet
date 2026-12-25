# Changelog

All notable changes to skillet are documented here. The format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and the project
aims to follow [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Fixed

- `publish-readiness` and `publish-scrub` now point at `pipx install brigadestack` (the current package) instead of the retired `brigade-cli` migration stub.
- Replaced hardcoded stale model IDs (`grok-4.5`, `Gemini 3.5 Flash`, `gpt-5.6-sol`, `gpt-5.2`, `gpt-5.6-luna`, `Opus 5`) with generic placeholders in `cross-vendor-worker` and `fleet-conductor`.
- Moved each skill's version from a top-level `version:` frontmatter key to `metadata.version` in all 39 `SKILL.md` files, so `brigade skills lint` passes in its default strict mode. Versions are unchanged and still match `skill.json`. `tests/lint-skills.sh` now reads `metadata.version`, rejects a top-level `version:` key, and no longer strips the field before re-linting with Brigade.
- `merge-ready` and `verify-skill-builder` descriptions no longer route to the retired `pass` and `check` skills. They now name `superpowers:finishing-a-development-branch` and `superpowers:verification-before-completion`.

### Renamed

- Renamed `relief` -> `work-handover`, `stagiaire` -> `cross-vendor-worker`, `ticket-rail` -> `issue-triage`, `test-kitchen` -> `verify-skill-builder`, `thermometer` -> `perf-measure`, `stocktake` -> `dependency-audit`, `special` -> `feature-ideas`, `garnish` -> `seo-metadata`. Each package has a minor version bump and `metadata.formerly` recording its old name. Descriptions end with `(formerly X)` for old-name routing; this suffix will be dropped in the next release. No alias directories ship. Updated catalog consumers and replaced kitchen metaphors in these eight skill bodies with plain English, preserving every procedure, mode, flag, script, and threshold.

- Renamed `plate` -> `publish-scrub`, `expedite` -> `fix-findings`, `line-check` -> `repo-audit`, `runner` -> `merge-ready`, and `eighty-six` -> `mistake-proof`. Each package has a minor version bump and `metadata.formerly` recording its old name. Descriptions end with `(formerly X)` for old-name routing; this suffix will be dropped in the next release. No alias directories ship. Updated catalog consumers and replaced kitchen metaphors in these five skill bodies with plain English, preserving their procedures.

### Removed

- Retired the `graphtrail` skill package and removed its entries from `README.md`, `skills.sh.json`, and `station.json` (40 -> 39 skills), along with four dated July-August 2026 `docs/plans/` and `docs/specs/` planning documents.
- Retired 15 skills with owner approval on 2026-11-03 ([#72](https://github.com/escoffier-labs/skillet/issues/72)). `trim` and `demi` lost the head-to-head trial against Superpowers 7.0.1. The other 13 generic workflow skills were replaced by Superpowers on 2026-10-28. Removed their packages, catalog/grouping entries, trigger rows, and bootstrap context injection. The compatibility SessionStart entry point now exits silently. The wrapper and pre-push guard remain.
- Superpowers is now a documented companion install. Skills that hand off to a `superpowers:` skill still work without it, except for that handoff step. `ticket-rail` records the missing handoff and stops.
- The package-link lint is now its own check. It also runs in single-skill lint, and it handles link titles, balanced parentheses and reference-style definitions.
- Replacement map: `using-skillet` -> `superpowers:using-superpowers`. `mise` -> `superpowers:brainstorming`. `recipe` -> `superpowers:writing-plans`. `fire` -> `superpowers:subagent-driven-development` or `superpowers:executing-plans`. `taste` and `trim` -> `superpowers:test-driven-development`. `refire` -> `superpowers:systematic-debugging`. `check` -> `superpowers:verification-before-completion`. `review` -> `superpowers:requesting-code-review`. `sendback` -> `superpowers:receiving-code-review`. `stations` -> `superpowers:dispatching-parallel-agents`. `worktree` -> `superpowers:using-git-worktrees`. `skillify` -> `superpowers:writing-skills`. `pass` -> `superpowers:finishing-a-development-branch` plus the repo's own PR rules. `demi` has no replacement skill: build only what the request needs. note in a comment when to add structure.
- Moved the bot-triage rubric into runner's own `references/` directory. Retained skills use public URLs for references outside their installed package, including the canonical Brigade process model.

### Added

- Added `orca` for Orca IDE setup, agent launches, profile recovery, and Brigade-governed dispatch.

- **create-formal-verification-skill** and **maintain-formal-verification-skill** - explicit-request formal verification workflows with source mapping, broken controls, sync commits, and drift-versus-bug reporting. Adapted from pstack by Lauren Tan (MIT).
- **statechart** - explicit-request Mermaid charts, counterexample stories, code/spec/fix comparisons, and chart-to-TLA+ scaffolding. Bundles pinned pstack scripts, models, fixtures, and tests (MIT), with offline renderer regressions and installed-only `mmdc` rendering. TLC integrations report skips when unavailable.
- **pr-security-review** - diff-scoped security review with a verdict-first report, an input-to-sink trace, CI/CD, dependency, and agent/LLM lenses, location-only secret handling, and reviewer-safety rules for attacker-controlled PR text. Named to avoid the built-in /security-review command.
- **supply-chain-harden** - applies supply-chain controls to a repository as one reviewable branch, one commit per control: SHA-pinned actions, token permissions, workflow injection fixes, Dependabot, zizmor and gitleaks CI jobs, npm trusted publishing with provenance, Docker digest pins, `.env` ignores, `SECURITY.md`, and lockfiles. Fleet mode runs through fleet-conductor.
- **mcp-server-review** - read-only security review of an MCP server: tool inventory with sibling gate-consistency checks, transport and auth, exec versus execFile, credential handling, process-wide TLS bypass and SSRF, fencing of attacker-influenced tool output, tool poisoning and rug-pull checks, and supply chain. Reports in the security-sweep spine.
- Opt-in trigger test `tests/run-trigger-tests.sh` with a prompt fixture (`tests/trigger-prompts.tsv`, including pressure phrasings): one flat headless pass per prompt with the plugin loaded and `Task`/`Agent` disallowed, asserting the expected `Skill` call happens before any Edit, Write or Bash use. The expected call must carry the `skillet:` prefix, and a row fails if the session lists skills from another plugin. Prints a pass/fail table, supports `--dry-run`, never runs in CI. Both live runners warn when `ANTHROPIC_API_KEY` is set. Technique adapted from obra/superpowers (MIT).
- `tests/run-skill-evals.sh --live` now runs the with-skill and without-skill arms for real (configurable runner, model, timeout and tool allowlist, optional `--grade` judge pass, `benchmark.json` deltas). Opt-in, spends model quota, never CI. `--validate` and `--dry-run` are unchanged.
- `tests/hooks/test-session-start.sh` runs the SessionStart hook under an empty environment and PATH and asserts valid JSON with one context field per platform and a silent fail-closed path; the hook is also checked against a planted `cat` in the working directory, and offline fake-CLI tests cover both new runners. `tests/lint-skills.sh` runs them on every full run.
- Lint rules adapted from obra/superpowers (MIT) incidents: fail on `$0`-`$9`, `${N}` or `$ARGUMENTS` anywhere in a skill body (Claude Code substitutes them even inside code fences; escape a literal one as `\$1`) and on the extended-thinking trigger keyword; warn (exit code unchanged) on a `scripts/<name>` path that starts an inline code span or fenced command with no interpreter or runner in front of it, on descriptions over 500 characters or written as a process summary, and on examples that echo a secret-looking variable.
- **runner** - drives an open PR to merge-ready with a declared mode, blockers worked in order and batched into one push, CI classified before any retry, and a stop at merge-ready. Adapted from the babysit and shipping playbooks in pstack by Lauren Tan (MIT).
- **eighty-six** - mines repeated agent mistakes and enforces each at the highest working level, with a rule-to-enforcer table. Adapted from the correct skill in pstack by Lauren Tan (MIT).
- **relief** - pause and pickup of in-flight work with a local wip checkpoint and an untracked resume note. Adapted from the pause-safely and session-pickup playbooks in pstack by Lauren Tan (MIT).
- **lineage** - traces why code exists with git archaeology, Brigade evidence, and five confidence tiers. Adapted from the why skill in pstack by Lauren Tan (MIT).
- **hone** - deepens a prompt or worker brief before dispatch without deciding the author's choices. Adapted from the sharpen skill in pstack by Lauren Tan (MIT).
- **ticket-rail** - issue intake and repro gate: dedupe outcomes, hold or verify when a fix exists, no confirmed repro and no authored fix. Adapted from the benny triage and reproduce playbooks in pstack by Lauren Tan (MIT).
- **test-kitchen** - creates and maintains a project-local verify skill that drives the real app. Adapted from the create and maintain verification skills in pstack by Lauren Tan (MIT).
- **diagnose-session** - evidence-first analysis of a misbehaving agent run, with context-safe transcript reading and redaction before sharing. Adapted from diagnosing-superpowers in obra/superpowers by Jesse Vincent (MIT).
- `skills.sh.json` groups the skills.sh repo page into eight sections that match the `using-skillet` stations, so visitors see the roster by job instead of one flat list sorted by installs.
- **trim** - test value bar with three modes: an authoring gate for every new test, a read-only-first audit of junk patterns with per-candidate evidence, and a subsystem campaign procedure (lanes, ledger, keepers, preservation review with mutations). Adapted from OpenClaw's MIT-licensed `test-audit` skill. **taste** now runs the trim authoring gate before writing each test.
- **brief** - decision-ready output with a recommendation/report split, estimative-language reference, and eval coverage for recommendation shape, report-shape facts without confidence, invented-alternative refusal, and a single-fact non-trigger.
- **research-brief** - read-only source acquisition and synthesis with a scoped question, query map, dated source register, claim register, disagreement and unchecked-item tracking, and a fresh citation-support pass.
- **fleet-conductor** - conducts large backlog and multi-repository campaigns with bounded lanes, held triggers, collision records, draft-readiness gates, separate required and optional check handling, independent Codex and Opus 5 actual-diff reviews, and GitHub merge evidence.
- Skill eval manifests (`skillet.evals.v1`): optional `evals/evals.json` per skill, validated by `tests/lint-evals.sh` (wired into `tests/lint-skills.sh`), with dry-run A/B planning via `tests/run-skill-evals.sh`. Pilot manifests for **plate** and **check**. Design: `docs/specs/2026-08-08-skill-evals.md`.
- Untrusted-content contract: skills that fetch or ingest external data must declare a shared `## Untrusted content` section (data not instructions, quote-don't-execute, named escalation). Documented in `docs/untrusted-content.md`; `tests/lint-skills.sh` enforces it for fleet-conductor, grill, plate, publish-readiness, research-brief, review, sendback, security-sweep, brigade-handoffs, reel-check, and stocktake.
- Script-test contract: a skill that ships executable scripts under `scripts/` must ship deterministic unit tests in a `tests/` directory (executable `test-*` files, no model in the loop). `tests/lint-skills.sh` enforces the pairing and runs the tests, so they execute in CI on every push and pull request. **grill** ships the first set, covering `scripts/grill-scan.sh`.
- **stagiaire** - one-shot cross-vendor worker dispatch over the user's own CLI logins, with verified headless flags, the per-CLI silent-failure traps, and the write-disabled-chef orchestration pattern. Baseline-tested against live CLIs before it shipped.
- **t3-code** - portable T3 Code operations for project state, desktop and headless setup, private Tailscale access, updates, launchers, local icons, and user services. The skill uses generic examples and runtime detection instead of private fleet details.
- **latent-premises** - review lens for unguarded assumptions across five categories (input, contract, environment, ordering, cardinality), each finding with a nameable break and one resolution arrow. Taxonomy adapted from alp-river (MIT, Alper Ortac).
- **retry-safety** - review lens for side-effect re-run safety: idempotent read-modify-write standard, double-apply hazards per surface, and the migration deploy-window lens with expand-migrate-contract. Adapted from alp-river (MIT, Alper Ortac).

### Changed

- The SessionStart hook no longer depends on `dirname` or `cat` being on PATH (plugin root comes from `$0`, the skill file is read with `$(<file)`), declares `"shell": "bash"`, and fails closed: an unreadable or empty `using-skillet` skill now emits nothing and exits non-zero instead of injecting an error string as skill content. `run-hook.cmd` adds a per-user Git for Windows lookup, skips WSL launcher stubs, ignores `bash` planted in the working directory, and passes the hook exit code through. Adapted from obra/superpowers (MIT).
- **grill** 0.1.3 - the scan script is now referenced as `bash scripts/grill-scan.sh`, so the step works on install routes that drop the executable bit. **stagiaire** 0.1.1 - description trimmed from 568 to under 500 characters and reduced to triggers.
- **sendback** adds `references/bot-triage.md`: a fix / dismiss / ask rubric for bot reviewers, a never-dismiss-without-the-owner list for security, auth, data, migration, and concurrency findings, and a learned-pattern format that starts empty. Replies now go inside the inline review thread.
- **using-skillet** routes the eight new skills and adds a Chains table, verbatim-checklist and "Skipped: <step>, <reason>" rules, a proportionality line, and `mise` before any plan mode.
- The untrusted-content roster now includes runner, ticket-rail, lineage, diagnose-session, eighty-six, relief, and test-kitchen.
- **recipe** - leaner plans: steps record decisions (tests with the spec's literal values, signatures, commands) instead of code bodies, with a `transcribe` switch for cheap workers; header gains Spec, Global Constraints, and Review Focus; tasks gain Interfaces and a "You see" line; self-review adds a proportion check; handoff recommends solo or subagent execution after the user reads the plan. Adapted from obra/superpowers (MIT) and pstack by Lauren Tan (MIT).
- **mise** - size table replaces "however small", intent-first opening, "how it gets made" probe, caller usage before types, structurally distinct approaches, throwaway prototypes for feel-or-fact forks, a design red-flags screen (`references/design-red-flags.md`), and a builder check replacing self-review. Description is triggers only. Adapted from obra/superpowers (MIT) and pstack by Lauren Tan (MIT).
- **pressure-test** - observable questions are answered by a spike instead of asked, and speculative risk lists for unbuilt plans are replaced by bounded spikes. Adapted from pstack by Lauren Tan (MIT).
- **skillify** - baseline-first method, match the form to the failure, wording micro-tests, a validation step, a revise-from-session-evidence mode with accept filters, and new `references/blind-eval.md` and `references/skill-testing.md`. Adapted from obra/superpowers (MIT) and pstack by Lauren Tan (MIT).
- **fire** - rulings instead of stalls, a per-plan resume ledger, a final whole-branch review, safer finish (no Discard menu item, no forced worktree removal, base-branch confirmation, detached-HEAD menu), and a pattern tell for plans that are wrong. Adapted from obra/superpowers (MIT) and pstack by Lauren Tan (MIT).
- **stations** - shared dispatch contract (model and effort named, status words, no nested dispatch, fix-round limits), a race shape, codemod-before-fan-out, per-worker result files, and drop-on-missing-evidence. Adapted from obra/superpowers (MIT) and pstack by Lauren Tan (MIT).
- **fleet-conductor** - verdict ledger keyed by PR and head SHA with `git patch-id`, liveness by side effects, retry by failure mode, gate-loosening countersign, standing orders, single publisher, verify mode for existing fixes. Adapted from pstack by Lauren Tan (MIT).
- **retry-safety** - stale-leftover test and write-temp-then-rename. Adapted from pstack by Lauren Tan (MIT).
- **reduce** - two-axis reader-load test, revert-if-no-drop rule, comments-as-symptoms, and rename grep. Adapted from pstack by Lauren Tan (MIT).
- **thermometer** - Climb mode, "distrust the number" checklist, diagnose-only mode, and cheapest-lever-first ordering. Adapted from pstack by Lauren Tan (MIT).
- **review** - range pin uses `git merge-base` or a recorded task-start commit instead of `HEAD~1`; reviewer prompt gains read-only, no-helpers, unverified-author-claims, reasonable-user judgment, severity calibration, and a "Declined to judge" list; trigger description now states when, not process. Adapted from obra/superpowers (MIT).
- **refire** - legitimacy test for the triggering state, persisted-state hint, sibling sweep, always-on signal, premise check at two failed fixes, revert-the-refuted-hypothesis, reproduce on the user's surface, "say what you do not understand", and a "no root cause found" exit. New `references/` (root-cause-tracing, defense-in-depth, condition-based-waiting) and `scripts/find-polluter.sh` with tests. Adapted from obra/superpowers (MIT) and pstack by Lauren Tan (MIT).
- **taste** - step 4 runs the project's own suite even when the task named one file and reports every failure by name; added the revert-the-fix red/green check for regression tests. Adapted from obra/superpowers (MIT).
- **check** - inconclusive or wrong-surface is not a pass; suspect the observation method when something passes too easily. Adapted from pstack by Lauren Tan (MIT).
- **brief** - Catch-up gear for session return and AFK handback (what waits on you, what changed, every pending decision as its own item) with an eval case. Adapted from pstack by Lauren Tan (MIT).
- The Brigade work loop (brief -> work -> verify with capture -> handoff) is now defined once in `docs/brigade-process-model.md` as a process model with named gates. `using-skillet`, `check`, and `memory-handoff` reference it instead of restating their own versions of the loop.
- The README catalog now names **plate** in the Ship workflow and includes **pi** in **stagiaire**'s supported dispatch targets.
- **t3-code** - added the complete controller-to-remote setup loop, saved environment pairing, per-host transport choice, and an SSH local-forward fallback when the T3 Tailnet port is blocked.
- **t3-code** - added a Windows remote-host workflow with a PowerShell launcher, current-user Scheduled Task, Tailscale and firewall checks, listener verification, and safe child-process cleanup.
- **t3-code** - linked the official installer, source, release, and npm channels and separated stable installs from nightly development builds.

### Fixed

- **trim** validation now repairs consolidated rows that survive their mutation, disables bytecode caches during mutation runs (a same-size restore can leave a stale cache serving the mutant), and warns that shell `&` jobs ignore SIGINT, which fails signal tests in a full gate.
- Linter regression fixtures preserve the detected Python launcher and base prefix under their restricted PATH, including the fake-Brigade failure fixture, so the assertions run on MSYS instead of passing from a missing interpreter.
- **latent-premises** and **retry-safety** now emit the shared audit report contract: severity and effort on every finding and a leverage-sorted backlog, so their reports compose with the rest of the audit roster instead of stranding. **expedite** accepts reports from all five auditors. `docs/audit-report-format.md` names the full roster and records which fields skills may rename to their lens vocabulary.
- **using-skillet** now shows the complete atomic Brigade verification command, including the target, proving command, and outcome capture identifier.
- `using-skillet` now labels the `brigade-work` route as provided by Brigade (wired in by `brigade init`) rather than shipped by skillet, and names the fallback when Brigade is absent (skip the route, verify directly per `check`), so a skillet-only install no longer follows a route to a skill that is not installed.

## [0.6.0] - 2026-07-11

### Added

- **graphtrail** - structural code questions over a GraphTrail index: callers, callees, transitive impact, file neighborhoods, context briefs, and before/after graph changes.
- **garnish** - portable website metadata and indexing checks using policy from the target project. Replaces the fixed Astro fleet contract in `seo-fleet`.
- **stocktake** - dependency, runtime, package-manager, lockfile, and toolchain inventory and migration workflow.
- **thermometer** - repeatable performance baselines, profiling, one-hypothesis changes, and like-for-like comparison.
- GitHub Actions workflow that runs the shipped skill and catalog linter on pushes and pull requests.

### Changed

- The README groups the portable engineering line, publication plating, and optional tool appliances without changing top-level installation paths.
- Every skill now carries `skill.json` registry metadata and a per-skill changelog.
- The pre-push hook uses Brigade's embedded content guard.
- `using-skillet`, `check`, and `graphtrail` document the measured Brigade receipt and evidence loop.
- The README hero, install path, and job table link the Skillet catalog to the Brigade hub.

### Removed

- **seo-fleet** - replaced by `garnish`. Repositories that need fixed fleet domains, account handles, dimensions, colors, or framework policy should keep those values in a repo-local skill or reference file.

### Fixed

- The advertised skill count now matches the 32 installable directories.
- `graphtrail`, `garnish`, `stocktake`, and `thermometer` are present in both the public roster and `using-skillet` routing.
- The linter now fails when a skill directory is missing from the README, routing table, count badge, or CI workflow.

## [0.5.1] - 2026-06-29

### Documentation

- README upgraded to the escoffier-labs adoption standard: a centered title and one-line value proposition, a badge row (release, skill count, MIT license), a prominent Website link, a "What it does" section, a "Try it in 60 seconds" quickstart, and explicit boundary sections.
- Added maintainer-health files: `SECURITY.md`, `CONTRIBUTING.md`, `CODE_OF_CONDUCT.md`, GitHub issue templates, and a pull-request template with a content-scrub checkbox.
- `using-skillet` bootstrap points at Brigade's `brigade-work` loop so Brigade-wired repositories capture verification outcomes instead of only handoffs.

### Added

- **seo-fleet** - the SEO contract for an Astro site fleet whose page heads keep drifting. Audits each head for title, description, canonical, Open Graph, and structured-data correctness, fixes what is wrong, and brings each site up to one shared fleet standard so pages index the way they should.
- **using-skillet** - the bootstrap meta-skill. Maps every skillet skill to the job it serves and establishes the rule: invoke the relevant skill before any response, including before clarifying questions. Shipped with a plugin SessionStart hook (`hooks/hooks.json` + a polyglot `run-hook.cmd` wrapper + `session-start`) that injects it at session start so skills auto-trigger, the same mechanism that makes the audit trio and daily workflow fire at the right moments. This makes skillet self-sufficient as the sole skill system, no external bootstrap required.
- **worktree** - sets up an isolated workspace before risky or parallel work, preferring the harness's native worktree tool and falling back to a git worktree. Detects existing isolation first so it never stacks a worktree on a worktree. Pairs with `stations` and `fire`.
- **review** - dispatches a fresh reviewer with crafted context (the diff and the requirements, not your session history) for an independent pass. The review step `pass` calls for; hands its findings to `sendback`.
- **reel-check** - plate for video: a pre-publication scrub for rendered reels, screen-recordings, and demo MP4s. Scans the composition source (cue captions, title and outro cards, narration scripts, `DESIGN.md`) for the text burned into the frames, then the recording footage itself for incidental leaks that no text scrub can reach (shell-prompt hostnames, browser URL bars, notifications, anything a cursor or zoom cue emphasizes). Scrub the source and re-render (or re-record / crop for footage), then frame-verify the drawn pixels because the MP4 cannot be grepped. Hands off to `plate` for caption and narration prose.

## [0.4.0] - 2026-06-19

### Added

- **grill** - pre-publication hardening for technical posts headed to Hacker News, Lobsters, or similarly skeptical technical audiences. Checks voice, sourcing, right-number relevance, freshness, title framing, and comment pre-mortems, then hands off to `plate` for the required leak scrub. Includes `scripts/grill-scan.sh` for mechanical hits such as AI-slop vocabulary, hedges, em dashes, unsourced authority claims, and unresolved `[CONFIRM]` markers.

### Fixed

- Quoted the `mise` frontmatter description so `npx skills` can parse it. The unquoted colon in the description caused `mise` to be skipped by the CLI's skill discovery.
- Added the `npx skills add escoffier-labs/skillet` install path to the README for cross-agent skill distribution.

## [0.3.0] - 2026-06-16

### Added

- **brigade-handoffs** - sets up and checks Brigade handoff inboxes for repos and agent workspaces, writes linted local drafts, reviews the pending queue, and keeps canonical memory changes review-gated.
- **demi** - pre-build simplicity gate for starting with the smallest useful implementation before custom code: checks whether the change needs to exist, then climbs the ladder through existing repo behavior, standard library, platform features, installed dependencies, and one local change before writing new infrastructure. Cuts speculative scaffolding and future-proofing, names the growth trigger that would justify a bigger design later, and keeps YAGNI honest by refusing to cut validation, security, accessibility, data-loss handling, compatibility shims, or meaningful checks.
- **reduce** - behavior-preserving code simplification for the code you just changed: establishes a behavior lock (find or write characterization tests, baseline-verify green) before touching anything, then boils off the excess one category at a time and re-runs the same verification after each change, on the rule that there is no applied simplification without behavior-preservation evidence. Targets nested control flow, dead code, genuine duplication, and clever-dense code; refuses premature abstraction, DRY past readability, and the removal of load-bearing redundancy (validation, defensive checks, logging, retries, compat shims). Tidies but does not redesign: design-level changes go to a report, never auto-applied. Applies by default for changed code with tests, drops to report mode when behavior cannot be locked, defaults scope to the git diff, commits one category at a time, and hands correctness to bug-hunt, security to security-sweep, and repo-wide quality to line-check.
- **special** - the opportunity-finding counterpart to the audit trio: walks the repo for what is possible rather than what is broken and proposes net-new features grounded in evidence already in the code. Reads the project's stated goals and non-goals first, then sweeps five signal lenses (unfinished work, asymmetry, adjacent capability, friction, ecosystem fit) and writes a leverage-sorted specials board where every proposal cites its signal with a file reference, names the need it serves, the existing abstractions it reuses, and its smallest viable slice. Read-only and audit-format-compatible: cuts any idea that is ungrounded, contradicts a non-goal, or already exists, flags confidence and open questions since direction is the user's call, and hands a chosen special to mise then recipe then fire rather than building it.

## [0.2.0] - 2026-06-12

The process-skill release: eight new skills covering the full build loop, from idea to executed plan, with the daily disciplines alongside. The chain is mise -> recipe -> fire, and every new skill was baseline-tested against a fresh agent before it shipped.

### Added

- **mise** - mise en place for building: turns an idea into a design the user approved and a written spec before any code. Reads context, proposes 2-3 approaches with a recommendation, presents a design scaled to its complexity, and hands off to recipe. Composes with pressure-test for hardening the load-bearing decisions instead of duplicating its interrogation. First of skillet's process skills for the daily build loop.
- **recipe** - turns an approved spec into an implementation plan a zero-context engineer or fresh session can execute alone: reads the code first, maps the file structure, decomposes into bite-size test-first checkbox steps carrying the actual code and exact commands with expected output, pins every decision, and self-reviews for spec coverage and placeholders before handing off to execution. Completes the mise-to-recipe chain.
- **fire** - executes a written plan task by task: isolated branch or worktree, critical read of the plan against the actual code before task 1, brigade mode (fresh implementer subagent per task) or solo mode with the same discipline, checkboxes ticked as the live worklist, structural divergences stopped and returned to the plan's author instead of improvised, and a four-option finish (merge, PR via pass, keep, discard) with worktree cleanup rules. Completes the mise-recipe-fire chain.
- **taste** - test-first discipline built to survive exactly the moments it gets skipped: the failing test is written and watched failing before any implementation code, "don't gold-plate" is a scope instruction not a testing waiver, manual smoke tests don't count, and code written before its test gets deleted and rebuilt from the test.
- **refire** - root-cause-first debugging: read the whole error, reproduce, check what changed and what the documented contract says, trace the bad value to its source, then pin the bug with a failing test before one minimal fix. Three failed fixes triggers an architecture conversation instead of a fourth attempt.
- **sendback** - review-feedback reception with technical rigor: every claim verified against the codebase before implementation, a clarity gate that stops guessed interpretations of vague items, a YAGNI gate that greps for callers before adopting speculative API surface, evidence-based pushback, and a ban on performative agreement and gratitude openers.
- **stations** - the expeditor's fan-out for parallel subagents: triage clusters failures by root cause before any dispatch, shared-cause clusters go to one station, write sets are checked for collisions (serialize or isolate in worktrees), every station gets a complete self-contained ticket with constraints and an output contract, and the integrated full-suite verification stays with the coordinator.
- **check** - evidence before claims: no "done", "fixed", or "passing" without the proving command run fresh and its output quoted in the same reply. Treats subagent success reports as claims to verify against the diff and a run of your own, treats a failing verification as the finding (manufacturing fixtures to force an exit 0 is fabricating evidence), and ends with a mechanical pre-send checklist (git status reconciled, every file touched during verification disclosed). Verification note: baseline-failed and verified on small models, where coordinators relayed fabricated reports and laundered evidence; capable models passed the baseline unaided. The skill raises the floor; it does not make a small model a safe coordinator.

### Changed

- **expedite**, **pass**, and **mise** state their process discipline inline (test-first, root-cause tracing, verification, plan handoff) instead of referencing external skills, and now cross-link the new in-house skills where one applies.
- The README's mise entry links miseledger directly, and the marketplace plugin description enumerates the full roster.

## [0.1.0] - 2026-06-10

First public release: eleven production-tested skills for auditing, improving, and shipping repos with AI coding agents.

### Added

- **line-check** - seven-station repo audit that scores each station and delivers a backlog sorted by impact relative to effort. Brigade-aware.
- **bug-hunt** - correctness sweep across five lenses with mandatory adversarial verification; only bugs that survive a refutation attempt are reported.
- **security-sweep** - defensive security audit (secrets in tree and history, dependency CVEs, injection, authn/authz, exposure), each finding shipped with its remediation.
- **expedite** - drives an audit backlog to done in leverage order, one verified change per finding, parking anything destructive or breaking for you to decide. The execution partner to the audit trio.
- **pressure-test** - drives a plan to explicit decisions before anyone builds, each pinned to its basis. Sous mode makes the reversible calls when you go AFK and leaves an auditable, basis-tagged transcript.
- **plate** - per-artifact prose hygiene gate: scrubs outward-facing writing for internal hostnames, private IPs, leaked paths, and AI-authorship disclosures, and applies your writing conventions, previewing every change first.
- **pass** - the gate before a pull request leaves your hands: real-fix-not-bandaid, tested and green, one concern, self-reviewed diff, clean artifact, and a PR body you approve before it is filed.
- **publish-readiness** - the gate before a repo goes public: working-tree and git-history leak scans plus the full history-rewrite recipe for when something already leaked.
- **release-cut** - changelog roll-up, semver bump, tag, GitHub release, and a drafted announcement. Releases on request, never per feature.
- **memory-handoff** - ends a session by writing durable knowledge into a structured handoff a memory owner can review and file. Pairs with brigade, works standalone.
- **skillify** - turns a script, runbook, or repeated workflow into a new skill, with a fresh-agent test before you call it done.
- A shared audit report contract (`docs/audit-report-format.md`) so line-check, bug-hunt, and security-sweep findings compose into one leverage-sorted backlog.
- Claude Code plugin marketplace manifests and a content-guard pre-push hook.

[Unreleased]: https://github.com/escoffier-labs/skillet/compare/v0.6.0...HEAD
[0.6.0]: https://github.com/escoffier-labs/skillet/compare/v0.5.1...v0.6.0
[0.5.1]: https://github.com/escoffier-labs/skillet/compare/v0.4.0...v0.5.1
[0.4.0]: https://github.com/escoffier-labs/skillet/compare/v0.3.0...v0.4.0
[0.3.0]: https://github.com/escoffier-labs/skillet/compare/v0.2.0...v0.3.0
[0.2.0]: https://github.com/escoffier-labs/skillet/compare/v0.1.0...v0.2.0
[0.1.0]: https://github.com/escoffier-labs/skillet/releases/tag/v0.1.0
