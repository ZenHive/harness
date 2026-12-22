# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.0.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added

- **`harness-guardrails.md` eager include.** A ~2.5 KB always-on floor (origin is truth / duplicate-land trap, settle ≠ landed, never block on await, recover don't redo) replaces the 55 KB `harness-workflow.md` as the per-repo `@`-import; the full contract loads on demand as the `harness:harness-workflow` skill. `mix harness.install_includes` and `scripts/sync-harness-skills.sh` install both files.

- **Explicit audit agent and model selection on `/harness/qa`.** Persisted selection supports a separate audit session on an existing trusted adapter; automatic routing retains its exclusions. Availability, missing trust/model prerequisites and incomplete QA reasons are visible without opening raw evidence. Invalid choices preserve the previous setting.

- **QA operator dashboard at `/harness/qa` (Task 449).** Registered projects show configured/not-configured, queued/running, and latest passed/failed/incomplete facts with revision, command, and bounded evidence. Start/retry enqueue through the existing audit worker; rollout rows distinguish installed QA from focused-dispatch adoption without mutating settings. Command-match copy is hidden on unconfigured rows.

- **Cron dispatch mode is settable from the dashboard.** The per-project autonomy card on `/harness/settings` now carries a dispatch-mode picker (`Automatic starts` | `Manual approval`) alongside the existing on/off toggle, writing through `Harness.Cron.Settings.set_dispatch_mode/3` with `dashboard` as the audit actor. An unknown project or an out-of-vocabulary mode is refused and nothing is persisted. The project pill resolves all three dimensions at once: `paused` when master or project autonomy is off, then `manual approval` or `automatic starts`. Parked decisions are still listed and released through `dispatch-pending` / `dispatch-approve`, which the card now names.

- **A ready task nothing can dispatch now reaches the operator.** `Harness.Cron.RoadmapPoller` drops every ready task whose `assignee` is `human`, missing, or unknown — correct, since a missing assignee must never be defaulted to an agent — but it dropped them behind a `Logger.debug` line, so a task could sit at the head of the queue indefinitely with nobody aware it was waiting. The poller now fires a `:dispatch_unroutable` witness event (task id, raw assignee, title) through `Harness.Notification`, and logs at warning instead of debug. `Harness.Cron.UnroutableNotice` makes it transition-only — the same contract `PendingDispatch.park/4` gives a parked decision — so a standing unroutable task announces once, not once per tick; re-routing it to an agent, or a change of assignee, is a new fact that announces again.

### Changed

- **`harness_agent_adapter` comes from Hex (`~> 0.1`).** The package is published as 0.1.0 (including `Codex.Observer`, Task 445); `mix.exs` drops the git SHA pin.
- **Fleet focused-dispatch rollout complete (Task 448).** Twelve reviewed consumer deliveries landed; all fifteen registered projects match persisted focused-check/full-QA mappings. Clippy moved to rmap QA; Tapakly AGENTS regenerated from current canonical Ash instructions. ZenHive plugins remain removed, unrelated settings retained, and ccxt-distill unregistered. Evidence: `docs/verification/qa/task-448.json`.
- **QA rollout hook inventory is read-only (Task 448 rescue).** `mix harness.projects.use_dispatch_check` is retired. `mix harness.projects.rollout_dispatch_qa` never installs, wraps, or bypasses hooks; failed apply restores captured settings and surfaces restoration failures. Focused dispatch and full QA commands are installed together; prior QA outcomes do not gate the switch.

- **Dashboard: task board and Run Insights match the operator chrome.** The fleet Kanban on `/harness/roadmap` now uses the existing dispatch/hold/resume/land button vocabulary, lane-tinted headings, snap-scrolling full-bleed columns, and a compact empty-lane line instead of the page-level dashed empty state. Dead "Cost —" rows are gone; cards with a run link through to run detail. Run Insights keeps headings as headings (status is no longer a heading role), wraps each revision as a scanable panel, and shortens the navbar label to Insights.

- **Oban 2.24: crontab plugin is `Oban.Cron`.** Every `Oban.Plugins.Cron` entry point is now a `defdelegate` shim; harness aliases and the Oban instance plugin pin the new module. Phoenix 1.8.13 and quackdb 0.5.20 locked alongside.

- **`harness_agent_adapter` is a git dependency again (Task 418).** The Task 392 tree-scoped terminate is published on `ZenHive/harness_agent_adapter` and `mix.exs` pins that SHA; the temporary `vendor/harness_agent_adapter` path pin is deleted, so adapter work no longer forks between harness and other consumers.

- **Node-pressure admission reads headroom, not an RSS sum (Task 428).** `config :harness, :run, mem_highwater_kb` is removed and ignored; the gate now compares Linux `MemAvailable` (`MemoryGuard.host_available_kb/1`) against `mem_lowwater_kb`, defaulting to a 10% reserve of detected host RAM and overridable at boot with `HARNESS_NODE_MEM_LOWWATER_GB` (integer GiB; `0` disables). Unavailable samples — including every non-Linux platform — admit. `host_rss_kb/0` remains as a diagnostic and is documented as *not* a pressure measure: resident sets double-count shared pages and are host-wide, so on a shared box another tenant's memory counted against harness' admission budget. Migrating an old `mem_highwater_kb` value means choosing a headroom reserve, not converting the old ceiling.

### Fixed

- **The test suite can no longer write to a runtime database (Task 464).** Under `MIX_ENV=test`, `config/runtime.exs` refuses any database whose name does not end in `_test` (plus `MIX_TEST_PARTITION`) and names the offending variable. Implementer, reviewer, auditor and suite-health children no longer inherit `HARNESS_DATABASE_URL` / `HARNESS_DB_NAME`. Harness now has a `config/test.exs` that honours the partition, so suite health creates, migrates and drops its own database, and `--include integration` provisions one on demand. Maintenance queue/store tests delete the rows they commit. Cleanup of rows leaked before this fix: `docs/hardware.md`.

- **Run Insights passes no longer die at their own deadline.** One pass is a retrieval loop of up to 32 sequential observer invocations, each of which may run to the observer CLI's own 180s ceiling, and the whole loop runs inside the document store's connection checkout. All three limits sat at 180s/240s, so every pass that needed even one retrieval read was cut off: eleven hourly passes were discarded as `:observation_timeout` on 2026-09-21, each at exactly 180s, while successful passes averaged 40s and peaked at 170s. The pass budget (`Harness.Insights.pass_timeout_ms/0`, overridable with `:insights_timeout_ms`) is now 600s, the Oban job timeout derives from it, and the store checkout stays above both. A test pins that ordering.

- **The maintenance sweep no longer works a queue of leaked test fixtures.** `Harness.Maintenance.QueueTest` restored `:repo_enabled` before unregistering its fixture project, and `ProjectRegistry.Persistence.delete/1` is a no-op once the repo is disabled — so fourteen `maintenance-queue-<uuid>` projects accumulated in the live `projects` table, were swept hourly, and failed as `source_unavailable` (they carry no target branch). The callback now unregisters first. The leaked rows and their pass documents were removed from the runtime registry.

- **Integrated QA repair after Tasks 427/448/450.** Corrected audit/run type contracts, declared the directly used MuonTrap runtime dependency, documented shutdown admission, and repaired QA test isolation. Full suite: 2,673 passed, 82.74% coverage; targeted follow-up tests and all analyzers passed, including zero Dialyzer warnings and zero clones. Evidence: `docs/verification/task-427/inline.json`.

- **Historical AuditTest EPIPE investigation (Task 326): not reproduced.** Bounded full-suite probes retained with revision, seeds, coverage and raw logs in `docs/verification/task-326/`. Fixed leaked test runs and global-state fixture isolation. One full seed passed; another exposed three unrelated failures that passed once in isolation. No production EPIPE fix or repeatedly green full suite is claimed.
- **Graceful shutdown retains recoverable run outcomes (Task 427).** Close invocation admission, terminate owned processes and persist shutdown facts before application storage stops. Recovered the retained implementation inline and verified application shutdown, spawn races and queued recovery. Test-owned runs are stopped before their temporary worktrees are deleted.

- **A model id pinned from memory no longer reaches a run.** `Harness.ModelAvailability.available?/2` now gates on catalog membership as well as blocks: a task `model` (or a configured standing/reviewer model) that is not an id in the assignee's live catalog is rejected at dispatch with `{:unavailable, agent, model, available: [...]}` and a `:model_unavailable` witness — the cron poller suppresses it the same way. A nil model (model-incapable adapter) and an agent with no catalog at all stay unverifiable and pass. Observed 2026-09-14 on trading_dashboard `run-1789394453452-509ac91f`: a post-merge audit agent (claude/claude-opus-5) filed task 268 with `model = "gpt-5.1-codex-max-xhigh"`, the advisory check let it through, Codex returned HTTP 400 on its first turn, and the run still went to review.

- **The audit agent files tasks against the node's routing facts, not its training.** The audit prompt's discovery-filing block now carries each enabled agent's standing model and catalog ids (`Harness.Audit.routing_pins/0`) with the rule that `model` must be one of those exact ids. Same incident as above — the filed pin was a remembered name that no longer exists.

- **A reviewer facing an empty implementer diff no longer implements the task itself.** The empty-diff situation in the reviewer prompt told the reviewer "you can implement it: do the work … approve"; in the run above the implementer had produced nothing and the cross-family reviewer wrote the whole delivery (168-line diff), approved its own work, and it auto-landed with no independent review. The prompt now says: verify-and-approve only when the task is already satisfied on the base, otherwise reject and quote why the implementer produced nothing. Judgment stays with the reviewer; the gate just no longer invites it to become the implementer.

- **A reviewer running a long silent check is no longer reaped mid-review.** The progress watchdog halts an agent whose transcript shows no new tool call and whose worktree fingerprint is unchanged — which is exactly what `mix ci` / `mix precommit` / `mix dialyzer` look like. Task 181 floored the *idle* window against that failure, but the driver's unfloored 300 s `progress_timeout` default reintroduced it one layer down. `Harness.Run.Actions.Timeouts` now floors the default progress window at 15 min for the implementer, reviewer and recovery phases. Higher adapter-configured defaults and explicit per-run overrides are preserved. Observed on aave_sim `run-1789369684790-eb07f7ac`: the reviewer had recorded `precommit` and `dialyzer` green in both MIX_ENVs, started `mix ci` under its own 900 s budget, and was reflex-halted before writing its verdict — a full green review settled `:review_stuck` and was thrown away.

- **`review_stuck` causes are named instead of collapsing into `:other`.** `Harness.AgentKPI.aggregate_review_stuck_causes/1` only bucketed reviewer-selection and crash causes, so every reviewer that ran and produced nothing readable landed in `:other` — 24 of 24 records at the time of writing, hiding the dominant cause. Four buckets added: `:no_verdict_artifact`, `:malformed_verdict`, `:reviewer_idle_timeout`, `:reviewer_spawn_timeout`.

- **Ready-set reads heal stale checkouts; display reads stay local (Task 420).** Cron polling, `Roadmap.ready/1`, and `Roadmap.next_bundle/2` fetch and fast-forward clean roadmap checkouts before selecting work. If sync skips, dispatch refuses when HEAD is behind origin or currency cannot be proven; a current dirty checkout remains readable. Dashboard drilldowns pass `sync_checkout: false`, avoiding fetches and checkout writes during display refreshes.

- **Roadmap reads and writes sync the checkout before rmap runs (Task 424).** `Harness.Roadmap.ingest/2` (and `next_bundle` / `ready` / the `dispatch-*` MCP tools behind them) and the durable `mark_*` writeback now fetch and fast-forward the `roadmap_path` checkout onto its roadmap branch via `Harness.Git.TargetSync.sync_checkout/2` before shelling out to `rmap`. Dispatch reads the tasks that are actually on origin instead of whatever the node's checkout last saw, and the writeback push is a fast-forward. A dirty, diverged, detached, self-host, or non-git checkout is left alone with a witnessed skip. Ingest and writeback proceed on the on-disk state; ready-set reads apply the Task 420 currency check.

- **Cron polling no longer re-dispatches tasks that already landed (Task 419).** `Harness.Cron.RoadmapPoller` consults a synced view of the roadmap branch before building the ready set, so a task the lander already marked `done --shipped-in` on origin cannot be read as still pending from a stale local checkout. Observed on bourse 2026-08-28/29: tasks 687, 688 and 690 each landed four to five times over roughly eight hourly polls, spending twenty-odd implementer and reviewer invocations redoing work already on origin. With Task 420, clean roadmap checkouts can fast-forward before polling; dirty, diverged, detached, off-target, and self-host checkouts remain protected.

- **Project cache generations survive non-build input changes (Task 423).** `Harness.ProjectCache` recipes distinguish inputs that actually affect a build from roadmap render artifacts (`ROADMAP.md`, `roadmap/data.json`, `roadmap/tasks.toml`), so an `inputs: ["."]` recipe no longer invalidates a warm generation — and block a waiting run behind a 9-to-11-minute `mix dialyzer.json --plt` — because a task status changed. Documented in `docs/project-cache.md`; the review evidence is `docs/reviews/project-cache-423.md`.

- **Delivery staging never carries harness scaffolding, injected rules, or build artifacts (Tasks 383, 385, 417 — coalesced).** `Harness.Worktree` delivery staging drops `.harness/agent-rules.md` (harness's own dispatch-time prompt, which had landed tracked on a consumer's `main`), restores the target's `AGENTS.md` so the ephemeral harness-injected header cannot ride in a commit, and refuses symlinks and dependency/build artifacts outright. The last one was the expensive case: a delivery commit whose entire diff was `deps` as a mode-120000 symlink pointing at the dispatching checkout landed on `origin/main`, and advancing the operator's checkout onto it replaced the real `deps/` with a self-referential symlink (ELOOP), breaking every `mix` command in the base checkout. Paths already committed by the agent are dropped with `git rm --cached` rather than `git reset`, which had been silently restoring HEAD's copy.

- **Agent termination kills the whole descendant tree, not just the Port pid (Task 392).** `Harness.AgentAdapter.OSProcess.kill/1` and `kill_tree/1` SIGTERM the captured tree, wait a bounded grace window (`config :harness_agent_adapter, :run, terminate_grace_ms`, default 1s), then SIGKILL remaining descendants and wait for quiescence. MemoryGuard, reviewer timeout/rotation, cancel, hold-interrupt, and lifetime expiry all share that helper, so a replacement reviewer is not spawned into a worktree still held by the previous reviewer's `mix test`.

- **Durable roadmap writeback observes origin via ancestor check, not push exit 0 (Task 379).** After `git push`, `Roadmap.Durable` fetches the remote-tracking ref and requires the local commit to be an ancestor of `origin/<target>`. A discarded or unverified push is a warning/`{:error, {:roadmap_push_unverified, ...}}`, not a silent `{:ok}` that left dispatch-start and post-land transitions uncommitted.

- **Landed-sha reconciliation fetches each project target once per pass (Task 380).** `ResultStore.prefetch_targets/1` keys the fetch by project name, and dashboard history reuse that snapshot instead of `git fetch` per run row.

- **`ProjectRegistry.lookup/1` overlays landing settings from a registry-held snapshot (Task 382).** Repeated lookups no longer round-trip Postgres for the `harness_settings[:landing]` row. `Landing.Settings.set/4` refreshes the snapshot; a store reset or backend swap replaces it so leftover overrides cannot leak into later lookups.

- **`dispatch-register_project` advertises `languages` as a typed JSON array (Task 414).** MCP clients can send the language list as an array instead of stringifying it; the dispatch boundary also decodes the legacy JSON-string form while continuing to reject a bare language string.

- **Agent rules no longer modify tracked `AGENTS.md` files during checks (Task 398).** Codex/Pi rule delivery is rerouted through the invocation prompt, while adapters with native rule channels keep their existing behavior. All harness-owned agent launches now pass through the shared policy wrapper.

- **Capped dashboard transcript appends are linear in the incoming chunk size (Task 381).** The raw transcript tail remains chunked until a parse, render, or snapshot boundary, avoiding repeated concatenation of the retained 200 KiB buffer while preserving its existing byte cap and output semantics.

- **Project registration validates optional fields before persistence or queue setup (Task 375).** Invalid values such as a string `concurrency_cap` now return a tagged `:invalid_project` error instead of entering the registry and failing later during batch dispatch.

- **Roadmap mark MCP tools expose and decode their required arguments (Task 391).** The four `roadmap-mark_*` schemas now declare `item_or_id` and keyword-list `opts`; object and JSON-string option payloads are coerced consistently before dispatch.

- **Audit discovery filing stays in the audit worktree (Task 405).** The audit prompt now points `rmap new` at `--tasks-path` inside the detached audit worktree rather than the project's registered source checkout, so filed tasks ride the `audit(<sha>)` commit. A red cold-check follow-up is committed in the same worktree (`audit(<sha>): file cold-check discovery`) before the audit push. Split-roadmap paths that are not descendants of the code repo fall back to the in-worktree `roadmap/tasks.toml` rather than escaping to the operator checkout.

- **`dispatch-register_project` no longer describes Postgres persistence as opt-in.** `:repo_enabled` defaults to `true`; registration survives a BEAM restart unless the operator sets `repo_enabled: false`. `config :harness, :projects` remains first-boot seed-only. The MCP tool description, `ProjectRegistry.register/upsert` copy, and the driver-skill row now match that default.

- **Compare lanes read the run's own state word.** `/harness/compare` lane badges labelled themselves with the colour bucket's name, so a reviewing lane read `repairing` while the Task 407 index badge read `reviewing` for the same run. The badge now carries the state word (or `approved`/`rejected` once settled) with the four-tone colour vocabulary unchanged — the same tone/label split `live.ex` uses.

- **Historical run-detail `Elapsed` renders its persisted duration.** `Harness.Run.Status` now carries `duration_ms` and `from_log_record/1` copies it off the run record, so a settled run reconstructed from Postgres — where `started_at` is not a column — renders its measured wall-clock instead of an em-dash. Closes the reviewer concern left open by Task 406; a run with neither fact still renders the placeholder.

### Added

- **Prepared PostgreSQL test templates (Task 422).** Projects can opt into `test_db_template` to clone an explicitly prepared, frozen template into a run-specific database before agent dispatch. Harness validates the effective Ecto partition and required extensions, reports setup failures, and guards cleanup with database ownership and a run marker. The reviewer still owns migrations and project checks. See [operator setup and live tests](docs/test-db-templates.md).

- **Landed worktree reclamation (Task 377).** Post-land cleanup retries a live-run refusal with a bounded delay so terminal linger does not permanently strand the run branch. `mix harness.worktree.reclaim` plans historical branch and filesystem-orphan cleanup; `--apply` reclaims reachable leftovers or repairs stale Git back-links. Live and retained worktrees and unlanded sole-copy branches are preserved.

- **`landing_policy: :pr` — land approved runs as a GitHub pull request (Task 426).** A third landing policy alongside `:auto` and `:manual`, requiring a non-empty `target_branch` exactly as `:auto` does. Everything before MERGE is byte-identical (implementer → cross-family reviewer gate → approve); only the MERGE stage changes: the lander force-with-lease-pushes the rebased tip to `origin/harness/<run-id>` — never the target — and opens a PR with `gh pr create --base <target> --head harness/<run-id>`. `Git.TargetSync` does not run. Roadmap writeback is deferred: the task stays `in_progress` with a landing ref, the run record stores `pr_url`, and a `:pr_opened` witness fires. `Harness.Lander.PRPoller` (Oban cron, default 5 minutes) reads `gh pr view --json state,mergeCommit,mergedAt`: MERGED performs the same three effects `:auto` does at push time (rmap `done --shipped-in <merge sha>`, post-merge audit, `:landed` witness); CLOSED-unmerged marks the task `blocked` and retains the branch — never reset to pending, never re-dispatched; OPEN is a no-op. A run is written back at most once. A missing or unauthenticated `gh` fails the landing job with a witnessed reason and never falls back to a direct push.

- **`roadmap_target_branch` on the operator registration surfaces (Task 389).** `dispatch-register_project` takes an optional trailing `roadmap_target_branch` scalar (`register_project/9`), and the `/harness/settings` create/edit form reads and writes the field (blank stays `nil`). Same-repo registrations still omit it and derive the durable branch from `target_branch`; split-repo registrations need it or durable `mark_*` writes stay local. Invalid git branch names are rejected with `{:invalid_project, {:invalid_roadmap_target_branch, _}}`.

- **Failed run detail now leads with diagnosis and recovery actions (Task 406).** The run page renders the same operator-language failure headline as the history index, states whether the implementer's branch contains retained commits, names the applicable recovery command, and keeps the raw reason behind a disclosure. Resume, escalate, re-land, delete, and kill controls now share one predicate-gated action group between the index and detail views; retained-branch copy is derived from persisted commit/review facts rather than the worktree path.

- **Coalesce-dispatch: N small same-bundle tasks as one run (Task 368).** `Harness.Dispatch.coalesce/4` (MCP `dispatch-coalesce`) takes an explicit list of task ids and runs them as ONE `Harness.Run` — one worktree, one implementer invocation carrying every member prompt, one reviewer gate, one land. The reviewer verdict records per-task outcomes so the lander advances each member's roadmap status individually against the same landing SHA; a run in which any member is not marked approved fails as a unit (no partial landing in v1). The returned `write_set` is the union of every member's `touches`/`files_to_modify`, i.e. the footprint the caller serializes the next wave against, and in-flight idempotency still holds — re-dispatching any member while the coalesced run is live returns the existing `run_id`. Harness executes the coalesce but never picks what to coalesce; that selection stays orchestrator judgment. `skills/harness-driver/SKILL.md` and `priv/includes/harness-workflow.md` document when to coalesce (small tasks sharing a bundle/surface) versus parallelize.

- **Reviewer discoveries become `proposed_tasks` proposals; the orchestrator files them post-land (Task 367).** `.harness/review.json` gains an optional `proposed_tasks` array (title, body, suggested scores/markers, evidence); `Run.Result` carries it and `dispatch-verdict_detail` exposes it after worktree teardown. Reviewer prompts/rules now instruct proposing discoveries through that array and never editing `roadmap/tasks.toml`, `roadmap/data.json`, `ROADMAP.md`, or `CHANGELOG.md` in the worktree, and run staging excludes those four paths from the deliverable commit (same mechanism as the `.harness/` exclusion) so a run diff carries only code. This closes the channel where a reviewer filing a task from a stale fork assigned colliding ids, could not see the live pending set, and made roadmap files a universal write-set overlap across otherwise disjoint waves. Harness persists proposals verbatim and files nothing — filing judgment stays with the orchestrator's own task-writing gate.

- **Lander fallback: mechanically renumber additive-only `tasks.toml` conflicts (Task 369).** When a landing rebase conflicts *only* in the roadmap render set (`roadmap/tasks.toml` plus its `data.json`/`ROADMAP.md` renders) and both sides' changes are purely additive `[[task]]` blocks, `Harness.Roadmap.TaskIdRewriter` reassigns the branch-side new ids to the next free ids on the target, re-renders via `rmap`, and completes the land. Sequential integer ids plus parallel worktrees make these collisions structural — two runs filing discoveries from the same base both claim the next id. Any non-additive conflict (edits to existing task blocks, or any code file) still retains the branch and blocks as before. String references to a renumbered id anywhere in the branch diff — CHANGELOG lines, code comments, test names — are rewritten alongside the renumber, or the land is left blocked with a report naming them; a silently broken reference is never accepted.

- **Settle-persist survives schema/DB drift — no silently lost run record (Task 370).** A settle-time `run_records` insert failure (e.g. Postgrex `undefined_column` from a pending migration) no longer drops the record: the full `%Harness.Run.LogRecord{}` spills to a durable dead-letter as safe ETF under a configurable root (`Harness.ResultStore.DeadLetter`, default `~/.harness/run_record_dead_letter/`), and `Harness.ResultStore.Replayer` — a supervised GenServer on a configurable interval (default 5 s) — retries every spilled entry against the configured store until the insert path works again. Drift is named rather than guessed: `Harness.Repo.MigrationGuard` enumerates unapplied migrations at boot and at persist-failure time, and the failure surfaces loudly through the notification sink and dashboard, not only a log line. A lander `landed_sha` writeback failure on the same run no longer crashes the landing. Mechanical throughout — harness spills, names pending migrations, and replays; applying the migration stays an operator decision.

- **Operator 'update deps' action dispatches a dep-bump through the agent-gate (Task 332).** A dashboard button and an MCP tool (`dispatch-update_deps`) dispatch a dependency-bump task per project through the normal agent-gate rather than harness mechanically running `deps.update`. The prompt embeds the Task 331 dep-freshness facts as ground truth naming what is outdated and constraint-allowed, and is built from `project.languages` through one prompt provider per ecosystem (`Harness.DependencyBump.Provider.{Elixir,Rust,Go,JavaScript}`) over a shared dispatch path. Mixed-language projects can produce one language-scoped bump task per ecosystem when the freshness facts differ; minor/patch bumps batch into one task per ecosystem while each major bump gets its own. For Elixir the prompt instructs widening an over-tight pin to idiomatic `~> x.y` instead of declaring a dep blocked, and the reviewer `check_command` for bump tasks runs the project's full suite including integration tests. Harness performs no dep update or test run itself — verification is the reviewer's.

- **Operator 'tooling baseline' action dispatches through the agent-gate (Task 335).** A dashboard button and an MCP tool (`dispatch-tooling_baseline`) dispatch a per-project tooling-baseline task through the agent-gate rather than harness editing `mix.exs`. The prompt embeds Task 334 conformance-drift facts as ground truth naming the missing deps/aliases/config for every language that has a baseline provider; languages without one are visibly skipped rather than silently treated as Elixir. The Elixir prompt instructs preferring the `vibe_kit` installer, then layering `elixir-setup` extras and wiring the `ci`/`precommit` aliases and config files. The reviewer gates that the project compiles and the newly-added gate runs green; harness installs and builds nothing itself. Shares the Task 332 dispatch plumbing rather than opening a parallel dispatch path.

- **Rust dependency-freshness provider (Task 336).** `Harness.DepFreshness.Provider.Rust` produces the same fact rows (name / current / latest / constraint-allowed) as the Elixir provider for projects whose `languages` include `:rust`, extending the Task 331/340 store, dashboard panel, and provider seam — no parallel scanner, no second panel. The `cargo outdated` mechanism is confirmed to work headlessly in a cold worktree rather than assumed, with a documented fallback. Non-Rust projects are unaffected, and harness only counts and displays the raw facts — it never auto-updates or gates on them.

- **Scheduled full-suite health-check witness per project (Task 333).** A daily Oban cron (`Harness.Cron.SuiteHealthPoller`, `0 0 * * *` on the `:cron` queue) checks out a cold detached worktree at each registered project's `origin/<target>` HEAD, bootstraps it (`deps.get`, optional `ecto.create`/`migrate` on a `_h_suite_health` partition), and runs the language-derived full suite *including* normally-excluded integration tests (`mix test.json --all --include integration`, `cargo test`, `go test ./...`, `npm test`). The raw result — pass/fail, exit code, failing-test list, base SHA, timestamp — is persisted as a witness fact in `Harness.SuiteHealthStore` (Postgres `suite_health_results`, in-memory when `repo_enabled: false`) and surfaced per-project at `/harness/health`. Strictly a sakshi sink: harness counts and displays the fact and nothing in the run lifecycle reads it — no gate, block, route, down-weight, or real-vs-flaky classifier; that judgment is left to the operator or a dispatched triage agent.

- **Run-record transcript blob retention (Task 352).** Postgres `run_records` now enforce an operator-set age bound on heavyweight transcript blobs: after each successful write, rows older than `run_records.transcript_retention_ms` (default 30 days, editable on `/harness/settings`) have only `agent_output` and `reviewer_output` nulled. The run row and every countable KPI/reviewer/facet fact column remain forever, so aggregate history is unchanged while transcript storage is bounded.

- **Antigravity is model-capable as of `agy` 1.0.10 (Task 322).** `Harness.AgentAdapter.Antigravity` now declares Google/Anthropic/OpenAI model families, threads `Invocation.model` to `agy --model`, and rejects model-less dispatches before spawn like every other model-capable adapter. Because `agy --model` silently falls back on unknown ids, the adapter validates pins against a verified catalog and `ModelAvailability` can probe `agy models` to populate Antigravity's model universe. Tests cover the model-required guard, catalog parsing, unknown-model rejection, routing brief behavior, and the `agy models` probe path.

- **False-green feedback loop for reviewers (Task 321).** A red post-merge `cold_check` now also persists `approved_then_found_red` on the approved run record, carrying the reviewer adapter/model, review facets, domains, and raw cold-check fact. `AgentKPI.aggregate_reviewer_rejections/1`, `result_store-aggregate_reviewer_reliability`, `/harness/kpi`, and `routing-brief` surface false-approval count/rate facts per reviewer/model. Harness applies no score penalty, exclusion, or prose classifier; the scout/orchestrator AI judges reviewer routing from the counted facts.

- **Post-merge cold-build witness (Task 318).** Audit worktrees are now intentionally un-warmed, so the audit AI runs the project's clean-build/check in a cold tree and reports `cold_check` (`passed`, `command`, `tail`) in `.harness/audit.json`. Harness persists that agent-written fact on the landed run record; it never shells out the build or reads an exit code. A reported red cold check files a blocked follow-up rmap task and fires a loud notification, while green is silently recorded. The audit remains post-merge best-effort: no revert, unmerge, lander re-verification, or approve/reject feedback loop.

- **Reviewer verdict contract hardened (Task 317).** Reviewer prompts now require running project checks and recording any dismissed red as structured `checks`/`concerns` facts with a reproduced mechanism. `.harness/review.json` now accepts `checks` and `concerns`; `Harness.Run.Review` parses them permissively, `LogRecord`/Postgres persist them, and approved runs with non-empty concerns or reviewer-authored `passed: false` checks surface `review_warning` in records, notifications, dispatch detail, and the dashboard without auto-blocking or classifying prose.

- **Per-run test DB isolation restores the agent-gate safety net (Task 320).** Each run now injects a DB-name-safe partition suffix into the implementer and reviewer Port env, defaulting to `MIX_TEST_PARTITION` (`tapakly_test_h_<run-suffix>` under Phoenix's default `database: "..._test#{System.get_env("MIX_TEST_PARTITION")}"` convention). `%Harness.Project{}` gains `test_db_isolation_env` for custom env names, with `false` / `"none"` as explicit opt-out for projects that manage isolation themselves. On settle, harness best-effort runs `MIX_ENV=test mix ecto.drop --quiet` from worktrees whose `config/test.exs` references the isolation env; failures are logged and never gate settle or landing. This restores the per-worktree DB provisioning lost when the 2026-06-03 agent-gate rebuild deleted `Harness.Verification` / `CheckStack`, addressing the tapakly shared-`tapakly_test` contamination first observed on task 85 at 2026-06-10 13:25:42.

- **MCP blocking tool calls stay alive with SSE keepalives (follow-up to Task 310).** A blocking `tools/call` (`dispatch-await` / `dispatch-await_runs` / `dispatch-compare` can poll up to 30 min) wrote nothing to the socket while waiting, so the MCP client's idle/read timeout tore the connection down and surfaced a bare transport error — swallowing the tool's own structured `:timed_out` envelope. When the client sends `Accept: text/event-stream`, `Harness.Dashboard.MCPPlug` now runs the tool in a supervised (`async_nolink`, so a tool crash can't take down the Bandit request process) task on `Harness.Chat.TaskSupervisor`, emits `: keepalive` SSE comment frames on a clamped positive-integer interval (default 5 s; non-positive/non-integer config falls back to the default rather than spinning), and streams the real JSON-RPC result as the terminal SSE `message` event. A client disconnect mid-wait `brutal_kill`s the streaming task but leaves the run observable via `dispatch-status`; non-SSE clients keep the unchanged synchronous JSON path. Tests cover the keepalive-then-result stream, the interval clamp, and frame ordering.

- **Run-detail tracks the verdict-recovery reviewer pass (Task 315).** When the reviewer re-prompts after a missing/timed-out verdict, the run stays in `:reviewing` but is now a *distinct* live stage: `Harness.Run` stamps a `:recovery_review` entered-at timestamp on the re-prompt and `Run.Status` surfaces the second reviewer's live `agent_os_pid` (via `active_agent_os_pid/2`) and a `:recovery_review` `agent_kind` tag (via `status_agent_kind/2`) instead of leaking the prior, timed-out pass's fields. The run-detail header relays this: the Reviewer row pulses and reads `recovery reviewer: <agent>`, and the current-stage label shows `Recovery reviewer · <duration>` clocked from the new entered-at stamp. `state_entered_at` / the timing helpers widen to `Status.state() | :recovery_review`. Counted facts only — pid, tag, and elapsed of the active pass; no verdict judged in harness code. Tests cover the stamping on re-prompt, the status field selection, and the live header render.
- **Live transcript chrome — current-activity line, last-event heartbeat, file +/- chips, turn/tool summary (Task 314).** Four count/relay additions around the run-detail transcript, all derived from the existing `@transcript_events` socket data (no backend change). `Components.transcript_chrome/1` renders a `N turns · M tool calls · K files` summary header, a pinned current-activity line that relays the newest `:assistant_tool_use` in plain language (`editing <path>` / `writing <path>` / `running <cmd>` / `calling <tool>`), and a `last output Ns ago` heartbeat. The heartbeat's arrival time is stamped in the LiveView (`last_transcript_at`) only when a `{:harness_transcript, …}` / `{:harness_transcript_events, …}` message is received, and ticks via the existing 5s `:meta_tick` — a mechanical liveness fact only, never a stuck verdict. `edited_files_live/1` chips now carry per-file `+`/`−` line deltas (or an edit count when line deltas are unavailable), accumulated by the pure `edited_file_stats/1` reducer that also backs `live_edited_files/1`. Every element counts a fact or relays the latest raw tool call — no health/stuck/progress judgment computed. Component tests cover the summary/activity/heartbeat/stat helpers; a LiveViewTest exercises the activity line, summary counts, heartbeat tick, and chip deltas on a live run.
- **Transcript legibility — fallback `:system` events coalesce into one counted, content-bearing row (Task 311).** The dashboard transcript no longer renders a content-less wall of empty `OTHER`/`unknown` eyebrow rows: consecutive fallback `:system` events (`kind: :other` / `:unknown`) and `:unknown` raw lines now collapse into a single `:system_group` block that surfaces an event count, the distinct raw `_type` values, and short truncated payload snippets (`@system_snippet_chars` cap) via `eyebrow_summary/1`, so unknown wire edges stay visible without becoming noise. A lone grouped `:unknown` with raw text degrades back to the muted `<details class="transcript-unknown">` form. The Cursor parser is also hardened: tool-call IDs now resolve through `tool_call_id/2` (`call_id` → event `toolCallId` → tool-call `toolCallId`), and `tool_call_entry/1` selects the real `*ToolCall` payload by suffix so metadata siblings (`hookAdditionalContexts`, `toolCallId`) can't shadow the actual tool name/args. Component and parser tests cover the coalesced row, the cursor round-trip with tool details intact, metadata-sibling resilience, and malformed-payload safety.
- **Run timing facts — live elapsed + per-stage durations (Task 313).** `Harness.Run.Status` and `Harness.Run.LogRecord` gain `started_at` plus a `state_entered_at` map (state → wall-clock `DateTime`); the run `gen_statem` stamps `started_at` at run start and the entered-at timestamp on each state entry (including crash-settle). The run-detail header renders a live `Elapsed` clock (driven by the existing 5s `:meta_tick`, no new timer infra), the time-in-current-stage, and per-stage duration pills from the entered-at map; settled runs show their final elapsed. `Status.from_log_record/1` tolerates the fields being absent on legacy/replayed records (nil / `%{}`, never crashes). Timestamps and durations are counted facts only — no stuck/slow/health verdict is derived in harness code. Tests cover the `gen_statem` stamping across transitions (no `Process.sleep`), `from_log_record` round-trips with and without the fields, and a live non-empty elapsed render. (Follow-up `aa47fcc` dropped the now-unreachable `maybe_capture_structured_failure` catch-all flagged by Dialyzer's `pattern_match_cov` once `data()` carried the new fields.)
- **Live run header — stage stepper + active-agent indicator + live token counter (Task 312).** The run-detail `<dl>` replaces the bare `<dd>{state}</dd>` with a horizontal `stage_stepper` rendering `Harness.Run.Status.state` as a pipeline (dispatched → running → committing → reviewing → done/failed; `:recovering`/`:held` appear only while the run is in them; landing/audit are post-settle workers, not stages). The agent active in the current stage (implementer while `:running`, reviewer while `:reviewing`, recovery while `:recovering`) is distinguished with the existing `cf-live-dot` pulse, and the live token total now follows the active stage's agent so a reviewing run parses the reviewer's stream. Pure render of state + counted token facts; nothing judged. LiveViewTest covers each state's stepper position, the active-agent marker tracking state, and a non-`—` token total.
- **`warm_paths` on the project-authoring surfaces (Task 309).** The per-project `warm_paths` list (seed gitignored worktree inputs, Task 252) is now settable from both authoring surfaces, not just `ProjectRegistry.upsert/1`: `Harness.Dispatch.register_project/8` (`dispatch-register_project`) gains an optional trailing `warm_paths` `:value` arg (default `[]`), and the `/harness/settings` project edit/create form renders a `warm_paths` textarea (newline/comma-split, blank-trimmed via `parse_warm_paths/1`, prefilled from the existing project). `preserved_project_attrs/1` no longer carries `warm_paths` since the form now supplies it. Driver skill + `register_project/7→/8` arity references updated. Tests cover the dispatch arg, the form round-trip, and the parser.
- **CodeSearch warm DuckDB server — per-query boot/teardown removed (Task 308).** A new long-lived `Harness.CodeSearch.Server` GenServer (supervised in `Harness.Application`) owns one QuackDB server plus one dynamic Ecto repo per index key and executes query/index functions inside its mailbox, serializing access to the single DuckDB connection while skipping the ~per-query process boot the previous `with_repo`/`with_dynamic_repo` path paid. The Exograph index handle is cached on the resource and reopened only when missing; `rebuild_index` closes the cached resource before clearing DuckDB files. `definitions/3` gains an all-definitions path (empty `name`) backed by a direct SQL query, and both the source-fact and all-definition results are mtime-keyed ETS caches. Project-explorer latency drops from ~800 ms to sub-150 ms on warm queries. Fake server/repo test doubles cover resource reuse, stale-index rebuild, and cache freshness. (Dialyzer dead-`nil`-branch in `skip/2` cleaned up in follow-up review commit b400c1a.)
- **Bare `/harness/projects` aliases the explorer index.** The dashboard router now maps the bare `/harness/projects` path to `Harness.Dashboard.Live.ProjectExplorer` `:index` (alongside the existing `/harness/projects/explore`), so the path no longer 404s. ProjectExplorerTest covers the aliased landing.
- **Project explorer reachable from the navbar (Task 305).** The dashboard navbar now links to the project-structure explorer (`/harness/projects/explore`), and a new name-less index route renders the explorer for the first registered project (or the no-projects empty state when none is registered) so the link lands somewhere useful without a project in the URL. Follow-up to the explorer LiveView (Task 303). ComponentsTest covers the navbar link; ProjectExplorerTest covers the name-less landing (first-project default + empty-state degrade).
- **Dashboard project-structure explorer (Task 303).** New read-only `Harness.Dashboard.Live.ProjectExplorer` LiveView at `/harness/projects/:name/explore` lets an operator browse a registered Elixir project's structure via `Harness.CodeSearch`: a project selector lists modules and their defs/defps (capped at 500), and selecting a symbol drills into its callers/callees (capped at 100 each). Display-only, no mutation — the operator analogue of the structural search the reviewer/audit agents get via CodeSearch (Task 302). Non-Elixir projects, unknown projects, and an unavailable Exograph index each render a clear empty-state explaining why rather than erroring; the URL syncs on project select. Matches the existing dashboard tokens/components. LiveViewTest coverage for mount, project select, symbol drill-down, and the empty-state paths.
- **Structural code-search facts over registered Elixir projects (Task 302).** New `Harness.CodeSearch` descripex surface builds and caches an Exograph DuckDB index (under `~/.harness/code_search`, staleness-gated by source mtime) and returns fact-only locations for `refresh`, `definitions`, `callers`, `callees`, and `duplicates` (ExDNA fragments). All five are exposed as Chat/MCP tools via `Harness.Manifest`. Fact-only by design — agents decide what the locations mean. Gracefully `:skipped` for non-Elixir projects or when Exograph/QuackDB/ExDNA are unavailable; an `ExAST`-based AST fallback answers definition/call-edge queries when the index returns nothing. `exograph` (plus its `hammer`/`phoenix_iconify`/`volt`/`dune` companions) added as a `dev`/`test`-only, `runtime: false` dependency. Unit coverage for the query surface, fallback paths, skip behavior, and index lifecycle.
- **Run-detail page readability: newest-first transcript, jump-nav, compact header (c3ada3b).** `/harness/runs/:run_id` now renders transcript blocks newest-turn-first (grouping stays chronological so tool_use→tool_result pairing is preserved; only the resulting blocks reverse), so reading lands on the latest activity without scrolling to the bottom. A sticky `.run-detail-nav` jumps between Run info / Task / Changed files / Transcript; low-signal run metadata (OS pid, reason, worktree path) is tucked behind a "Run internals" disclosure; the transcript flows with the page (no scroll-within-scroll trap). The jump-nav and `scroll-margin` tokens are shared with the KPI page. LiveView tests cover the new markup.
- **Agent KPI ledger split to `/harness/kpi/agents` (Task 298).** The per-agent ledger (including dynamic reviewer-rating columns) now lives on its own dedicated page as a transposed matrix: metrics are row headers (scope=row, sticky), one column per agent, stable busiest-first column order by run count (no interactive sort — reordering columns reads worse than a deterministic order). `/harness/kpi` remains the overview with fleet headline stats and secondary KPI sections, links through to the full ledger, and the new ledger page links back. LiveView tests cover the new route, empty state, navigation, and transposed matrix rendering. (Transpose polish landed immediately after as ca1e0ac.)
- **Blocking multi-run await: `dispatch-await_runs` MCP tool (Task 289).** `dispatch-await_runs(run_ids, timeout_ms \\ 1_800_000)` blocks the caller until every listed run id (sourced from dispatch-task, dispatch-bundle, supervisor-list_runs, etc.) has settled, returning `{:ok, [%{run_id, state, reason, review_verdict}]}`. Terminal runs keep their `:done`/`:failed` state and verdict; unknown ids surface `:not_found`; still-running ids surface `state: :timed_out, reason: :await_timeout` (the runs are *not* cancelled and remain observable via `dispatch-status`). Complements single-run `dispatch-await`; 250 ms poll, bounded by the caller's timeout. Unit coverage for already-settled, not-found, and Oban in-flight timeout-marker paths.
- **Settled witness event + FileSink for orchestrator wakeup (Task 294).** `Harness.Run.settle/2` now emits a `:settled` `Notification.Event` (payload is the compact map from `Dispatch.summarize_result/1`, same shape `dispatch-await` returns) for every terminal run (`:done` / `:failed`, including approved, review-rejected, timed_out etc.). `Harness.Notification.FileSink` (new) appends one JSONL line per event (ts + type + ids + outcome + summary) to a configured path (default `~/.harness/settled.jsonl`); unconfigured or blank path is silent no-op. Registered via `:notification_sinks` list alongside `CommandSink`. Both the event emission and sink are failure-isolated. `Event.summary/1` handles `:settled`; driver pattern (tail the jsonl on wake) added to `skills/harness-driver/SKILL.md`; design doc status refreshed. New unit coverage: Event settled summaries, FileSink configured/unconfigured/malformed-path, Run settle firing the witness (matching summarize projection for done+failed). Complements the pull `dispatch-await_runs` (289) for fire-and-forget orchestrator use.
- **KPI dashboard polish + JS/TS capability domains.** `/harness/kpi` now has fleet headline stats, section jump-nav, proportion bars for rate columns, and horizontal scrolling for the wide dynamic-rating ledger. `Harness.CapabilityDomain` also pre-registers `:javascript` and `:typescript` so rmap domain tags survive the existing `String.to_existing_atom/1` path instead of collapsing to `:untagged`. LiveView and capability-domain tests cover the new presentation and domain round-trip.
- **Run show page: render the focused run's roadmap task details (Task 295).** `/harness/runs/:run_id` now renders a "Task" section (title, optional D score, marker pills, acceptance-criteria list, collapsible full body) sourced by a live read-only `Roadmap.ingest/2` (project resolved from the run's Status via ProjectRegistry). Graceful degradation to no section (nil `task_item`) on blank/missing task id, unregistered project, or drifted task id — a roadmap read never crashes the page. Reuses existing `.field` / `.config-pill` markup and adds minimal `.task-*` tokens; each sub-block is conditional. Backfill record + targeted `load_task_item/2` nil-path tests in live_test.exs.

- **Write-set serialization for `dispatch-bundle` and cron ready-set (Task 292).** Tasks whose `touches ∪ files_to_modify` intersect are no longer fanned out together; `Harness.Dispatch.WriteSetPlan` produces collision-free waves and a `collisions` report. `dispatch-bundle` enqueues and returns only the first wave under a new `serialized: %{waves: [[id]], collisions: [...]}` shape; the poller applies the same plan to its autonomous ready set and logs overlaps. Updated the bundle API description, `roadmap-ready` semantics, harness-workflow.md, and harness-driver/SKILL.md. New unit + bundle collision integration tests. Directly mitigates same-file/same-function rebase conflicts that the resolver cannot auto-reconcile.

- **Lander resolver same-function conflict excerpts + clarified reland contract (Task 293).** `Resolver.build_prompt` now supplies authoritative `<<<<<<<` marker excerpts (with 4 KiB truncation) from the conflicted files and explicit guidance for same-function/same-list/registration cases to "keep every added...". `Resilience` extracts `conflict_repair_reason/2` (detailed operator repair steps) used by both autonomous `conflict_retain` and `manual_reland_conflict`; the latter now consistently witnesses the full reason. Review commit (d61d25d) recorded the 2026-06-15 ccxt-distill root cause and "manual reland still invokes resolver once" contract in the Resolver moduledoc. Added resolver tests for excerpts, truncation, no-resolver, and prompt content; resilience and lander tests updated. No behavior change to happy-path land or recovery verbs.

- **Dashboard `/harness/roadmap` enriched beyond the 4-column rollup (Task 288).** Each project row is now expandable to a read-only planning drill-down: next pending task (id + title + optional eff), blocked tasks with `blocked_reason` text, and dispatch waves (ready tasks grouped by `dep_layer`). Data is pulled exclusively through the existing `Harness.Roadmap` (next_bundle/list/ready) + `RoadmapSummary` structured surfaces (with the same Application test seams as the rollup); row expansion toggles in-memory facts only (no click-time shell or PubSub). The 30 s `:roadmap_tick` and cold-path contract are unchanged; the view renders rmap facts only (no agent routing, bespoke scoring, or judgment). LiveViewTest coverage for no-projects, rollup row, empty planning states, and populated next/blocked/waves. Follow-up to the prior extraction of the 4-col table to its own page.

- **ProjectRegistry.upsert/1 with live Oban queue scaling (Task 283).** Replace-or-insert registration: updates the in-memory registry, persists the row when `:repo_enabled`, and ensures/scales the project's Oban queue (honoring `concurrency_cap`, default 1) without restart. `dispatch-register_project` remains the scalar create path; upsert is the foundational edit surface for the phase-20 Postgres-only project configuration direction (tasks 284/285 to surface flat edit + dashboard). `ProjectRegistry.lookup`/`list` remain the single landing-overlay read boundary; config seeds missing persisted rows on first boot.
- **Dashboard: concurrency_cap editor + project register/edit/unregister form (Task 284).** Closes the last per-project config surface holes. New `Components.project_settings_card/1` (quick cap-only rows + full edit/create form) rendered on `/harness/settings`; `SettingsLive` handlers `set_concurrency` / `save_project` / `unregister_project` route through `ProjectRegistry.upsert/1` (and `unregister/1`) so Postgres is always the source of truth. Edit forms preserve non-edited fields (landing_policy, reviewer, warm_paths, pollution_allowlist); name is identity (locked in edit rows). Tests cover render, create, edit (including blanking cap), unregister.
- **Retire config/dev.local.exs (Task 285).** `config/dev.exs` reduced to bare `import Config`; `config/dev.local.exs.example` deleted (replaced by tracked `priv/repo/seeds.exs.example`). `.gitignore` now ignores `/priv/repo/seeds.exs`. `mix.exs` aliases: `ecto.setup` runs the seed when present; new `harness.seed` alias. `runtime.exs` gains `HARNESS_RUN_MEM_THRESHOLD_GB` env override (replaces old local 18 GB tuning). `ProjectRegistry` adds `warn_shadowed_config_projects/0` (emits at boot when `:projects` present under repo_enabled) + `configured_project_entries/1` thin accessor, and still supports config seeds for non-persisted or first-boot import. Docs (CLAUDE, driver skill, playbook, README, config comment) and regression test updated. `mix harness.seed` (and ecto.setup) are the run-to-apply paths; dashboard/IEx are the live paths.
- **One-call routing brief for task-writer agents (Task 266).** New `Harness.Routing` descripex surface exposes `routing-brief`, a JSON-safe MCP/chat read that joins roster facts, model availability/blocks, legacy capability cells, and per-agent KPI rollups per `{agent, model}`. Every metric cell carries `n`; missing domain cells surface `n: 0` / `explore_candidate: true`; blocked model pairs are annotated with reason/source. The brief intentionally returns raw facts only — no winner, ranking, route, weighted score, or recommendation — and the driver docs now name it as the single assignee+model fact source beneath `dispatch-recommend`.
- **Operator read-state + MCP self-description tools (Task 262).** New `Harness.Agents`, `Harness.Autonomy`, and `Harness.Describe` descripex surfaces expose JSON-safe facts over MCP/chat: agent install/availability/enablement/reviewer eligibility/model pins, ordered reviewer slate, cron autonomy status, config schema/effective values with secret redaction, and live tool catalog/schema self-description. `Harness.Config` now contributes `config-list` / `config-get`; `Harness.Manifest.describe_tool/1` is the shared resolver behind both `describe-tool` and `Harness.Chat.Tools`, keeping dispatch and self-description on one catalog.
- **Discovery filing stage: implementer/reviewer/audit agents file follow-ups via `rmap new` (Task 251).** `Harness.RmapPath` ensures the owned sibling `rmap` CLI is on PATH inside isolated worktrees (even under scrubbed `env: %{"PATH" => ...}`) for implementer, reviewer, and audit runs. The reviewer prompt and audit prompt now instruct agents to file genuine follow-ups with `rmap new --from-stdin --roadmap-path <path>` (TOML `[[task]]` fragment) instead of TODO comments or prose notes; harness itself decides nothing and reads nothing back. Canonical operational rules updated for implementers; tests cover PATH injection and rmap-parseability. Concurrent discovery filings are handled by the existing lander/rebase + Resolver path. Pure mechanical substrate + framing.
- **Per-project `warm_paths` seed gitignored worktree inputs (Task 252).** `%Harness.Project{}` carries a `warm_paths` list of repo-relative directories (persisted in Postgres via migration `20260611120000`); `Harness.Worktree.warm/2` CoW-clones them from the parent checkout into fresh worktrees alongside the global defaults (`deps`, `_build`, `priv/plts`). Run worktree creation passes `project.warm_paths` so projects with load-bearing gitignored inputs (e.g. extractor `source/` corpus) don't cold-regenerate during implementation/review; audit worktrees are intentionally cold as of Task 318.
- **Per-agent default model, operator-configurable (Task 256).** A free-text `{:agent_model, agent}` `:string` Config entry per implementer agent (`Config.agent_model/1`) fills the gap between a task's explicit `model` pin and the agent CLI's ambient default. Implementer precedence is now task `model` → `{:agent_model, agent}` → CLI default (`requested_model` init off `item.agent`); the reviewer — which has no task-pin axis — draws its model solely from the per-agent default for the selected reviewer adapter's agent (`Run.reviewer_model/1`; an unregistered adapter → nil → ambient). A new "Agent models" settings card (`/harness/settings`) edits the values live, reusing the `set_config` event (blank clears to the agent default); `:string` entries route to this card, not the number card. Model ids are unvalidated (they churn — verify against the agent's `--list-models`). An agent outside the schema resolves to nil rather than raising, so a new adapter degrades to the CLI default instead of crashing a run. Task 255 (per-role reviewer override — implement-cheap / review-strong on one agent) builds on this.
- **`/harness/kpi` pivots the per-agent ledger by task-facet (Task 225).** Below the flat fleet-wide tables, the same per-agent facts are grouped by the reviewer-assigned `review_facets` (the routing KEY from Task 224) via `Harness.CapabilityScore.group_by_facet/1`: one card per facet showing each agent's approve% / first-try% / reviewer-quality / mean-tokens / cost-to-green — "who is best at THIS kind of task?", not just fleet-wide. A facet-pill bar filters to one group; the unfaceted bucket always renders. Beside each fact ledger the **scout's written verdict** (`CapabilityScore.read_assessment/1`, Task 216) renders — winning agent + plain-prose reasoning, with the winner's row highlighted — so facts (counted) and AI-written meaning (who to use) sit side by side. The page never recomputes a routing verdict from the numbers (THE MANTRA); a facet with no assessment shows "no scout verdict yet".
- **Shared operator flash + ephemeral settings notice (Task 210).** Dashboard notices refactored to a single `Harness.Dashboard.Components.operator_flash/1` (persistent runtime state like the no-op settings-store banner + transient `{kind, msg}` from LiveView events). Mounted once in `page_shell`; all LiveViews (dashboard, settings, etc.) now route feedback through it. The "Settings are ephemeral" warning is the canonical persistent notice when `SettingsStore.configured() == false`.
- **KPI + ResultStore surface for self-heal recovery facts (Task 235).** `recovery_attempts`, `recovery_outcome`, `recovery_repaired`, and `recovery_token_usage` (persisted by Task 229) are now rolled up in `AgentKPI` and exposed via ResultStore aggregates and the `/harness/kpi` dashboard. Tests the v0_14 hypothesis with observable facts only; no new judgment in harness.

### Changed

- **ExSlop recommended checks are now in the explicit Credo enabled list (Task 402).** `.credo.exs` appends `ExSlop.recommended_checks/0` instead of registering the plugin with none of its checks active. Pre-existing findings (literal `length/1` comparisons, dual atom/string key access, identity `case`, `Path.expand(priv)`, narrator docs) were fixed at source rather than suppressing the plugin.

- **KPI settlement refreshes are coalesced and bounded (Task 358).** `/harness/kpi` now batches a burst of `:harness_run_settled` events into one deferred aggregate refresh per LiveView, then reopens the window for later settlements. The record-derived review-stuck and recovery aggregates read only the 1,000 newest runs instead of scanning the full ledger; tests pin both the refresh lifecycle and query limit.

- **Settings reads are cached and model-catalog probes revalidate out of band (Task 404).** `Harness.SettingsStore` now fronts persistent settings with a write-through ETS cache, preserving a completed `put/2` ahead of an older in-flight fetch. Stale model catalogs are served immediately while a deduplicated background task probes the agent CLI, so `/harness/settings` ticks no longer block on synchronous catalog commands. The `repo_enabled: false` no-op path remains uncached.

- **Adapter subsystem extracted to `harness_agent_adapter` (Task 397).** `mix.exs` takes the ZenHive git dependency; `lib/harness/agent_adapter.ex` and `lib/harness/agent_adapter/` (2,549 lib LOC) plus the moved tests (2,768 LOC) are deleted. The package kept the `Harness.AgentAdapter.*` namespace, so harness call sites compile unchanged. Agent process timeouts (`total_timeout` / `idle_timeout` / `progress_timeout`) now live under `config :harness_agent_adapter, :run` so `:harness, :run` can stay owned by `Harness.Run`'s lifetime/memory guards; the dashboard timeout card still writes `:harness, :run` and Run forwards those values as Driver opts. Test doubles moved to `Harness.AgentAdapter.Testing.*`. The extracted package already carries the 722f97d `cursor-` family prefix (`cursor-grok-4.6-*`).

- **`anubis_mcp` 1.14.0 → 2.0.0 (Task 384).** `mix.exs` constraint raised from `~> 1.6` to `~> 2.0`. Confirmed against the 2.0.0 source that Streamable HTTP, `should_start?/1`, the macro-generated `child_spec/1`, and persistent_term session config are unchanged; harness never used the removed HTTP+SSE transport, never pinned a protocol-versions floor, and never emits resource/blob content, so no `lib/` or test changes were required.

- **`Harness.Run` gen_statem decomposed into per-state satellite modules (Task 353).** `run.ex` went from 2,890 lines — the largest file in the codebase by nearly 2× — to 617, with each state's event clauses moved into a `Harness.Run.States.*` module (`dispatched`, `running`, `committing`, `recovering`, `reviewing`, `held`, `done`, `failed`) called from thin state-function delegators. The gen_statem callback mode, state set, and event surface are unchanged; the diff is a pure mechanical relocation with no new judgment or classification logic, continuing the satellite pattern the module already established (`Run.Recovery`, `Run.Review`, `Run.Result`, `Run.Status`, `Run.Reflex`, `Run.RetryPolicy`). Maintainability debt, not a bug — the 2026-07-06 cross-cutting review found zero correctness defects in this subsystem.

- **`Harness.Run.Actions` decomposed by lifecycle concern (Task 357).** Task 353's extraction left the shared lifecycle helpers concentrated in `Run.Actions` at 2,575 lines — the codebase's new second-largest file and the same maintainability class the prior decomposition targeted. Actions is now 197 lines, split along its internal seams into `Harness.Run.Actions.{Worktree,Reviewing,Recovery,Settlement,Control,Discernment,Transcript,Timeouts}`, which the `States.*` modules import directly. Behavior-preserving and pure relocation, as with 353: no state, timeout, or gen_statem surface change.

- **Reach smell findings triaged and cleaned up (Tasks 337, 338).** Each Reach-flagged bare rescue now names the exception modules it intentionally handles, or was refactored so no catch-all is needed — unexpected exceptions are no longer converted to success-shaped returns. The `capability_score.ex` `Map.keys/1 |> Enum.filter` pattern iterates the map directly as `{key, value}` pairs without behavior change. The `run.ex` `scrub_github_auth_env/1` `Map.put` is recorded as a Reach false positive and left as a map: it writes `false` as a semantic value in the caller-controlled Port env contract (`%{var => value | false}`, `false` = scrub, Task 25), not as a membership set. Separately, every repeated map-shape finding from the 2026-06-30 scan was classified as shared contract, local UI literal, external payload, or transient construction data; structs were introduced only where they reduce real drift risk and match existing boundaries, and shapes intentionally kept as maps carry a narrow suppression or explanatory comment at the site so future runs see them as triaged rather than rediscovering them as untriaged debt.

- **`exograph` tracks the hex release line (`~> 0.9`) instead of a pinned GitHub SHA.** The fix that forced the GitHub HEAD pin now ships in hex `0.9.x`, so `mix.exs` drops the `github:` dep along with the explicit `hammer` / `phoenix_iconify` / `dune` dev/test deps it required — those are now pulled transitively as optional exograph deps. Dev/test-only (`runtime: false`); no runtime surface change.

### Security

- **Loopback MCP requests and GitHub-source clone URLs are guarded (Task 403).** `/harness/mcp` rejects browser requests whose `Origin` is not HTTP(S) loopback before either session creation or direct tool dispatch. `Harness.Project.Source.Github` accepts only HTTP(S), SSH, `git://`, or scp-style `git@host:path` clone addresses, rejects leading-dash operands, and passes `--` before the URL and destination so Git cannot reinterpret either as an option.

- **`bandit` 1.12.4 → 1.12.5.** Hex 1.12.5 is the fix for `EEF-CVE-2026-74836` (HIGH) and `EEF-CVE-2026-75484` on 1.12.4. Same lock bump also took `phoenix` 1.8.12, `phoenix_live_view` 1.2.10, `descripex` 0.13.0, and `ex_unit_json` 0.6.1.

- **Mountable-consumer auth boundary documented (Task 363).** Endpoint and Router moduledocs, plus `skills/harness-driver/SKILL.md`, now state that harness ships no authentication for the dashboard, Oban Web, or `/harness/mcp`. That is safe only at the standalone endpoint's default loopback bind; a consumer mounting these routes in a non-loopback or public Phoenix endpoint must put its own auth in front of both the browser pipeline and the separate MCP forward. No auth plug was added.

- **ETF payload decoding hardened with `binary_to_term(payload, [:safe])`.** `Harness.ProjectRegistry.Persistence`, `Harness.ResultStore.Postgres`, and `Harness.SettingsStore.Postgres` now decode persisted Erlang terms in `:safe` mode, so a tampered or corrupt row can't create new atoms or resource-embedding terms during decode. Malformed payloads still degrade to `{:error, :invalid_term}` through the existing `ArgumentError` rescue.

### Fixed

- **Worktree CoW clone picks the flag by OS, so Linux warm copies actually reflink (Task 410).** `Worktree.clone_copy/2` shelled out to `cp -cR` — Apple's clonefile flag, which GNU coreutils rejects outright, so every Linux warm copy fell through to a full `File.cp_r` byte copy no matter what the filesystem supported. The flag is now chosen from `:os.type()`: `-c` on Darwin, `--reflink=auto` on Linux (auto-degrades on a filesystem without reflink rather than failing). `File.cp_r` remains the fallback for an unknown OS, a rejected flag, or a raising `System.cmd`, so correctness never depends on the CoW path. Measured on the XFS `reflink=1` deployment volume after the fix: an 84 MB `deps/` tree clones in 0.05 s for a 3 MB `df` delta. The regression asserts the chosen flag per `:os.type()` without shelling out — the previous suite passed with the defect present because it only compared the copied tree's contents, which the fallback also satisfies.

- **Reviewer verdict artifacts are fenced to one invocation (Task 393).** Harness removes `.harness/review.json` before every reviewer spawn and requires each verdict to echo the current run id and review-attempt number; an identity mismatch follows the existing missing-verdict recovery path. Reviewer and recovery prompts also label truncated implementer transcripts with the elided and total byte counts.

- **The full project gate is green again (Task 401).** The duplicated Oban dispatch-insert path in `Harness.Run.Worker` is one helper with regression coverage for single, coalesced, conflict, success, and error outcomes. Four Dialyzer dead-clause warnings were resolved at their stale contracts without ignores, and offline worker coverage rose above the required 80% tier; the zero-clone gate and full `mix ci` pass again.

- **Daily cron schedules honour the operator timezone.** Oban's Cron plugin defaulted to `"Etc/UTC"`, so `SuiteHealthPoller`'s `"0 0 * * *"` fired at 08:00 in UTC+8 — inside the working day for a full-suite sweep meant to run overnight. `config :harness, :cron_timezone` (default `"Asia/Kuala_Lumpur"`) plus `tzdata` as the Elixir time-zone database make midnight mean the operator's midnight.

- **Durable roadmap writes now target the repo that holds `roadmap_path`, not `source` (Task 378).** `mark_*` commits were pushing `tasks.toml` into the code repository whenever `roadmap_path` and `source` diverged (the bourse public-client / private-workbench split). Writes now use the Git repo containing `roadmap_path`, with an explicit `roadmap_target_branch` (or the code `target_branch` only when both paths are the same repository). Unresolvable repo/branch pairs fall back to a local rmap write instead of guessing a push target.

- **Model-catalog overlay no longer hides new builtin ids after the first operator selection.** `catalog_universe/1` now merges the builtin seed unconditionally (not only as a no-static-catalog fallback), so a newly added id such as `claude-opus-5` still surfaces as an unselected universe entry. Antigravity's leftover literal `@known_model_ids` allowlist — which blocked live `agy --model` ids the hardcoded catalog had not enumerated — is gone; model support is gated once, by family prefix, in `AgentAdapter.validate_model/2`.

- **Postgres result store read path failed the whole query on one undecodable row (Task 365).** `ResultStore.Postgres` atomized jsonb keys on read, so a single row referencing an atom not loaded in the current BEAM made `list_run_records/0-2` — unfiltered and every filtered variant — return `{:error, %ArgumentError{message: "... not an already existing atom"}}`, taking the `result_store-list_run_records` MCP tool and the whole run ledger down with it (observed 2026-07-14 against the live dev BEAM). Row decode is now tolerant like the File store: every decodable record is returned, and skipped or degraded rows surface as one aggregated `Logger.debug` line per scan rather than a per-row warning or a whole-query error. Pinned by a real-Postgres regression test that inserts a row whose jsonb references an unknown atom-like key and asserts healthy siblings still come back.

- **Postgres result store silently ignored `:task_id` and `:landed_sha` filters.** `ResultStore.Postgres.apply_filters/2` only translated `run_id`/`batch_id`/`agent`/`adapter`/`verdict`/`project_name`, so `list_run_records` with `task_id:` (the recovery lookup `Run.Worker.recoverable_run_record/2`) or `landed_sha:` (post-merge `Audit.persist_cold_check/4`) returned every row for the project and leaned on downstream Elixir filtering — a Postgres-only divergence from the Memory backend, which matched generically all along. Filter translation is now table-driven over the string-equality columns (`run_id`, `batch_id`, `project_name`, `task_id`, `task_fingerprint`, `landed_sha`), and `Audit.persist_cold_check/4` scopes its query to the single `landed_sha` row (keeping `include_transcripts: true` so the re-write preserves blobs). Adds a `run_records` lookup-index migration (`task_id`, `landed_sha`, `verdict`, `reviewer_adapter`) and a `ResultStoreContract.assert_scoped_filters/1` regression run against both backends.

- **Two reviewer-gate trust holes from the 2026-06-20 audit (Task 319).** (1) `Harness.Lander.enqueue/1` (the `dispatch-reland` path) loaded the run record by `run_id` and ff-pushed `harness/<run-id>` to the target with no check that the run was reviewer-approved — an operator/orchestrator could reland a `reject`/`:failed` run, pushing un-approved work with zero re-verification. It now asserts the loaded record settled `:done` with `verdict: :approve` (mirroring the auto-land `reason: :approved` gate); a non-approved reland is refused with `{:error, {:not_approved, %{state, verdict}}}` and enqueues nothing. The auto-land path was already correctly gated — only the manual reland was missing the guard. (2) The fake reviewer/codex test doubles write `.harness/review.json` relative to the Port cwd; a test that misconfigured that cwd could leak an auto-`approve` verdict file into the main checkout root (one was found there on 2026-06-20). `Harness.RunCase` now guards every test with an `on_exit` that removes any repo-root `.harness/review.json` the test leaked and fails loudly. Tests cover the reland guard (refuses `:reject`/`:failed`, re-lands an approved run) and the leak guard runs clean across the RunCase suite.
- **`dispatch-bundle` honors each task's pinned `assignee` and gates `depends_on` within the wave (Task 316).** The bundle path resolved a single adapter for the whole wave and routed every task to it, ignoring per-task `assignee` pins, and `WriteSetPlan` only deduped on write-set overlap — so a task that `depends_on` another still-pending task in the same bundle could be dispatched alongside its unmet dependency. Now `Harness.Dispatch.bundle/3` filters the wave through `dependency_ready_tasks/1` (dropping any task whose `depends_on` names a non-`done` task in the set) before planning, and `ingest_bundle_task/3` resolves the adapter per task from its `assignee` (falling back to the supplied adapter for blank/`human`), pinning each item's effective model to that adapter (`effective_model_for_adapter/3` — keeps the task's `model` only when the resolved adapter supports it, else the per-agent default). The requested model is threaded through Oban via `Batch.dispatch(..., persist_requested_model: true)` → `Run.Worker` so a cross-agent bundle dispatch carries the right model. Tests cover per-task assignee routing, depends_on gating, and the model-arg threading.
- **`StatusView.describe_reason` no longer crashes the dashboard on a `{:unavailable, agent, model, opts}` settle reason.** The 4-tuple settle reason emitted by a blocked-model reviewer/dispatch rejection had no matching `describe_reason/1` clause, raising a `FunctionClauseError` that took down the run-status view. Added a clause that renders `<agent> model <model> unavailable (<available ids | none available>)` plus a defensive `inspect/1` catch-all so any future reason shape degrades to a string instead of crashing. `@spec` widened from `Result.reason()` to `term()` (the unused `Result` alias dropped). Tests cover the new clause and the fallback.

- **MCPPlug `direct_post` no longer returns an `id:null` parse error after the endpoint drains the body (follow-up to Task 310).** The dashboard endpoint runs `Plug.Parsers` (`:json`) before forwarding to `Harness.Dashboard.MCPPlug`, so the raw request body is already drained — the earlier `direct_post` re-read it, got `""`, and answered every session-bearing request (`tools/list`/`tools/call`/`ping`) with `{"error":{-32700},"id":null}`, which MCP clients reject (error `id` must be string|number, never null), breaking `/mcp`. The plug now trusts the parsed `conn.body_params` via a new `fetch_message/1`, falling back to `read_body/2` only when mounted without an upstream JSON parser. Regression test mirrors the endpoint's `Plug.Parsers` step and asserts a session-header `tools/list` returns the tool list with the correct `id`, not an `id:null` parse error.
- **`dispatch-await` attach-to-in-flight no longer wedges the MCP transport — read tools stay responsive (Task 310).** A `dispatch-await` that attached to an already-running `{project, item_id}` ran inside anubis's per-session single-flight queue, so its long poll blocked the queue: the await itself never returned the documented structured `:timed_out` summary (the MCP transport deadline fired first), and concurrent read-only tools (`dispatch-status`, `supervisor-list_runs`) starved behind it. New `Harness.Dashboard.MCPPlug` fronts the `/harness/mcp` forward: session-creation POSTs still go to the anubis StreamableHTTP plug, but session-bearing initialized tool requests (`ping`/`tools/list`/`tools/call`) dispatch directly to `Harness.Dashboard.MCPServer` in the Plug request process, so each request runs concurrently and `dispatch-await` honors `timeout_ms` by returning the structured `:timed_out` map as a normal tool result. Regression test dispatches a faked in-flight run, awaits with a short `timeout_ms`, and asserts the structured `:timed_out` summary returns while concurrent `dispatch-status`/`supervisor-list_runs` on the same session respond promptly.
- **Cron poller suppresses re-dispatch of a task whose adapter or model is unavailable (Task 304).** The autonomous ready-set path now gates each routed task through `ensure_adapter_available/2` + `ensure_model_available/4` before enqueue: a task whose resolved adapter has no available agent, or whose effective model (task `model` when it matches the task's assignee, else the per-agent default) is blocked/unavailable, is logged at info as a dispatch suppression and skipped instead of being enqueued and bounced. Closes the churn loop where the poller re-woke the same un-dispatchable task every cron tick. The ready-set projection now also carries `model` so the model gate sees the task's pin. Poller tests cover the adapter-unavailable and model-unavailable suppression paths.
- **`dispatch-await` attaches to an in-flight run instead of duplicate-dispatching.** `Dispatch.await/5` now routes through the same Oban-guarded `enqueue_start/4` path as `dispatch-task`, so an await for a `{project, item_id}` already running attaches to the existing run (the unique guard returns its run_id) rather than starting a second concurrent run, then polls `status/1` to settle and rehydrates the rich verdict summary (verdict/report/ratings + diff sizes) from the persisted record. Removes the bespoke direct-start + mailbox-receive path (`start/5`); the subscriber-push mechanism remains for other callers. Terminal-but-unreadable and never-persisted ("vanished") runs degrade to a status-snapshot summary. `dispatch_test.exs` updated for the poll/attach path.
- **Run gen_statem survives BEAM code reload / node restart during review (Task 299).** A hot code reload or BEAM restart while a run is in `:reviewing` (or `:recovering` / `:held`) can produce a classic `:undef` (or `:function_clause`) on the state callback (observed on the `transcript_chunk` :info path). `Harness.Run.terminate/3` now classifies such crashes in the recoverable states via `crash_settle` + `normalize_crash_reason` as `{:run_crashed, {:code_reload, state, detail}}`, persists a minimal failed `Result` record (so the failure is visible in ResultStore/KPIs without digging Oban), finishes the worktree, and notifies the subscriber. The `Run.Worker` guards `revert_to_pending` so a recoverable crash with a retained `harness/<run-id>` branch leaves the task `in_progress` (recover via `dispatch-rereview`, not a fresh implementer dispatch); a warning is logged. Dedicated regression test (exact `reviewing/3` + transcript_chunk undef) plus a negative test proving a live `transcript_chunk` message does not crash on a loaded module. Added operational warning + recovery contract to `docs/dogfooding-workflow.md`. Dupe list of recoverable states between Run and Worker noted as follow-up (filed Task 300).

- **Consolidate `@recoverable_code_reload_states` to single source of truth in `Harness.Run` (Task 300).** `Run` now defines the list (with updated comment) and exposes `recoverable_code_reload_states/0` (internal, `@doc false`); `Run.Worker` derives its compile-time guard constant from the function call (Task 300). Cross-references and comments updated in both modules. No behavior change.
- **list_available_models distinguishes 'no catalog' vs 'probed-but-none-selected' (Task 301).** `list_available_models/2` now returns three `catalog_status` values ("available" | "probed_none_selected" with `universe_count` | "unavailable") while keeping the legacy `catalog_unavailable` boolean for backward-compat. New private helper + three targeted unit tests (static-selected, probe-cache-but-nothing-selected, no-universe-at-all); `api/0` returns description expanded. Internal dispatch paths (`list_available/1`, `catalog/1`) and `routing` consumer unchanged.

- **MCP StreamableHTTP transport timeout now matches blocking dispatch tools (Task 296).** `Harness.Dashboard.MCPServer.request_timeout_ms/0` centralizes the 30-minute request budget and both the supervised Anubis server and `/harness/mcp` Plug forward use it. This removes the previous 30-second `GenServer.call` ceiling that killed `dispatch-await`, `dispatch-await_runs`, and `dispatch-compare` over MCP even though the tools' own `timeout_ms` defaults to 30 minutes. Regression coverage holds a real `dispatch-await_runs` request past the old 30-second ceiling.
- **Lander additive-file conflicts resolve mechanically before the agent resolver (Task 297).** Rebase conflicts on configured append-only files now run through a `git merge-file --union` path first (`CHANGELOG.md` by default), so parallel branches that only append changelog bullets can all land without invoking the resolver. Genuine semantic conflicts still fall through to the cross-family resolver, and retained conflicts now carry a resolver witness explaining whether selection/spawn failed or the resolver ran but left markers.

- **Dispatch in-flight idempotency guard (Task 286).** A second dispatch of `{project, item_id}` (via `dispatch-task`, `dispatch-bundle` / Batch, direct `Worker.enqueue`, or cron poller) while a non-terminal run/job exists now returns the existing run's id and the prior job (`conflict?: true`) instead of enqueuing a duplicate. Terminal prior jobs do not block re-dispatch (recovery verbs unaffected). Centralized the unique spec (`unique_opts/0`) and job construction (`new_dispatch_job/4`, accepting Item or bare id) in `Run.Worker`; both enqueue sites and poller now share it. Added coverage in oban_dispatch_test (double-dispatch while executing returns live; terminal redo allowed) and batch_test (uniqueness spec applied); review commit hardened the long-running test timeout (30s→60s) and deduplicated the local helper to the public `Worker.unique_opts()`. Closes the double-dispatch root cause observed on ccxt_extract/146.

- **Dispatch idempotency for settled, unlanded retained-branch runs (Task 287).** A fresh dispatch for a task that already has a reviewer-approved (`:done, verdict: :approve, landed_sha: nil`) run record whose `harness/<run-id>` branch still exists in the project (the exact state left by an autonomous land conflict after the resolver agent failed) now refuses to enqueue or spawn duplicate work and returns `{:ok, existing_run_id, %Oban.Job{conflict?: true}}` (synthetic completed job to preserve caller shapes) instead. A warning log steers the caller to `dispatch-reland` (zero-token recovery of the retained, paid-for branch). Live non-terminal jobs (Task 286) and settled records that are landed or whose branch is gone do not block re-dispatch. Implemented in `Run.Worker` via the early `recoverable_settled_run/4` check (ResultStore list + `retained_run_branch?` git rev-parse on the project's local clone) before the normal new-dispatch + Oban unique path; lookup or branch absence falls through cleanly (logged at warning). Added targeted coverage in oban_dispatch_test. Coupled lander change: `Lander.Resilience.plan/2` now maps any `{:conflict, _}` (post-resolver-fail) to `{:conflict_retain, _}` unconditionally (no attempt-cap redispatch); `conflict_retain/2` marks the task blocked, emits Notification + OpsFeed witness, and returns `{:cancel, {:conflict_retained, reason}}`. `manual_reland_conflict` and `push_rejected` reland paths unchanged. Docs (agent-gate-workflow, CLAUDE, harness-driver skill via the assignee work) and resilience tests updated to match the "retain + recover, never re-dispatch" contract. Enforces the recover-don't-redo invariant for reviewer-approved work.

- **No-`adapter` dispatch now honors a task's pinned `assignee` instead of overriding it with `dispatch.default_agent`.** `dispatch-task` defaults `adapter` to the `recommend` sentinel, whose resolution went straight to `CapabilityScore.recommend` — and its no-data fallback is `dispatch.default_agent`. The task's roadmap-pinned `assignee` was never consulted (the `%Roadmap.Item{}` didn't even carry it), so three `ccxt_client` tasks pinned `codex`/`grok` were all routed to the default `cursor`: cursor ran the carried-over pinned model (`gpt-5.5` → usage-cap, `grok-build` → "cannot use this model"), produced a zero diff, and the opus reviewer silently rebuilt each from scratch — burning opus tokens and the capped cursor budget. Fix: `Item` now carries the parsed `assignee` (executable agents only; `human`/unknown → `nil`), and the recommend path **short-circuits to the pinned assignee when present** — capability scoring + the default-agent fallback only fill the gap for genuinely unpinned tasks. Coupled model fix: a pinned `model` applies only on its own assignee's adapter (`effective_model` guards `assignee == agent`); a cross-agent dispatch (explicit override, or no pin) uses the resolved agent's configured `agent_model` default, so an override can never carry a budget-capped/invalid agent+model pair. Regression tests cover pin-wins, no-pin-falls-through, and the existing explicit-bypass/scout-backed paths. Precedence decided in `Harness.Dispatch.recommended_adapter_for_item/3`; driver skill updated.
- **Post-merge audit invocation now threads the auditor agent's configured model — model-capable auditors no longer hard-fail with `{:model_required, _}`.** `Harness.Audit`'s `invocation/5` built the `%Invocation{}` with no `model`, so every audit ran with `model: nil`. Once the per-dispatch model guard landed (`AgentAdapter.invoke/2` rejects `nil` for any model-capable agent), every post-merge audit on a model-capable auditor (codex/claude/cursor/grok/pi) errored out with `{:model_required, Harness.AgentAdapter.Codex}` before the agent ran — best-effort, so nothing landed wrong, but the hygiene pass silently no-op'd (observed on `ccxt_client`). `invocation/6` now threads `auditor_model/1`, which resolves the chosen auditor agent's `{:agent_model, agent}` default (the same source the reviewer uses — audit has no task-pin axis). A registry-unmappable module (test-double `:auditor` overrides) yields `nil`, which is fine since those doubles are model-incapable; a real model-capable auditor with no configured default still surfaces `{:model_required, _}` rather than running on a sticky CLI default. Two regression tests cover the resolution and the unmappable-double nil.
- **Dashboard "unmerged only" run-history filter no longer shows settled-but-landed trash.** The filter rejects any run with `landed_sha == nil`, and `reconcile_history_entry/4` backfills that field by checking the honest git fact (is the task's `shipped_in` SHA — or the run's branch — an ancestor of `origin/<target>`?). Its guard previously matched only `state: :done, review_verdict: :approve`, so a **failed** run whose work nonetheless landed (manual salvage, `dispatch-rereview` on the retained branch, or a sibling retry that shipped the task) never reconciled and sat in "unmerged only" forever. The guard now matches any settled run (`state in [:done, :failed]`); `ResultStore.reconcile_landed_sha/4` remains the gate, so failed-but-landed runs drop out while genuinely-unmerged failures (task never shipped, branch gone) correctly stay. Two regression tests cover the failed-landed and failed-open cases.
- **Reviewer-stage staging no longer fatals on a gitignored `.harness/`; `.harness-retained` no longer leaks into commits (Task 282).** `Worktree.do_commit/2` + `diff_size/1` previously staged with `git add -A -- . :(exclude).harness`, which exits 1 whenever an *explicit* pathspec (even an `:(exclude)` one) matches a gitignored path — so in a repo that gitignores `.harness/` (harness's own shape) the reviewer's untracked `.harness/review.json` fataled the whole stage as `review_stuck`, bouncing the task back to pending before its verdict could be read (observed: run-1781425518611-74749b75 / task 281). Staging is now two mechanical moves (`stage_worktree/1`): a *bare* `git add -A` (no pathspec, so git silently skips the gitignored dir instead of erroring) then a `git reset` that unstages the full `@artifact_paths` family — covering both a *non*-gitignored `.harness/` and the never-gitignored `.harness-active`/`.harness-retained` markers, which the old single-`.harness` exclude let leak into agent commits. Read-only `status`/`diff` calls filter the same family via `@stage_exclude`. Verified across both repo states (gitignores `.harness/` and not).
- **Dashboard live_runs fan-out no longer stalls on a busy run gen_statem (Task 242).** `StatusView.live_runs/0` (and the LiveView feed) now does a bounded `Run.status(run_id, 100)` per run and skips on `:timeout` (or not_found); a single slow/stuck run gen_statem can no longer block the entire Active runs render. Test coverage for the skip path; the cap is a mechanical safety bound only.
- **KPI surfaces `review_stuck` by cause and counts selection-time stuck (nil reviewer_adapter) as orchestration health (Task 249).** `AgentKPI.aggregate_review_stuck_causes/1` + `ResultStore.aggregate_review_stuck_causes/0` (MCP defaulting to configured store) roll `{:review_stuck, detail}` records by persisted cause (`:reviewer_unavailable`, `:no_cross_family_reviewer`, `:same_family_reviewer`, `:reviewer_crashed`, `:driver_crashed`, `:timed_out`, `:cancelled`, `:other`). Dashboard `/harness/kpi` renders an "Orchestration health" table for them (distinct from reviewer reliability, since selection-time failures have no reviewer_adapter). This is harness health, not reviewer attribution.
- **ResultStore MCP read tools resolve `configured()` store when param omitted (KPIs read empty via MCP) (Task 246).** Read tools (`aggregate_by_agent`, `load_batch`, `aggregate_reviewer_reliability`, `aggregate_ceremony_cost`, `get_capability_score`, `list_capability_scores`, `aggregate_review_stuck_causes`) now declare `@configured_store` sentinel as schema default and resolve it to `ResultStore.configured/0` (Postgres or Memory per `:repo_enabled`) instead of `nil` (which shorted to empty/disabled). Sentinel overload clauses + api() updates; tools/MCP callers omitting `store` now see real data. Regression coverage added.
- **Run-lifecycle `in_progress` claim survives concurrent `tasks.toml` writers (Task 245).** Local rmap status writes are now serialized via a `.lock` file (bounded retry acquire under `with_roadmap_lock`) for projects without a durable target; concurrent `mark_in_progress` from run workers can no longer read the same stale snapshot and overwrite each other. Durable (git) path unchanged. Concurrency test in `roadmap_mark_landed_test`.
- **Reviewer selection deprioritizes (never drops) an installed cross-family reviewer when its availability hint is false (Task 247).** `AgentRegistry.available?/1` is a restart-cleared soft latency hint, not a hard gate. `auto_reviewer_modules/1` (and explicit pins) now route through `reviewer_dispatchable?/1` (installed + reviewer_eligible?) and let `prioritize_reviewers/2` + `availability_rank/1` sink a transiently unavailable reviewer to the bottom of the rotation slate instead of `Enum.filter`ing it out entirely. An explicit or auto-pinned cross-family reviewer that the soft hint marks unavailable no longer causes `:review_stuck` before the reviewer ever runs — completed implementer work reaches the gate. Regression tests cover both auto and explicit cases with a deliberately unavailable Codex reviewer.
- **ProjectRegistry.lookup/list are the single boundary for landing-overlaid effective projects (Task 257).** `lookup/1` and `list/0` now apply `Harness.Landing.Settings.overlay/1` at the read edge so every consumer (Run, Lander.Worker, dashboard, MCP) receives the runtime `landing_policy`/`target_branch`/`reviewer` without re-deriving at call sites. The per-site overlays in Run.init and Lander.Worker are gone; a source-invariant test in the registry tests (`overlay/1 is applied at exactly ONE read boundary`) guards against re-introducing the Task 171 pattern. Registration values remain the seed when no operator override exists.
- **AgentKPI quality rollup reads `review_skills` (Task 248).** Since the v0_13 rubric migration the reviewer writes per-skill scores to `review_skills` while legacy `review_ratings` is empty on new runs, so the KPI/dashboard quality column went dark when aggregation still meaned only `review_ratings`. `AgentKPI.record_ratings/1` now prefers non-empty `review_skills` (extracting numeric `score` from each skill block) and falls back to legacy `review_ratings`; the Postgres aggregate path (`ResultStore.Postgres`) collects both fields per run and normalizes through the same helper so Memory and Postgres share the rollup. `Batch.AgentEvaluation` ratings follow the same precedence.
- **Boot-time fail-fast on pending Ecto migrations.** `Harness.Repo.MigrationGuard` runs once after `Harness.Repo` when `repo_enabled: true` and raises if any migration is `:down` — a forgotten `mix ecto.migrate` aborts boot instead of silently emptying `Harness.ProjectRegistry` via the persistence layer's soft rescues (motivated by the `warm_paths` column drift incident). `ProjectRegistry.Persistence` now re-raises Postgrex `undefined_column`/`undefined_table` errors instead of swallowing them into an empty registry.
- **`dispatch-await` accepts float `timeout_ms` from MCP/JSON callers (Task 253).** JSON deserialization delivers numeric params as floats; `Dispatch.await/5` and `await_result/2` now guard with `is_number/1` and `trunc/1` at the boundary instead of rejecting with a function-clause error. `Harness.Chat.Tools` decodes JSON-string-encoded keyword-list params (e.g. `list_run_records` filters sent as `"{\"agent\": \"cursor\"}"`) by parsing Jason JSON before atomizing keys — same contract as map-shaped keyword params.
- **Reviewer-only agent was unexpressable; sank every run on a reviewer-only-pinned project.** `Harness.Run.reviewer_dispatchable?/1` ANDed in the implementer-level `AgentSettings.enabled?` gate alongside `reviewer_eligible?`, so a Claude pinned as the dedicated reviewer but disabled as an implementer (`enabled? == false` + `reviewer_eligible? == true`) was rejected as `{:reviewer_unavailable, Claude}`, settling every run `:review_stuck` on a project whose persisted `LandingSettings` pin Claude reviewer-only. The two operator flags are orthogonal — `enabled?` governs IMPLEMENT, `reviewer_eligible?` governs REVIEW — so reviewer-dispatchability now keys on `reviewer_eligible?` alone among the operator gates. Dropped the unused `reviewer_enabled?/1`; exposed `reviewer_dispatchable?/1` as `@doc false def` for the regression test. To bar an agent from both roles, turn off both flags.
- **Duplicate migration version silently dropped two `run_records` columns.** Two
  parallel dispatches each stamped a migration `20260605010000`
  (`add_review_skills_to_run_records` + `add_reviewer_fallback_counts_to_run_records`);
  Ecto keys `schema_migrations` by version integer, so once `add_review_skills` ran the
  fallback-counts migration was permanently skipped — `reviewer_reprompt_count` /
  `reviewer_rotation_count` never got created. The `RunRecord` Ecto schema selects both,
  so every `ResultStore.list_run_records/0` (and the AgentKPI / dashboard reads built on
  it) crashed with `column r0.reviewer_reprompt_count does not exist`. Renamed the skipped
  migration to a unique version `20260605011000` so it runs; the two columns now exist and
  the Postgres result-store read path is healthy again.
- **Pinned model now actually reaches the agent CLI (Task 240).** `requested_model` (from the rmap task's `model` field, already threaded into Run data, status, LogRecord, and ResultStore by Task 42) is now copied into the `%Invocation{}` built for the implementer path (`invocation/3`) and the recovery/resume path (`recovery_invocation/1`). Before the fix, both builders omitted the key so `AgentAdapter.model_args/1` always saw the struct default (nil) and no `--model` flag was ever emitted — every run (cursor, codex, etc.) used the agent's own default regardless of an explicit Opus (or other) pin on the task. Observed live on a cursor+Opus dispatch for Task 234. Reviewer and resolver invocations remain deliberately unpinned (cross-family judgment roles). Added regression coverage in `run_test.exs` via a `:capture_model` FakeAdapter fixture that writes the received `invocation.model` (or empty) into a committed file for post-settle git-show assertion. Pure pass-through fix; no new surfaces.
- **Language-aware rule injection re-threaded from %Project{} (Task 288).** Restores the `language` signal (from Task 124) that regressed when CheckStack was deleted. `%Harness.Project{}` now carries `language` (optional atom; nil/:elixir keeps Elixir rule sections, others suppress them via RulesInjection). Wired through Dispatch.register_project/7 + its MCP schema (with presence test), ProjectRegistry build/fetch, struct, Project moduledoc; Run threads it to implementer/recovery/reviewer Invocations (verified by LanguageCaptureAdapter lifecycle tests); RulesInjection.render_opts + channel tests cover exclusion for :rust/:typescript etc. Review commit (9749540) tightened the Invocation @typedoc and added the MCP schema gate. CLAUDE.md updated in delivery; AGENTS.md drift fixed in post-merge audit.

### Added

- **Audit + lander lifecycle visible on `/harness` (Task 243).** The dashboard's `RunFeed` is driven solely by the `Harness.Run` gen_statem, so only the implementer/reviewer/recovery STAGES of a run reached the dashboard — the post-merge audit (`Harness.Audit`, a real third-family agent run) and every land operation (`Harness.Lander`: rebase / ff-push / conflict→resolver / blocked-by-cap) run as separate Oban workers and were invisible (operator: *"i only see implementer runs, but i can not see audit runs and all the other things"*). New `Harness.Dashboard.OpsFeed` (PubSub-guarded, mirrors `RunFeed`) carries fact-only `Harness.Dashboard.OpsFeed.Op` events on a distinct `harness:ops` topic — so they never masquerade as `%Run.Status{}` rows and the Active/History tables stay run-only. `Harness.Audit` broadcasts `started` (auditor selected) + `settled` (with the agent's capped transcript), `Harness.Lander` broadcasts `landing` / `landed` / `conflict` / `resolving` / `push_rejected` / `skipped`, and `Harness.Lander.Resilience` broadcasts `blocked` at the land-cap. The LiveView subscribes and renders a dedicated, bounded (40-row, newest-first) "Audit & land ops" panel; settled audits carry an expandable transcript. Mantra-clean: the feed COUNTS facts (stage, agent, sha, range, outcome) and only relays the audit's own `.harness/audit.json` verdict — it never recomputes meaning.
- **Cron manual-approval dispatch mode (Task 237).** A per-project cron **dispatch mode** — `:auto` (default) | `:manual` — joins the existing on/off `:cron_project_autonomy` boolean as a third, orthogonal dimension in `Harness.Cron.Settings` (`dispatch_mode/1` reader, `set_dispatch_mode/3` setter with actor audit log, write-through persistence + `load_into_env/0` seeding; absence ⇒ `:auto`, so existing autonomous projects keep auto-dispatching unchanged). Under `:manual`, the poller parks its resolved dispatch decision (task id + adapter + env scrub) at the single enqueue boundary both autonomous paths share (the 1-task `direct_dispatch` and each ≥2-task orchestrator-plan entry) instead of calling `Worker.enqueue` — the orchestrator AI still makes every judgment; the gate only holds the mechanical enqueue. Parked decisions live in the new `Harness.Cron.PendingDispatch` store (idempotent over `{project, task}`, atomic claim-on-approve so double-enqueue is impossible); a `:dispatch_parked` `Harness.Notification` witness event fires on park. Operators drain them via the new `dispatch-pending` (list) and `dispatch-approve` (enqueue) MCP/chat tools. Interactive `dispatch-task` / `dispatch-await` are never gated — only the cron path is.
- **Per-approved-run ceremony / fragmentation tax measurement (Task 234).** `Harness.AgentKPI.aggregate_ceremony_cost/1` (and `ResultStore.aggregate_ceremony_cost/2`) counts raw implementer + reviewer (parsed from `reviewer_output`) + audit (0 until capture lands) token spend for every reviewer-approved (`:approve` + `:done`) run record. Returns per-task breakdown plus median/p90 distribution over totals and components — pure counting of the per-dispatch overhead facts already persisted; no batching verdict or recommendation. Requires `include_transcripts: true` (via the store wrapper) so reviewer transcripts are retained for parsing. Exposed as `result_store-aggregate_ceremony_cost`; documented on the driver surface.
- **MCP dispatch-hold boolean-arg coercion + hold→steer→resume recovery contract (Task 238).** `Harness.Chat.Tools` now coerces string / wrapped-boolean values for `boolean()`-schema params before schema validation and apply (covers MCP JSON callers that send `"true"`, `{"value": false}`, etc.). The `interrupt` param on `dispatch-hold` (and the backing `api()` entry) declares `schema: boolean()` so the coercion applies. Driver skill updated with the live recovery loop: `dispatch-hold` with `interrupt: true` → `dispatch-steer` → `dispatch-resume` for force-handoff of a grinding implementer (reviewer still gates; implementer does not need to green checks before handoff).
- **Implementer-phase idle watchdog (Task 239).** `:running` state now arms a gen_statem `state_timeout` idle watchdog (floored at 10 min so a silent compile/test/dialyzer does not trip it; explicit lower values are raised, higher values and `:infinity` win). Output chunks re-arm it (once the agent handle is captured). On expiry the run settles with `{:timed_out, :idle}` outcome exactly as reviewer idle does; the reviewer still gates. `Run.implementer_idle_timeout/1` is public `@doc false` for test; an explicit `:implementer_idle_timeout` run opt bypasses the floor for mechanics tests. Extracted `settle_implementer_outcome/2` to keep the running handler small.

- **ResultStore.File + Chat.Store.File retired; Postgres/Memory default split (Task 212).**
  `Harness.ResultStore` and `Harness.Chat.Store` now default from `:repo_enabled`:
  `Postgres` (durable) when true, in-memory ephemeral `Memory` when false. The
  `File` backends, their term-file layout under `~/.harness/{results,chats}`, and
  the associated root config keys are deleted. `LegacyTermImport` (started only
  for repo-enabled nodes) plus `mix harness.import_results` provide a one-time,
  idempotent cutover of existing `.term` data into Postgres on first boot for
  self-hosts. Consumer template updated (`d674ca9`). Explicit
  `:result_store` / `:chat_store_backend` overrides still win; ephemeral mode is
  reflected in ConfigInspector ("memory:ephemeral") and the shared flash banner.
  KPI parity and restart-survival tests cover both backends.

- **Hard-fail pollution paths removed after recovery + retry seam (Task 230).**
  With bounded mechanical recovery for checkout pollution (Task 229) and
  substrate retry (Task 227) proven in production, the remaining short-circuit
  paths in `Harness.Run` (driver `:DOWN`, timeout, terminate) that turned a
  witnessed main-checkout pollution into an immediate hard `:failed` are
  deleted. Pollution now routes through the per-run recovery AI (with budget)
  before any terminal advance; only unrecoverable cases or reviewer rejection
  settle failed. Added `PollutingCrashAdapter` coverage exercising the crash
  + pollution → recovery path.

- **Tier-1: bounded mechanical retry on transient substrate ops (Task 227).**
  `Harness.Run` and `Harness.Worktree` now retry a bounded number of times on
  transient `{:error, _}` results from worktree git ops (`create`, `commit`,
  target fetch) and the agent Port spawn path (`Driver.run`) before the run
  settles the failure. A new `Harness.Run.RetryPolicy` supplies the arithmetic
  (knobs from `:harness, :retry_policy` app config or per-dispatch
  `:substrate_retry`); the wrappers are purely mechanical — only ever retry
  substrate `{:error, _}`, never inspect agent output, never re-dispatch a settled
  run, and carry no English-string classifiers (enforced by source invariant test).
  Run's `commit_worktree` wrapper disables the inner Worktree retry (`max_retries:
  0`) to avoid double backoff on the (diff_size + commit) compound. All judgment
  about what a transient substrate failure *means* stays with the cross-family
  reviewer. Witnessed as raw policy application at the call sites.

- **Cron-as-orchestrator-AI: full-context dispatch planning gated by a mechanical
  upside-count (Task 233).** `Harness.Cron.RoadmapPoller` no longer encodes the
  next-task / grouping / routing decision in code. Each tick a pure count (the
  mantra's "count facts in code") classifies the dispatchable ready set: 0 →
  nothing, 1 → direct dispatch by `assignee`, ≥2 → wake the new
  `Harness.Cron.Orchestrator` — a full-context cross-family AI (default `:codex`,
  configurable via `config :harness, :cron_polling, orchestrator_adapter:`) that
  reads the ready set (bodies/scores/touches/markers/assignee) + in-flight task
  touches + capability facts and writes `.harness/cron-plan.json`
  (`{"dispatch": [...], "skip": [...]}`). Harness reads the plan mechanically —
  validates each task is in the woken set, resolves the adapter, enqueues — and
  decides nothing about grouping; the touch-disjoint / stale-base-avoidance /
  honor-assignee / Opus-last judgment lives entirely in the plan artifact. The
  retired `@default_agent = :claude` no longer defaults unrouted work to Opus: a
  missing or `human` assignee carries no dispatch intent and is logged + skipped.
  An empty/malformed/agent-failed plan dispatches **nothing** that tick (never a
  blind fan-out — that was the 2026-06-05 stale-base collision); wave-pacing falls
  out of the cron cadence + the dedup window, with no wave-tracking state in code.
  `Harness.Roadmap.ready/1` gains a `:fields` opt (default unchanged) so the
  orchestrator receives full task context. The per-project Oban `concurrency_cap`
  stays the mechanical ceiling the plan cannot override.
- **Review-only salvage primitive — re-review a retained branch (Task 236).**
  `Harness.Dispatch.rereview/1` (MCP `dispatch-rereview`) and the `review_only?`
  run path let a driver re-enter the reviewer gate on a settled run's retained
  `harness/<run-id>` branch without re-running the implementer. The run routes
  directly from `:dispatched` to `:reviewing` (skipping the agent leg), carries
  forward the prior `agent_diff_size` for KPI, and is still fully gated by a
  cross-family reviewer that produces a fresh `.harness/review.json` verdict.
  Distinct from `resume_failed` (which continues the implementer from the branch
  + injects the prior report). Mechanical wiring only; all judgment stays with
  the reviewer AI.
- **Bounded, witnessed AI-recovery seam for checkout pollution (Task 229).** `Harness.Run`
  routes the one genuinely interpretive non-rejection failure (implementer checkout
  pollution) through a per-run budgeted (default 1) cross-family recovery AI before
  hard-failing. Recovery AI gets minimal context only (reason + main-checkout git status
  + transcript tail + check output), writes `.harness/recovery.json` (`"outcome":
  "repaired"|"dead"`, report, optional short repaired note). `repaired` resumes at
  `:committing` (re-runs full reviewer gate); `dead`/missing/malformed settles `:failed`
  with original reason. Reviewer rejects bypass recovery entirely. New transient
  `:recovering` state (surfaces as `:repairing` in StatusView/dashboard like
  `:reviewing`). Witness fields (`recovery_attempts`/`_outcome`/`_repaired`/
  `recovery_token_usage`) on `Result`, `LogRecord`, and Postgres `run_records` (raw
  facts persisted for witness metrics; `recovery_token_usage` proves two-tier recovery
  is cheaper than hard-fail + re-dispatch). Mechanical artifact read; all judgment in
  the recovery AI. Includes hardened terminate/cancel/memory paths for the recovery
  slot and `checkout_pollution_check` opt. Credo-strict line-length follow-up in same
  delivery.
- **Per-facet scout-AI competence assessment replaces CapabilityScore composite + routing arithmetic (Task 216).**
  The old composite scalar (hand-tuned weights over ratings/cost/fix-size, stale discount,
  explore/exploit branching on freshness, corpus fingerprint) is deleted. In its place:
  raw run records (now carrying reviewer `review_facets`) are grouped mechanically;
  per-agent facts are rolled by the unchanged `AgentKPI`; a cross-family scout AI (default
  codex) is spawned on demand or via `dispatch-assess_facets` / `CapabilityScore.refresh/1`
  to write a per-facet assessment artifact (`.harness/facet-assessment.json`) with winner +
  prose reasoning for each task-kind. `dispatch-recommend` (and the cron orchestrator context)
  matches an incoming task's facets against that artifact and returns the scout's choice +
  rationale (`:exploit`) or a safe `:explore`/fallback when the facet is unmeasured or no
  assessment exists yet. Legacy `{agent, domain, corpus_version}` composite cells remain
  import-only via `CapabilityScore.Legacy`, the `capability_scores` ResultStore callbacks,
  and `LegacyTermImport` (for historical term data cutover); active routing never reads or
  writes them. `AgentKPI` untouched. No magic weights, no freshness arithmetic, no
  re-benchmark scheduler remain in the routing path. Decoder hardened in review (agent
  whitelist, tagged results, no untrusted atom creation). Tests cover facet grouping,
  assessment round-trip, unknown-winner rejection, dispatch matching, and refresh wiring.
- **Reviewer-stage mechanical fallbacks (Task 228).** Generalize Task 203's missing-verdict
  re-prompt to *unreadable* verdict artifacts (missing *or* malformed `.harness/review.json`) —
  one bounded mechanical re-issue of the write in the same worktree before honest
  `{:review_stuck, ...}`. On reviewer spawn/idle timeout, rotate to the next eligible
  cross-family reviewer from the finite candidate slate carved at `route_to_review`
  (auto: registry minus implementer family, rejection-rate prioritized for rotation order;
  explicit `reviewer: [M1, M2]` supplies operator rotation sequence). Both fallbacks are
  mechanical (no content-based recoverability judgment) and witnessed as raw facts
  (`reviewer_reprompt_count`, `reviewer_rotation_count`) on `Run.Result` / `LogRecord` /
  persisted `run_records` (plus migration + codec + contract tests). Delivery includes
  `select_reviewers/1` (returns `[primary | candidates]`), `rotate_or_fail_review/2`,
  updated reprompt prompt, and the rotation tests (HangingAdapter, SpawnThenIdleReviewer
  doubles). Same-batch repair: recovering seam updated for the rename; LogRecord 34-field
  credo disable with mantra comment (recovery facts). Config: dev `concurrency_cap` lowered
  10→3 with rationale (stale-base divergence + shared reviewer pool under wide dispatch).
- **Oban Lifeline rescues orphaned landing/audit jobs (Task 209).** Open-source Oban
  does not move `executing` rows back to `available` when a worker dies mid-land or
  mid-audit — a BEAM restart left onchain landing job 294 stuck `executing` for
  25+ minutes. `Harness.Oban` now registers `Oban.Plugins.Lifeline` with a
  30-minute `rescue_after` window (longer than any legitimate land/audit) so stale
  `landing_*` and `audit` rows retry automatically. Complements the boot-time
  `Run.Worker` orphan sweep (Task 160) without replacing it.
- **Audit watermarks in the Postgres settings store (Task 211).** Clean audits
  (`:no_changes`) no longer need an empty `audit(...)` marker commit on the shared
  branch — harness records the audited tip in `Harness.SettingsStore` under
  `:audit` (with a one-time import from `~/.harness/audit_watermarks.term`).
  `repo_enabled:false` keeps watermarks ephemeral like other settings.
- **Reviewer rubric: facets (routing KEY) + skills (routing VALUE) in review.json
  (Task 224).** The cross-family reviewer now writes open-vocabulary `facets`
  (ground-truth task characterization from spec + diff) and `skills` (two-axis
  `{score, note}` rubric) alongside the legacy flat `ratings`. Harness persists
  both verbatim; no fusion into capability scores in code.
- **In-run discernment reads rmap d-score + markers structurally (Task 218).**
  `Harness.Roadmap.Item` carries `d` and `:security`/`:bug` markers from rmap;
  `Harness.Run.discernment_weight_passes?/3` gates sampled transcript review on
  those facts instead of prose regexes over task titles/bodies.
- **Mechanical worktree warming at provision (Task 226).** `Harness.Worktree`
  seeds `deps/`, `_build/`, and a cold PLT into new run worktrees so the
  reviewer's first `mix precommit` is not paying a full cold compile every dispatch.
- **Shared git non-fast-forward detection (Task 221).** New `Harness.Git.non_fast_forward?/5`
  dedupes the lander and `Roadmap.Durable` push-rejection triplet: prefers
  `fetch` + `merge-base --is-ancestor` over matching git's English output, with
  documented text fallback when plumbing is inconclusive.
- **Run landed-state reconciliation against the target branch (Task 214).** Dashboard
  merge labels no longer equate "no roadmap `shipped_in`" with "not merged". Roadmap
  writeback remains the fast witness; when absent, `Harness.Dashboard.RunFeed.landed_sha/3`
  falls back to git facts — the run's `harness/<run-id>` branch tip reachable from
  `origin/<target_branch>`, or a rebased delivery commit located by the standard
  `(run <run-id>)` message suffix on the target branch. Fixes false "approved but
  not landed" for direct-commit and manual-landing work already on the target.
- **AgentKPI attributes review_stuck to the reviewer, and tracks per-reviewer
  verdict-write reliability (Task 231).** A `{:review_stuck, _}` run (the
  reviewer ended its turn without writing `.harness/review.json`) is the
  *reviewer's* failure, not the implementer's — yet it sat in the implementer's
  `success_rate` denominator as a non-pass, mis-routing future dispatch through
  `Harness.CapabilityScore`. Both rollups now exclude it from the implementer's
  denominator (`attributable_count = run_count − reviewer_flaked`) and surface
  the count as a separate `reviewer_flaked` field; the Postgres SQL fast path
  mirrors the in-memory rollup (KPI parity preserved). The per-reviewer ledger
  (`AgentKPI.aggregate_reviewer_rejections/1`) gains `no_verdict_count` /
  `no_verdict_rate` alongside the rejection rate — the reviewer's verdict-write
  reliability, the signal needed to prefer reliable reviewers. Surfaced on the
  `/harness/kpi` dashboard (a `Rvw flaked` column + a worst-first *Reviewer
  reliability* table) and the MCP KPI surface
  (`result_store-aggregate_reviewer_reliability`). Pure counting + mechanical
  attribution keyed on the persisted `reason` fact — no classifier, no
  "whose-fault" heuristic.
- **Reviewer transcript + outcome now persisted on every run record (Task 232).**
  harness persisted the *implementer's* raw transcript (`agent_output` + kind /
  exit_status) but discarded the *reviewer's* — its `%Outcome{}` was
  pattern-matched and thrown away in the `:reviewing` settle path. So a
  `{:review_stuck, _}` run (the reviewer exited without writing
  `.harness/review.json`) left no record of *what the reviewer did* before
  omitting the verdict, blocking any root-cause of the recurring cross-family
  stuck rate. `Harness.Run.Result` now carries `reviewer_outcome`, and
  `Harness.Run.LogRecord` mirrors the implementer fields with `reviewer_output`
  / `reviewer_outcome_kind` / `reviewer_exit_status` (Postgres columns +
  migration; both raw-transcript blobs are stripped from list scans and
  returned only on a single-`run_id` point lookup). The dominant stuck mode is
  a *clean* reviewer exit, so the captured transcript is the diagnostic. Pure
  mechanical capture — facts persisted for an AI to read, no judgment in code.

### Fixed

- **Self-host lands no longer advance the running harness checkout (Task 400).**
  `Harness.Git.TargetSync` now detects source-tree identity by resolved path and
  filesystem identity, then returns a witnessed `self-host` skip before changing
  the local target branch or working tree. The origin fast-forward remains the
  authoritative land and non-self-host projects retain the existing clean,
  dirty, detached-target, and non-fast-forward behavior.

- **Reflex watchdog no longer false-halts on benign temp cleanup (Tasks 219, reflex
  follow-up).** Deleted the dead `verification_stack_edit?` grade-gaming blocklist
  (reviewer-owned judgment per agent-gate). The reflex layer now ignores
  `rm -rf`/`unlink` on harness temp-scratch paths and worktree-sweeper tokens so
  agents cleaning `_build` or tmp dirs are not reflex-halted mid-run.
- **Roadmap status transitions are now git-durable (Task 215).** harness's dispatch
  lifecycle mutates the *canonical* `roadmap/tasks.toml` (`in_progress` at dispatch
  start, `done`/`pending`/`blocked` at settle), but historically treated those as
  uncommitted local-file writes — so every run silently raced every other session
  and cloud agent against the shared file, and a stale copy could clobber a
  concurrent writer's edits (rmap's validate-then-write guards *invalid* writes,
  not *lost* ones). New `Harness.Roadmap.Durable` makes each transition a durable
  git op: fetch the project's `target_branch` → mutate a fresh detached worktree at
  the `origin/<target>` tip → commit (`roadmap: task <id> -> <status>`) → ff-push
  (non-ff re-fetches, replays the mutation on the winner's tip, and retries up to a
  cap — never `--force`) → fast-forward the operator's *local* target via the
  shared `Harness.Git.TargetSync` (ff-only, never touching a dirty/diverged
  checkout) so on-disk `tasks.toml` doesn't drift behind origin. All four
  `Harness.Roadmap.mark_*` mutators funnel through one `mutate/4` chokepoint;
  durable when a `%Harness.Project{}` with a `target_branch` + local source is
  passed, else the historical local rmap write. `TargetSync` is extracted from the
  lander's post-push sync and reused by both. Mechanical substrate only — no
  judgment branch added to harness code.
- **Subscription billing: scrub provider API keys from spawned agent CLIs.** Each
  agent CLI is spawned as a Port that inherits the BEAM's environment, so a stray
  `ANTHROPIC_API_KEY` (Claude) or `OPENAI_API_KEY` (Codex) silently diverted
  billing from the operator's interactive subscription to the API — and an
  empty-balance key failed the run outright ("Credit balance is too low"),
  producing `:review_stuck` on every Claude-reviewer run. New
  `Harness.AgentAdapter.Capabilities.auth_env_scrub` lists the auth vars an adapter
  must unset; `Harness.AgentAdapter.invoke/2` drops them from the Port env
  (`{key, false}`) before spawn. Claude scrubs `ANTHROPIC_API_KEY` /
  `ANTHROPIC_AUTH_TOKEN`, Codex scrubs `OPENAI_API_KEY`; per-CLI verification
  (Task 205) added `CURSOR_API_KEY` (Cursor) and `XAI_API_KEY` (Grok), while
  Antigravity and Pi intentionally declare none (subscription-OAuth CLIs with no
  single billing-diverting key — documented at each adapter's `capabilities/0`).
- **Antigravity worktree isolation regression (Task 198).** `agy` ignores Port `cwd`
  for file writes; `Harness.AgentAdapter.Antigravity` now passes `--add-dir <worktree>`
  in `build_command/1` (mirrors Codex `exec --cd`, Task 41). Reverts the incorrect
  Task 187 claim that port cwd alone was sufficient.
- **Audit 5e3941b: chat session migration shape.** The `chat_sessions.messages`
  migration now creates the same `{:array, :map}` column type that
  `Harness.Chat.Store.Postgres.ChatSession` inserts.
- **Task 203: reviewer missing-verdict recovery.** A reviewer that finishes its
  review but exits without writing `.harness/review.json` is now re-prompted ONCE
  in the same worktree with a terse "write the verdict now" nudge before the run
  is discarded — recovering the full implementer+reviewer spend on a recoverable
  miss (`Harness.Run` `settle_review/2` on `{:error, :missing}`, bounded by a
  `reviewer_reprompt_count` counter; `:repeat_state` re-arms the spawn/idle
  watchdogs identically to the first pass). The re-prompt is mechanical — a
  re-issued flush of the artifact the reviewer owed, interpreting no work — so it
  stays inside the agent-gate rule. Malformed verdicts and rejects are unchanged;
  a second miss settles `:failed` as `{:review_stuck, ...}` exactly as before.

### Changed

- **rmap failures classified by structured exit code, not English stderr (Task 220).**
  `Harness.Roadmap.classify_failure/2` previously regex-matched rmap's English
  stderr (`~r/task .+ not found/i`, `String.contains?(output, "invalid TOML")`) to
  decide `:task_not_found` vs `:roadmap_not_found` — fragile against wording/locale
  drift, and meaning-from-prose for a CLI harness *owns* (`../rmap`). Fixed at the
  source: rmap now exits **3** for task-not-found and **4** for an
  unreadable/missing/malformed roadmap (`tests/cli.rs` covers both); harness matches
  on the exit code. Semantic validation errors keep the generic code and still fall
  to `{:rmap_failed, …}`. The classifier carries no regex anymore — the meaning lives
  in rmap's exit-code contract.

### Added

- **Task 207: configurable default dispatch agent.** A new operator-config key
  `{:dispatch, :default_agent}` (`:agent`-typed, UI-editable, default `:codex`)
  sets which implementer an unassigned roadmap task default-routes to — replacing
  the hard-coded `:claude` fallback. `Harness.Config.dispatch_agents/0` exposes the
  validation set (the implementer agents minus `:human`) that both the `:agent`
  type and the dashboard Settings select draw from; `Harness.CapabilityScore` reads
  the key as the `dispatch-recommend` fallback agent. Configurable from the Settings
  LiveView. Tests cover the config round-trip, the agent-set validation, and the
  settings-select wiring.

- **Task 204: dashboard Resume + Re-land recovery buttons.** Settled runs now
  carry two confirm-gated recovery affordances, each surfaced only when the run's
  state permits it (agent-gate: harness offers, the operator chooses; no
  auto-classification). **Resume / Escalate** on a `:failed` run re-dispatches its
  roadmap task on a new run branched off the retained `harness/<run-id>` branch —
  the prior attempt's commits are the starting point, with the failure report
  injected into the prompt — reusing the original agent ("Resume") or escalating to
  the capability-recommended agent ("Escalate") (`Harness.Dispatch.resume_failed/2`; a new
  `:base_ref` start-run opt threads the branch base through `Harness.Run`'s
  `worktree_opts/1`). **Re-land** on a run whose land-train hit its cap and left
  the task `blocked` re-enqueues the landing job
  (`Harness.Dispatch.reland/1` → `Harness.Lander.enqueue/1`, gated on
  `Harness.Dashboard.RoadmapSummary.blocked?/3`) — the branch is already
  reviewer-approved, so it spends **zero agent tokens**. Both also exposed as MCP
  tools `dispatch-resume_failed` / `dispatch-reland`.
- **Task 167: declarative operator-config schema + UI-editable run timeouts.**
  `Harness.Config` (+ `Harness.Config.Entry`) centralizes the operator-relevant
  `:harness` app-env keys — each declaring its key path, baked-in default, type,
  overriding env var, and `ui_editable?`/`restart_required?`/`secret?` flags — so
  defaults live in one place (`schema/0`) instead of scattered `@default_*`
  attributes. `get/1` is the schema-backed read path; `put/3` validates, persists
  through `Harness.SettingsStore`, and hot-applies to app env unless the key is
  `restart_required?` (a set env var wins over a persisted override on boot, via
  `load_into_env/0`). `Harness.Dashboard.ConfigInspector` now renders from the
  schema (only the result/settings store sections stay derived); `SettingsLive`
  gains an editable card for the run timeouts + dashboard port, with
  restart-required keys labeled deferred-until-boot. `Harness.Run` routes its six
  timeout reads through `Config.get({:run, key})`.
- **Task 200: per-run memory watchdog bounds spawned process trees.**
  `Harness.Run.MemoryGuard` samples the resident memory of a run's spawned OS
  process tree (the Port'd agent CLI + every descendant, including the
  `check_command` `mix`/`cargo` the reviewer AI runs) on a timer; a tree past a
  configurable ceiling (default 6 GiB) is SIGKILL-reaped whole and the run
  settles `:failed` with `{:memory_runaway, info}`. Fixes the 2026-06-04 double
  host-OOM, where an "onchain" reviewer check beam ran away to ~27 GB (kernel
  watchdog panic + jetsam) while `OSProcess.kill/1` reaped only the immediate
  pid and orphaned the grandchild. Mechanical substrate only — `ps`/`kill`, no
  output parsing, no change to the reviewer verdict contract. Overridable via
  `config :harness, :run, mem_threshold_kb:`/`mem_sample_interval:`.
- **Task 140: chat session store is now a behaviour + facade with a Postgres
  backend.** `Harness.Chat.Store` is converted from a concrete file-backed module
  into a facade over the `@callback save/3` · `load/2` · `list/1` behaviour
  (mirroring `Harness.ResultStore`). `Harness.Chat.Store.File` holds the original
  atomic-`.tmp`-rename / 200-message-cap / tolerant-read logic verbatim;
  `Harness.Chat.Store.Postgres` (+ `Harness.Chat.Store.Postgres.ChatSession`
  schema, `chat_sessions` table) is new. The backend is selected via
  `config :harness, :chat_store_backend` (default `File`, so existing
  file-backed behaviour and the `:chat_store` root/disable config are unchanged);
  call-time opts override configured backend opts. The Postgres `load/list`
  decode restores atom keys with `String.to_existing_atom` + binary fallback (no
  atom-table DoS). Salvaged from an antigravity run that built the backends but
  left the facade unwired; the facade + tests were hand-finished. The Postgres
  backend's error-rescue + JSON-decode paths are now graded by the **default**
  (non-`:integration`) suite via an in-process `FakeRepo`
  (`test/harness/chat/store/postgres_codec_test.exs`, mirroring
  `ResultStore.PostgresCodecTest`), bringing all three Chat.Store modules over the
  80 % coverage gate (Postgres was 0 % in the gated run — only an `:integration`
  round-trip exercised it).
- **Task 104: harness-workflow promoted to global includes.** `priv/includes/harness-workflow.md` is the version-controlled source for the generalized harness delegate/verify/repair/land workflow (extracted from the incubator `docs/dogfooding-workflow.md`). New `mix harness.install_includes [--dest DIR] [--force]` installs (or updates with .bak) to `~/.claude/includes/harness-workflow.md`. Any repo adopts the normal way: `@~/.claude/includes/harness-workflow.md` (layered, does not supersede workflow-philosophy / task-prioritization / worktree-workflow). References, CLAUDE.md load-on-demand, SKILL.md, README, and in-repo recipe updated. Tests cover install paths.
- **Reviewer KPI ratings feed AgentKPI/CapabilityScore + reviewer
  rejection-rate tracking (Task 177).** `AgentKPI.aggregate_reviewer_rejections/1`
  rolls run records up by `reviewer_adapter` into a per-reviewer rejection
  ledger, and `AgentKPI.rating_means/1` means the reviewer's numeric rating
  keys. `CapabilityScore` gains a `mean_ratings` field and a ratings-tiebreaker
  term (weight 0.5, sub-success_rate): since approval is near-constant by
  design, reviewer-judged quality is what moves `dispatch-recommend` routing
  within a same-success cohort. `Harness.Run.prioritize_reviewers/2`
  deprioritizes (never blacklists) cross-family reviewers with a high historical
  rejection rate. `Harness.Audit` now feeds the auditor the project's recent
  reviewer rejections so it can flag FALSE rejections — report-only, never a
  revert.
- **Lander merge-conflict resolver agent (Task 189).** A rebase conflict during
  an auto-land no longer dead-ends straight into a fresh re-dispatch (which
  discards a reviewer-approved diff and reruns the implementer blind). The
  lander now leaves the detached landing worktree mid-rebase (markers in place)
  and hands it to a cross-family merge-resolver agent — `Harness.Lander.Resolver`
  — that reconciles the markers (default: keep both additive sides), then
  harness mechanically `git add`s, asserts **zero** leftover conflict markers
  (`git diff --cached --check`), and runs `git rebase --continue` before the
  existing ff-push. The resolver is an *attempt, never a gate*: it does not
  re-run the project checks or re-grade the diff (the reviewer already approved
  both sides), and any failure — no eligible cross-family resolver, the agent
  declines, markers still present, or `rebase --continue` rejecting — aborts the
  rebase and falls back to the existing `{:conflict, _}` → re-dispatch path. **A
  still-conflicted tree is never landed.** Resolver selection reuses the
  reviewer-eligibility/registry discipline (family ≠ implementer; prefers the
  run's own approving reviewer). Injectable via the `:lander_resolver` env (like
  `:oban_insert`) so the suite exercises the git finalize without spawning a CLI.
- **Per-agent reviewer-eligibility toggle, distinct from implementer enable
  (Task 182).** `Harness.Agent.Settings` gains `reviewer_eligible?/1`,
  `reviewer_ineligible?/1`, `reviewer_ineligible_agents/0`, and
  `set_reviewer_eligible/3` — a second, independent axis from the existing
  enabled (implementer) flag, so an agent can implement yet be ineligible as the
  cross-family review gate. Persisted as a `reviewer_ineligible` set in
  `agent_settings.term`, seeded from the `:reviewer_exclude` config (default
  `[:pi]`) until an operator override is written; `persist/0` only materializes
  the set once a real override sets the env key, so the config seed stays live
  until then. `Harness.Run`'s reviewer selection now consults
  `reviewer_eligible?/1` (the static `reviewer_excluded?` denylist is deleted;
  `:reviewer_exclude` is no longer read in `run.ex`). The dashboard settings
  page renders a per-agent enabled + reviewer toggle matrix.

### Security

- **Push-neuter in harness-created run worktrees (Task 186).** An in-run agent
  has a full shell in its worktree and could run `git push` / `gh pr create` to
  reach origin on its own initiative, bypassing the lander — the only place
  MERGE is meant to happen (observed on the rmap `:manual` project: in-run work
  reached GitHub and had to be pulled back). `Harness.Worktree.create/2` now
  enables `extensions.worktreeConfig` and sets `remote.origin.pushurl` to a
  `/dev/null` sentinel via `git config --worktree`, scoped to the run worktree's
  `config.worktree` only — an in-run `git push` fails locally with no network
  call. Fetch, the operator's main checkout, and the lander's detached worktree
  all still push. Best-effort (a config failure logs and proceeds). **Does not
  cover the `gh pr create` vector** (uses the gh token, not the git remote) —
  tracked as a follow-up.

- **GitHub auth isolation for in-run agents (Task 188).** In-run invocation env
  now forces `GH_TOKEN` and `GITHUB_TOKEN` to `{key, false}` scrub pairs before
  spawning implementer, reviewer, or recovery agents, closing the `gh pr create`
  token vector left open by Task 186's push-neuter. Decision recorded: token
  scrub alone is **not sufficient** to fully block ambient `gh` auth because
  GitHub CLI can also read `~/.config/gh/hosts.yml`; broader isolation is
  warranted, so harness also pins `GH_CONFIG_DIR` to the run-local
  `.harness/gh-config` path. This removes operator `gh` auth from the ambient
  in-run environment while leaving Task 186's worktree-scoped `git push`
  sentinel responsible for the separate git transport path.

- **Dashboard run-history Delete button + `ResultStore.delete_run/2`.** Settled
  rows in the "Run history" table now carry a confirm-gated **Delete** action
  that discards the run's persisted record (e.g. throwaway smoke runs that
  shouldn't clutter the index or skew KPI rollups). New behaviour callback
  `Harness.ResultStore.delete_run/2` (idempotent — an absent record returns
  `:ok`) implemented by both the File and Postgres backends and exercised by the
  shared `ResultStoreContract`. The function is **deliberately not**
  `api()`-annotated: `ResultStore` is in the Manifest driver surface, so an
  annotation would expose a destructive write to the orchestrator MCP/chat tool
  list — it stays dashboard-operator-only until an orchestrator use case asks
  for it.

- **The agent-gate workflow rebuild (hand-built, 2026-06-03).** The run
  lifecycle is now `worktree → implementer AI → reviewer AI (THE gate) → MERGE
  → audit AI`, with **no mechanical verification gate anywhere** — the
  cross-family reviewer AI runs the project's checks itself, fixes inline, and
  writes the verdict; harness reads it mechanically. New modules/surfaces:
  `Harness.Run.Review` (parses the reviewer's `.harness/review.json` artifact:
  `verdict` / `report` / `ratings`), `Harness.Audit` + `Harness.Audit.Worker`
  (post-merge third-family audit agent on the global `:audit` Oban queue —
  detached worktree of `origin/<target>`, audits the unaudited commit range,
  ff-pushes its `audit(<short-sha>): …` commit; never blocks, never reverts),
  `Harness.Worktree.diff_size_since/2` + `.harness/` exclusion from commits and
  diff measurement, and `check_command` on `%Harness.Project{}` (a free-text
  hint handed to the reviewer — harness never executes it). Fix-and-approve is
  the reviewer's near-absolute default; rejection is reserved for unsalvageable
  work and puts the task back in the queue with the reviewer's report. Spec:
  `docs/agent-gate-workflow.md`. **This rebuild supersedes the reviewer-pair
  entries below (Tasks 161–163):** `review_green`, `:verifying`,
  `max_review_iterations`, and the check-stack vocabulary they describe no
  longer exist.
- **Shared helper modules from the whole-codebase `/simplify` pass (hand-built
  inline).** `Harness.LineBuffer` (the newline-buffer lifecycle previously
  copy-pasted across the five transcript parsers + the chat stream parser),
  `Harness.JSONSafe` (JSON-coercion previously duplicated in the MCP server and
  chat session), and `Harness.TermCodec` (safe `binary_to_term` previously
  duplicated in the Postgres result store and registry persistence). All six
  parsers, both JSON callers, and both decode callers now delegate; public APIs
  unchanged. One deliberate encoding fix rides along: chat tool results now
  encode `nil`/`true`/`false` as JSON primitives instead of the strings
  `"nil"`/`"true"`/`"false"` (the old `to_jsonable/1` preserve clause was dead
  code, shadowed by its atom clause).
- **Config-driven HIGH-tier grader pairing.** `Harness.AuditReview.default_grader/1`
  reads `config :harness, :audit_review, grader_pairs: %{...}` (documented in
  `config/config.exs`), falling back to the built-in `%{claude: :codex,
  codex: :claude}` when unset — re-pair or extend to new implementers without a
  code change.

- **Deterministic full-pipeline E2E test (Task 173, hand-built inline).**
  `test/harness/pipeline_e2e_test.exs` crosses every seam the pairwise suites
  (run_test, oban_dispatch_test, lander_test, run_landing_trigger_test) only
  test in isolation, in one assertion chain: roadmap task → Oban dispatch
  (`Run.Worker.perform`) → Run gen_statem in a real worktree → agent commit →
  check-stack verdict → landing job → `Lander.Worker.perform` → ff-push to a
  bare `origin/<target>` → rmap writeback (`done` + `verified` + `shipped_in`
  == the landed SHA). Two paths: green (FakeAdapter `:write` deliverable) and
  red→reviewing→green (a `:repair_noop` implementer grades red, the
  cross-family reviewer double fixes the worktree inline, mechanical
  re-verification grades green, and the *reviewed* tree lands). No Postgres
  and no real agent CLIs — Oban interaction is seam-captured and the agent is
  `Harness.FakeAdapter` — but the git repos, worktrees, check execution, and
  rmap ingestion/writeback are all real. Runs in the default suite (not
  `:integration`), no `Process.sleep`.
- **`Harness.GitFixture.init_with_origin/1`** — shared bare-origin + working
  clone fixture (extracted from the hand-rolled copies in `lander_test.exs`
  and `lander/worker_test.exs`), so ff-pushes to `origin/<target>` are real
  and assertable in any suite.
- **Verification-only `inject` step on `Harness.CheckStack` — the Mode-B
  hidden-grader mechanism for the agent-evaluation corpus (Task 151, claude
  delivery + salvage).** Settles the load-bearing decision in
  `docs/agent-corpus-grading.md`: `CheckStack`'s existing `setup` runs in *both*
  `Harness.Verification.prepare/2` (pre-agent, into the worktree) and `run/2`,
  so a grader injected via `setup` would leak into the agent's worktree and
  reveal the API. The new `inject` field runs **only** in `run/2` (after
  `setup`, before the grading `checks`), **never** in `prepare/2` — so a
  withheld grading test can be copied in from a host-side answer key at
  verification time, after the agent has finished, and the agent is graded on a
  behavioral spec it provably never saw. An `inject` failure is an environment
  error (`{:inject_failed, _}`), not a red verdict, mirroring `setup`'s
  `{:setup_failed, _}`. Proven deterministically (no live agent) in
  `verification_test.exs` (`run/2` inject isolation) and
  `corpus_grading_test.exs` (a corpus-shaped repo grading one Mode-A
  visible-spec task and one Mode-B hidden-grader task end-to-end, including a
  hallucinated solution that fails the hidden behavioral grader). Resolves
  concept-doc Q1 (inject), Q2 (host answer key), Q3
  (`CapabilityScore.corpus_version/1` fingerprint), Q4 (vendor the unfamiliar
  lib). The corpus repo itself and the live cross-adapter scoring run are the
  remaining host-side work on Task 151.
- **`Harness.Worktree.Reaper` — same-BEAM crash reaper (Task 185, hand-built).**
  A run that crashes before settle never reaches `Worktree.finish/3`, and the
  `cleanup_for_run/2` liveness guard (Task 180) correctly refuses to touch a live
  run's checkout — so a crash of a refused-cleanup run would leak its worktree +
  `harness/<run-id>` branch until the next boot `Harness.Worktree.Sweeper` pass.
  The reaper monitors each run (`Harness.Run` tracks at worktree-activate, untracks
  at settle) and, on an **abnormal** `:DOWN`, runs the Sweeper's reap — keeping
  `retained?` (settled-`:failed`, kept-for-salvage) worktrees, reclaiming only true
  crash orphans. Closes the within-node gap the boot Sweeper only covers across
  restarts; gated by `:worktree, :reap_on_crash` (off in test).

### Fixed

- **`Audit.select_auditor/1` exclusion normalized to strings (atom-arg
  footgun).** The cross-family exclusion was `to_string(agent) in excluded`,
  but `excluded` was whatever the caller passed: the real Oban-worker path
  passes JSON string args (`"codex"`/`"cursor"`) and excluded correctly, while
  any atom-keyed caller (the `@doc false` unit surface, future in-process
  callers) silently no-matched the `in` test and could pick the reviewer's own
  family to audit its own land. Both sides are now `to_string/1`-normalized;
  regression test asserts atom and string args agree and never select the
  implementer/reviewer family.
- **Reviewer verdict-artifact write made the unconditional FINAL step + reviewing-phase
  idle floor (Task 181, hand-built).** A cross-family reviewer could finish reviewing and
  committing fixes yet exit/idle without writing `.harness/review.json`, losing the run to
  `:review_stuck` despite real work (observed: Pi committed 274 lines, then idle-timed-out
  at ~15.8 min). Per agent-gate doctrine the fix is in the reviewer PROMPT, not a code
  classifier inferring a verdict: `reviewer_prompt/1` now frames the artifact write as the
  mandatory, unconditional last action (exiting without it discards the entire run). Plus
  `reviewer_idle_timeout/1` floors the reviewing-phase idle window at 10 min
  (`@reviewer_idle_floor`) so a silent cold `check_command` run (`cargo test` /
  `mix precommit.full`) can't idle-kill the reviewer before the verdict is written —
  `nil`→floor, lower override→raised, higher override and `:infinity` preserved.
- **Crash-only dispatch: a settled `:failed` run can never trigger a retry storm
  (Task 180, hand-built).** `Harness.Run.Worker` *monitors* — never *links* — the
  run gen_statem, which drives its agents in `async_nolink` tasks, so a settling
  run's agent teardown (`OSProcess.kill/1` + `Port.close/1`) cannot propagate a
  `:killed` EXIT into the worker: a settled `:failed` → `{:cancel}` and a pre-settle
  crash → `{:run_crashed}` → `{:cancel}`, both terminal. `max_attempts` is lowered
  from 20 to `@max_dispatch_attempts` (= `@max_mechanical_attempts`, 5) so a genuine
  uncaught worker crash can't re-run a multi-hour agent run at the old ceiling
  (snoozes self-increment `max_attempts`, so the setup-retry path is unaffected).
- **Per-job orphan rescue (5d1d691 audit follow-up).** `Harness.Oban.rescue_orphaned_run_jobs/0`
  now rescues each `executing` `Run.Worker` job whose `run_id` is **not** in the
  live registry, instead of refusing the whole rescue when any one run is live —
  a live run no longer blocks recovering unrelated orphaned jobs from a prior
  crashed boot.

### Changed

- **Post-merge auditor requires reviewer-eligibility (extends Task 182).**
  `Harness.Audit.select_auditor/1` now consults `AgentSettings.reviewer_eligible?/1`
  in addition to registry availability — the auditor commits and ff-pushes to the shared
  target branch unsupervised, so it demands the same trust flag as the reviewer and lander
  resolver. Promoted to `@doc false` public function for unit testing.
- **Oban job retention extended to 24h.** `Oban.Plugins.Pruner` `max_age` bumped from the
  60s default to 24 hours so settled land/audit jobs remain inspectable in Oban Web.
- **Antigravity worktree isolation (Task 187, superseded by Task 198).** Declared
  `worktree_isolation: true` and lifted pre-spawn rejection; Task 198 corrected the
  isolation mechanism to `--add-dir` (port cwd alone was insufficient).
- **Run lifecycle re-keyed to the reviewer gate (agent-gate rebuild).** States:
  `dispatched → running → committing → reviewing → done|failed` (`:verifying`
  deleted). Reasons: `:approved` / `{:review_rejected, report}` /
  `{:review_stuck, report}` (replacing `:passed` / `:verification_red` /
  `{:verification_failed, _}` / `{:verifier_crashed, _}`). `%Run.Result{}`
  carries `review` (the parsed artifact) + `reviewer_diff_size` (0 =
  first-attempt pass). run_records store verdict `"approve"`/`"reject"` plus
  `review_report` / `review_ratings` / `reviewer_diff_size` (new migration);
  AgentKPI / CapabilityScore re-keyed to reviewer outcomes (success = approved;
  first-attempt pass = approved with zero reviewer fixes; the ratings block is
  the implementer quality signal). Dispatch surface: `Dispatch.task/4` +
  `await/5` (the `review_green` param is gone — review is always mandatory);
  `dispatch__verdict_detail` returns the reviewer's verdict / report / ratings.
  Lander: detached worktree, **no re-verification**, enqueues the post-merge
  audit job after a successful push.
- **Cleanup pass from the whole-codebase `/simplify` review (hand-built inline).**
  `Harness.Dispatch`: the four near-identical enqueue/start clauses collapse to
  one `resolve_and_ingest/3` pipeline, and the `scrub_anthropic_key` /
  `review_green` booleans thread as a single toggles value (MCP surface
  unchanged). `Harness.AgentAdapter.Driver`: distinct `@default_progress_timeout`
  (was silently reusing the idle default) and one config read per run.
  `Harness.Run.Reflex`: deadline wait computed without per-message list
  allocations; worktree path expanded once per blocked-command sweep.
  `Harness.Verification` delegates port helpers to `OSProcess`; `Harness.Roadmap`
  mark_* writebacks share one `landing_ctx/1`; `Harness.Batch` drops the
  reversed-argument `dispatch/2` overload (no callers).
- **Static-analysis pass from `mix reach.check` (hand-built inline).**
  `.reach.exs` rewritten to the actual architecture (the bootstrap policy
  referenced `Harness.Adapters.*` / `Harness.Surface.*`, namespaces that never
  existed): dashboard ↮ adapters invariants as forbidden-call rules + the
  descripex driver surface as public facades; `mix reach.check --arch` is green
  and CI-usable. Smell fixes ride along: `ChatLive.normalize_snapshot/1` builds
  prepend-and-reverse instead of `++`-appending per message (and
  `merge_one_result/3` drops its double-reverse), `Map.keys |> Enum.each` →
  pair iteration (CompareLive), `case` → `match?/2` (Worktree),
  guard-on-literal → pattern-matched clauses + deduped `Path.expand`
  (ConfigInspector), `map |> flat_map` → single `flat_map` (Chat.Store,
  ResultStore.File), redundant `map_join` separator (ChatLive), and a
  pattern-level discard replacing `_ = old` (RunDiff).

- **Clone elimination from `mix ex_dna` (hand-built inline) — 10 clones → 0
  across 118 files.** `Harness.Dashboard.Transcript.Parser` is now a behaviour
  (`@callback new/0`, `feed/2`, `finalize/1`) with a `use` macro that generates
  all three over a new `Harness.LineParser` (the shared NDJSON
  line-buffer + `Jason.decode` loop); the five NDJSON parsers shed their
  per-module boilerplate and the Claude↔Cursor block translators move to shared
  `Parser.translate_assistant_block/1` / `translate_user_block/1` (Task 178).
  `Harness.Chat.Claude.StreamParser` stays a separate domain (bare-string vocab)
  but also routes through `LineParser`. The `.tmp`+rename term-file plumbing —
  previously copy-pasted in six stores — collapses to
  `Harness.TermCodec.read_file/1` + `write_file/2` (Agent/Cron/Landing settings,
  Chat.Store, ResultStore.File, the import-results task), retiring the
  `TODO(Task 165)` rule-of-three marker (165 still owns the Postgres-backed
  consolidation). Three 2-site clones lifted to shared homes:
  `Harness.Project.local_repo_path/1` (Audit + Lander),
  `Harness.Oban.put_env_arg/2` (Batch + Run.Worker), and
  `Harness.ResultStore.pop_limit/1` (File + Postgres backends).

- **`Harness.Lander.Worker` now applies the runtime landing override
  (`Harness.Landing.Settings.overlay/1`) to the project it resolves from the
  registry (Task 171).** `Harness.Run` already applied the overlay at init, so
  green settles on dashboard-flipped projects enqueued landing jobs — but the
  worker re-resolved the raw registration (`landing_policy: :manual`, no
  `target_branch`), so every such landing job failed `{:error,
  :no_target_branch}` → 3 Oban retries → discarded. Projects whose auto-land is
  flipped on from the dashboard (rather than at registration) can now actually
  land. Regression + control tests in `test/harness/lander/worker_test.exs`.

### Removed

- **Harness.TermCodec + legacy *.term import window closed (Task 213 capstone).**
  Deleted `lib/harness/term_codec.ex`, `lib/harness/legacy_term_import.ex`,
  `lib/mix/tasks/harness.import_results.ex` and tests (~810 LOC). Removed the
  `LegacyTermImport` Application child, all `import_legacy` paths, and the
  one-time cutover tooling now that ResultStore/Chat/Audit/Settings/ProjectRegistry
  are Postgres-only (or ephemeral) with no remaining `*.term` readers. Inlined
  minimal owned-payload `decode_term/1` (sobelow_skip) at the three internal
  call sites. Test/config cleanups removed legacy_root plumbing. The 212
  retirement bullet documented the cutover provision; this closes the window.
- **The mechanical verification stack — deleted whole (agent-gate rebuild).**
  `Harness.Verification` (+ check/result/verdict modules),
  `Harness.CheckStack` (+ Elixir/Rust presets), the `:verifying` run state,
  `review_green`, `max_review_iterations`, lander re-verification +
  `{:post_merge_red, _}`, the mechanical benchmark corpus
  (`Harness.Benchmark.*`, `priv/benchmarks/`,
  `Harness.Cron.CapabilityBenchmarkScheduler`), and the docs that specified
  them (`docs/agent-corpus-grading.md`, `docs/reviewer-pair-architecture.md` —
  replaced by `docs/agent-gate-workflow.md`).
- **Reviewer-pair lifecycle, step 3 — the deletion pass: judgment code is gone,
  the reviewer pair is the only path (Task 163, hand-built inline).** Every
  mechanism that interpreted *meaning* in procedural code is deleted; the
  cross-family reviewer (Tasks 161/162) absorbs the judgment. Net
  **−1,219 lines** in `lib/` + `config/` (+470/−1,689 across 32 files);
  **−1,702** for the whole pass including test rewrites (+959/−2,661, 66 files).
  - **Whole modules deleted:** `Harness.Run.FailureClass` (131 lines — regex
    failure classification), `Harness.Run.RepairPrompt` (100 — repair-prompt
    formatting), `Harness.Verification.BaselineFilter.Credo` (273 —
    finding-level baseline attribution).
  - **Repair loop** (`repair_attempts`, `max_repair_attempts`,
    `repair_prompt_kind`, `last_failed_check_signatures`, the verifying→running
    loopback), the **`:consulting` state + cross-agent-repair machinery**, the
    **semantic gate**, and the **quota regexes** deleted from the `Run`
    gen_statem (`run.ex` −545/+93). Operator steer survives as the only resumed
    invocation; its composed-input phase is renamed `:repair` → `:steer`.
  - **Baseline verification** (`run_baseline_stacks`, `mark_pre_existing`,
    `:persistent_term` cache, `:base_red`, `post_process` check plumbing)
    deleted from `Harness.Verification` (−173/+28); verdicts are pass/fail only.
    Inherited debt is no longer attributed away — the reviewer pays it down
    (regression scenarios rewritten against the reviewer path).
  - **`RetryPolicy` rewritten to backoff arithmetic only** (−136/+18):
    `new/1` + `backoff_ms/2`, no `quota_patterns`, no `decide`, no run wrapping.
    `Batch` no longer retries at all.
  - **The `repair_attempts` metric is renamed `review_iterations`** across
    `Result` / `Status` / `LogRecord` / KPI stack / capability scores /
    dashboards ("how much extra help did this run need", now fed by the
    reviewer).

### Changed

- **Oban dispatch goes crash-only (Task 163).** Any settled failure — including
  `worktree_failed` and `agent_spawn_failed` — cancels the job
  (`{:cancel, reason}`) and reverts the roadmap task to pending; a settled
  verdict is never re-run by the queue. Only pre-settle mechanical setup
  failures snooze, capped at 5 attempts
  (`{:cancel, {:mechanical_retry_exhausted, reason}}`), and each mechanical
  retry first runs `Worktree.cleanup_for_run/2` to remove the prior attempt's
  leftover worktree + `harness/<run_id>` branch (the branch-collision bug,
  absorbs Task 168).
- **Batch failover is reviewer-judgment-based (Task 163).** An adapter is marked
  unavailable when a run settles `{:review_stuck, _}` with an empty implementer
  diff — the reviewer's prose stuck-report rides in the
  `AgentRegistry.mark_unavailable/2` mark and the `:adapter_unavailable` /
  `:failover` batch events. No more quota-regex classification.
- **`ResultStore.Postgres.record_run/2` upsert never loses settled evidence
  (Task 163).** Re-recording a `run_id` COALESCEs rich evidence columns
  (verdict, outputs, reviewer fields; `review_iterations` takes GREATEST) so a
  sparse later write only updates bookkeeping. New migration adds
  `review_iterations` / `reviewer_adapter` / `reviewer_stuck_report` columns
  (run `mix ecto.migrate`).

### Added

- **Reviewer-pair lifecycle, step 2 — empty-diff and green verdicts route through
  the reviewer; `semantic_gate` → `review_green` (Task 162, hand-built inline).**
  An empty implementer diff is no longer judged by procedural code (the
  `:no_changes` disposition is unreachable from the run lifecycle): every run
  verifies, and what an empty diff *means* — already implemented vs nothing
  happened (e.g. quota exhaustion) — is the cross-family reviewer's call, framed
  by a scope-specific prompt (`:fix_red` / `:empty_diff` / `:green_conformance`).
  Green verdicts route through `route_green_verdict/1`: a project with
  `review_green: true` (the **default** — no unreviewed code lands) or a run with
  an empty implementer diff gets **exactly one** reviewer conformance pass; the
  check stack re-runs after the reviewer, and a wanted-but-unavailable reviewer
  fails OPEN to `:done` (green is ground truth — Task 158's lesson). The
  `Project.semantic_gate` mode enum (`:always` / `:auto_land_only` / `:off`) is
  **replaced by `review_green: boolean`**; legacy configs and persisted
  `term_to_binary` payloads are mapped at registry load (`:always` /
  `:auto_land_only` ⇒ `true`, `:off` ⇒ `false`, absent ⇒ `true`). The
  per-dispatch MCP/chat override param is renamed `semantic_gate` →
  `review_green` on `dispatch__task` / `dispatch__await`; `Run.Worker` job args
  carry `"review_green"`. The reject-into-repair-loop semantic gate
  (`:consulting` on green) no longer fires — its machinery is deleted wholesale
  in Task 163.

- **Reviewer-pair lifecycle, step 1 — `:reviewing` state: a cross-family reviewer
  agent fixes red worktrees inline (Task 161, codex delivery + reviewer salvage).**
  A red verdict now routes through `route_red_verdict/1` to a new `:reviewing`
  gen_statem state instead of the repair loop: a **cross-family reviewer adapter**
  (different agent family than the implementer; `select_reviewer/1` auto-picks,
  explicit `reviewer:` opt overrides) gets a fresh session in the SAME worktree
  with the task spec, implementer transcript tail, diff stat, and full
  failing-check output, and fixes inline — its own edits and commits. After each
  reviewer session harness **re-runs the check stack mechanically**; the
  reviewer's word is never the verdict. One mechanical knob:
  `max_review_iterations` (default 2; `0` settles `:failed` immediately — the
  test-env default via `config :harness, :run`). Iterations exhausted or no
  cross-family adapter available settles `:failed` with the reviewer's
  stuck-report as prose reason. `Run.Result` / `LogRecord` / `Run.Status` carry
  `reviewer_adapter`, `review_iterations`, `reviewer_stuck_report`; `StatusView` /
  `CompareLive` bucket `:reviewing` as repairing. The now-unreachable repair-loop
  routing functions are deleted; deprecated quota-pattern and cross-agent-repair
  tests are removed (their behavior is disabled by the `quota_patterns: []`
  interim config and is deleted wholesale in Task 163).

- **Cron schedule editing from the dashboard — boot-applied presets (Task 111).**
  `Harness.Cron.Settings` now persists the poll cadence alongside the 109/110
  autonomy switches (same `:cron_polling` config + term file), so
  `RoadmapPoller.schedule/0` / `cron_plugin/0` source it at boot, falling back to
  `@default_schedule` (`0 */2 * * *`) when unset. `SettingsLive` gained a preset
  picker (hourly / 2h / 6h / daily) backed by a closed `schedule_presets/0`
  whitelist — `set_schedule/2` rejects any non-preset key
  (`{:error, :invalid_preset}`), so a free-form crontab can never reach Oban. The
  schedule is **boot-applied** (the Cron plugin's crontab is built once at
  startup); a change takes effect on the next restart, and live runtime reconfig
  is deliberately out of scope. Current schedule + next tick already render via
  `RoadmapPoller.status/0`. `load_into_env/0` applies a persisted schedule only
  if still whitelisted (back-compat for records written before Task 111).

- **Verification baseline attribution — inherited red is no longer blamed on the
  agent (Task 153, codex delivery).** When a check fails, `Harness.Verification`
  now re-runs the same check stack against the dispatch base (`:base_ref`, the
  worktree's `base_sha`) in a throwaway detached worktree, cached per base SHA
  via `:persistent_term`. Checks that also fail on the unmodified base are
  marked `:pre_existing`; a run whose only failures are pre-existing settles
  with verdict/reason `:base_red` instead of `:fail` / `:verification_red` —
  never silently green, never agent-blamed — and the repair loop is not
  triggered for it. Generalizes the credo `BaselineFilter` precedent from
  finding-level to whole-check attribution.

- **Cron dispatch scrubs subscription-agent provider API keys (Task 154).**
  `Harness.Cron.RoadmapPoller` now persists per-agent env scrubs into
  `Run.Worker` job args for subscription-operated Claude and Codex dispatches
  (`ANTHROPIC_API_KEY` / `OPENAI_API_KEY`), while leaving Cursor/Grok/
  Antigravity/Pi args unchanged. Operators can override
  `:cron_polling, :subscription_env_scrubs` to intentionally run an agent on its
  inherited metered API key.

- **Runtime ProjectRegistry registrations persist to Postgres (Task 141, cursor
  delivery).** `Harness.ProjectRegistry.Persistence` upserts/deletes runtime
  `register/1` / `unregister/1` calls in a new `projects` table (name PK,
  `term_to_binary` payload); the registry restores persisted projects at boot —
  config-declared projects win on name conflict — so runtime registrations now
  survive a BEAM restart. Guarded by `:repo_enabled` with rescue/log
  degradation (registry stays functional without Postgres);
  `Harness.ProjectRegistry` moved after `repo()` in the supervision tree so the
  restore can read the database.

- **Per-project landing policy from the dashboard — Landing card +
  `Harness.Landing.Settings`.** The Settings page gains a Landing card: a
  per-project `manual` / `auto-land` select + target-branch input, persisted
  across restarts via a file-backed term store
  (`~/.harness/landing_settings.term`) that overlays the registration-time
  `landing_policy` / `target_branch` when a run initializes — arming auto-merge
  no longer requires hand-editing the registry via `iex`. Auto-land without a
  target branch is rejected (`{:error, :target_branch_required}`); `:manual`
  clears the branch. Also adds a **Dispatch now** button that enqueues an
  immediate roadmap poll (honoring the master kill-switch) instead of waiting
  for the next cron tick, with transient ok/error feedback via a `:notice`
  assign.

- **Autonomous dispatch routes on rmap's `assignee` field (Task 130, codex
  delivery).** `RoadmapPoller.task_agent/1` now routes on `assignee` — rmap's
  validated agent-routing field (../rmap task 40) — instead of overloading the
  free-text `model` LLM pin and the `cx`/`csr` markers. `assignee = "human"`
  tasks are skipped by autonomous dispatch (`:human_assigned`); missing
  assignees and assignees with no harness adapter (e.g. `droid`) fall back to
  `:claude`. `Roadmap.ready/1` and the `roadmap__ready` MCP docstring request
  `--fields id,assignee,markers`; the harness roadmap's agent-name `model`
  values migrated to `assignee`; `skills/harness-driver/SKILL.md` updated.

- **Postgres codec unit tests via fake repo.** The `LogRecord` ↔ row codec
  (tuple `agent_outcome_kind`, `$atom`/`$tuple`/`$list` jsonb markers,
  `TokenUsage` struct restore, never-raise contract) is now graded by the
  default suite through an injected in-process repo — the regression net for
  the `{:timed_out, :idle}` crash class, previously only covered by
  `:integration`-tagged tests the verification stack never runs. Also lifts
  project coverage back over the 80% gate (79.83% → 81.97%).

- **Autonomous capability-benchmark cron scheduler (Task 122, cursor delivery).**
  `Harness.Cron.CapabilityBenchmarkScheduler` closes the capability-trust loop:
  an Oban cron worker (default `0 3 * * *`, behind
  `config :harness, :cron_capability_benchmark` — `enabled: false` by default)
  selects the (agent, domain) cells `CapabilityScore.rebenchmark_candidates/1`
  flags as unmeasured or stale, prioritizes unmeasured > stale, caps cells per
  tick (`max_cells_per_tick`, truncations logged as deferred — never silently
  dropped), skips unavailable agents via `AgentRegistry`, runs the matching
  benchmark corpus items through `Batch.AgentEvaluation.compare/4`, and persists
  scores via `CapabilityScore.score_domain/4`. Fresh cells are never re-run.
  `Harness.Benchmark.as_roadmap_item/2` bridges corpus items to dispatchable
  roadmap items; `Harness.Oban` now composes the RoadmapPoller and scheduler
  cron entries into a single `Oban.Plugins.Cron` plugin. `status/0` /
  `next_tick/1` mirror the RoadmapPoller observability surface.

- **Run recovery — hold/steer/resume gen_statem API (Task 150, cursor delivery).**
  Operator-mediated mid-run recovery: `Harness.Run.hold/1` parks a struggling run
  in a new `:held` state at the next settle boundary (`hold(run, interrupt: true)`
  kills the agent and parks immediately); `steer/2` stashes operator feedback
  (append-accumulating); `resume/1` re-enters `:running` via the existing
  repair-resume path (`session: :resume` into the same worktree) carrying the
  operator prompt as `repair_prompt_kind: :operator_steer`. The lifetime timer is
  suspended while held and re-armed on resume; a `max_hold_timeout` safeguard
  (default 30 min, `:infinity` disables) settles `:failed` with reason
  `:hold_expired` so a forgotten hold can't leak a worktree. `steer/2` on a
  `session_resume: false` adapter (antigravity) returns
  `{:error, :resume_unsupported}`. `Run.Status` gains `held?`/`hold_reason`;
  `StatusView` classifies `:held` as in-flight. Backend half of
  docs/run-recovery-design.md; the dashboard Hold/Steer/Resume UI is a separate
  hand-built follow-on.

- **Capability score staleness/decay + recommend-agent routing (Tasks 120 + 121,
  codex delivery, one combined run).** Task 120: `CapabilityScore.freshness/2`
  classifies each persisted (agent, domain) score as fresh/stale against a
  configurable window (default 30 days, injectable `reference_time` for
  determinism); `discounted_composite_score/2` applies a stale discount (default
  0.5); `rebenchmark_candidates/1,2` lists stale + unmeasured cells as
  re-benchmark candidates — stale scores are flagged, never deleted. Task 121:
  `CapabilityScore.recommend/2` explore/exploit routing — an unmeasured
  (agent, domain) cell is an exploration candidate (not a low score), measured
  cells exploit the best discounted score, and a no-data domain falls back
  (default `:claude`, configurable). Surfaced as `Harness.Dispatch.recommend/2`
  + MCP tool `dispatch__recommend`, and wired into the dispatch path:
  `dispatch__task`/`dispatch__await`'s default adapter changed from `"claude"`
  to `"recommend"` so the orchestrator consults scores at the decision point
  (explicit adapter names bypass routing). New
  `ResultStore.list_capability_scores` callback on both File and Postgres
  backends; `Roadmap.ingest` now threads task `domains` tags onto the Item.

- **A/B agent-evaluation dashboard view (Task 81, `Harness.Dashboard.CompareLive`).**
  New LiveView at `/harness/compare` (launch form) and `/harness/compare/:comparison_id`
  (the grid) surfacing `Harness.Batch.AgentEvaluation.compare/4` side by side: one
  full-bleed CSS-grid lane per adapter, the verdict cell dominant and pass/fail
  deliberately asymmetric, with per-adapter metric rows (verdict, repair attempts,
  duration, first-pass red checks, diff size, tokens). Click a lane header to switch
  the lower transcript pane to that adapter (`JS.patch` with a `?tab=` param, so the
  pane is shareable). The synchronous `compare/4` runs in a spawned process and the
  lanes fill live from `RunFeed`, correlated by `(task_id, agent)` since `Run.Status`
  carries no `batch_id`; a reload reconstructs settled lanes from `ResultStore` run
  records. Reuses `Tokens` + `page_shell/1` + the Task-87 `transcript_view/1`; a new
  `.compare-*` token block carries the layout. Per-adapter transcripts are bounded
  assigns lists (the Task-87 `transcript_view` groups a full event list, which a
  per-event `stream/3` can't express — the MB-scale concern the `stream/3` AC guarded
  against is already met by the 500-event `Transcript` cap).

- **Capability scoring + persistence per (agent, domain) (Task 119, codex
  delivery).** `Harness.CapabilityScore` turns the per-adapter metrics
  `Batch.AgentEvaluation` already produces into a persisted composite score —
  success-rate-dominant, cost-to-green as tiebreaker — keyed by
  `(agent, domain, corpus_version)` with `scored_at`. Raw per-run metrics are
  retained alongside the composite so it can be retuned without re-running the
  benchmark; an unmeasured cell reads `:no_data`, distinct from measured-low.
  Persisted via new `ResultStore` callbacks (`save_capability_score` /
  `get_capability_score`) on both the File and Postgres backends
  (`capability_scores` table). Feeds Tasks 120 (staleness) and 121 (routing).

- **Dashboard/KPI SQL fast paths + file-store importer (Tasks 139 + 138, cursor
  delivery, one combined run).** The KPI ledger and run history previously
  loaded *every* persisted run record — transcripts included — into memory to
  compute scalar aggregates:
  - `ResultStore.aggregate_by_agent/1` — new behaviour callback; Postgres issues
    one `GROUP BY agent` aggregate query, the File backend falls back to
    `AgentKPI.aggregate/1`. KPILive renders identical numbers on both (golden
    parity test).
  - `list_run_records` gains `:limit` and orders by `inserted_at DESC`; list
    queries omit the `agent_output` bytea (only `run_id:` point lookups load
    transcripts). `StatusView` history drops the run-id string-sort recency hack.
  - `mix harness.import_results` — one-shot, idempotent file-store → Postgres
    importer (`--root` / `--repo` flags, tolerant decode, imported/skipped
    summary) for operators who want pre-cutover history.
  - Landing fix: `run_records` timestamps are now microsecond-precision
    (migration `20260602010000`) — at second precision, `inserted_at DESC`
    ordering was non-deterministic for runs recorded within the same second.

- **Parameterized `:rust` preset (Task 149, grok delivery).**
  `Preset.fetch(:rust, opts)` / `Preset.Rust.preset/1` accept `:target_dir`
  (threads `--target-dir` into clippy/test/build, omitted on fmt), `:release`
  (`false` ⇒ plain `cargo build`), `:timeout_per_check`, and `:env` (stamped
  onto every check via the `Check.env` field from Task 145). A heavy Rust
  project like rexex — shared cargo target dir, no redundant release build,
  `DATABASE_URL` for sqlx tests — is now expressible durably in config as
  `preset: {:rust, opts}` instead of a runtime-only registration hack.

- **Worktree provisioning — check-stack setup runs before the agent spawns
  (Task 147).** A freshly carved worktree had no `deps/` or `_build/`, so the
  dispatched agent's first `mix` command silently fetched and compiled every
  dep for minutes — long enough to trip the driver's idle/progress reflex and
  kill the run (observed on grok dispatches). The run now warms the worktree
  between worktree creation and agent spawn:
  - New `Harness.Verification.prepare/2` runs every resolved stack's `setup`
    commands (no grading checks) with `run/2`'s option and error vocabulary.
  - `Harness.Run`'s `:dispatched` state provisions after `Worktree.activate` +
    `Isolation.validate`; the agent only spawns into a warmed worktree. A
    provision failure settles the run `:failed` with
    `{:worktree_failed, {:setup_failed, _}}` — an environment error, never a
    red verdict — and the agent never spawns.
  - The Elixir presets (`preset/0`, `precommit/1`) declare a second setup step
    `mix deps.compile`, so the expensive dep compile happens at provision time
    and verification's own setup pass is a fast no-op.

- **Project attribution, roadmap rollup, and a task-level merge signal on the
  dashboard index.** The run tables showed task/run/agent but not *which project*
  a run belonged to, and the index gave no view of how much roadmap was left or
  whether settled runs ever landed. Three additions close that:
  - **Project column** on the active + history run tables (`status.project_name`).
  - **Roadmap panel** — per registered project, the open / done / total task
    counts plus how many tasks the lander has landed. Backed by a new pure
    `Harness.Dashboard.RoadmapSummary` (one `rmap list` per project, refreshed on
    a slow 30s `:roadmap_tick`; a `:roadmap_list` test seam mirrors the poller's
    `:roadmap_ready`). A project whose roadmap can't be read contributes a zero
    summary rather than crashing the panel.
  - **Landed column + unmerged-by-default history.** "Merged" is a property of
    the *task* (its `shipped_in`, written by the merge-train lander or a human
    salvaging the code) — **not** the run's terminal state, so a `:failed` run
    whose code is later salvaged and landed correctly reads merged. History now
    defaults to the actionable **unmerged** set (every open loop regardless of
    red/green), with a toggle (carrying the hidden-landed count) to reveal landed
    runs; the `Landed ✓<sha>` column shows the join. The slow tick re-streams
    history so a run drops out the moment its task lands.

- **Read-only configuration inspector on the operator settings page (Task 127).**
  A long-running harness node had no way to *see* how it was configured without
  shell access to read `config/config.exs` + `config/runtime.exs` and mentally
  resolve env-var overrides. `/harness/settings` now renders a "Configuration"
  card surfacing the resolved *effective* config grouped by concern — dashboard,
  run timeouts, verification, cron polling, repair/gating, notifications, result
  store, paths, worktree, retry policy, database — plus a registered-projects
  sub-section (source / roadmap / concurrency cap / check-stack + workdir).
  - New `Harness.Dashboard.ConfigInspector.resolve/0` (pure, declarative spec)
    reads each concern's app env and tags every row with a **provenance** pill:
    `default` / `config.exs` / `env: HARNESS_…`. Provenance is a documented
    heuristic — at runtime a compile default and a `config.exs` override are
    indistinguishable, so it keys on env-var presence first, then value-vs-default.
  - **Secrets never render**: `secret_key_base` shows `[redacted]`; the database
    section surfaces only `database` / `username` / `hostname`, never the password
    or a connection URL.
  - Rendered by a new pure `Harness.Dashboard.Components.config_inspector/1`
    component (sibling card on the existing cron/agent `SettingsLive` page; the
    nav link already existed). Read-only by design — runtime-mutable controls
    (cron autonomy, agent rotation) keep their own toggles on the same page.
  - **Made the inspector actionable** (post-review polish): every env-overridable
    row now shows the **knob** — the `HARNESS_…` env var that changes it — even
    when the key is at its default, so the operator always knows *how* to change a
    value despite the page being read-only. Millisecond durations render humanized
    (`30 min (1800000 ms)`), and a legend + read-only banner explain the
    provenance vocabulary and point at the live toggles above. Closes the "shows
    `default` but I can't set anything / doesn't explain what default is" gap.

- **Agent and model now visible on both the run dashboard and run-detail page.**
  Neither surface previously showed *which agent* (let alone which model) ran a
  given run — the run-detail header surfaced `Status.agent_kind`, which is the
  *outcome* kind (`:exited` / `:timed_out`), not the agent identity, and the
  index run tables had no agent column at all.
  - `Harness.Run.Status` gains an `agent` (identity atom, resolved at run start
    from the gen_statem's `data.agent_kind`) and a `model` field, distinct from
    the misnamed `agent_kind` (outcome kind, left as-is for compatibility).
  - `Harness.Run.LogRecord` gains a `model` field, parsed once at settle from the
    agent's transcript by the new `Harness.AgentModel.parse/2` (claude / cursor
    self-report the model — `claude-opus-4-8`, `Composer 2.5 Fast`; codex / grok /
    antigravity emit no model field, verified against captured transcripts, so
    they render "—"). The *requested* model (rmap task `model`) is a separate fact
    not present in agent output — capturing it is a possible follow-up.
  - Dashboard index `run_table` adds **Agent** + **Model** columns (live and
    history rows). Run-detail page adds a **Model** row that prefers the stored
    value and falls back to live-parsing the in-flight transcript, so a running
    claude/cursor run shows its model immediately.
  - Pre-change persisted records carry no stored `model`, so the index Model
    column reads "—" for them (no backfill); new runs populate it. The detail
    page still shows their model via the live transcript parse.

### Changed

- **Adapter/agent state consolidated onto Settings.** The `/harness` dashboard no
  longer renders the static **Adapters** table or **Unavailable agents** list — both
  duplicated what the Settings *Agents* card already owns. The dashboard is now purely
  operational (Roadmap / Active runs / Run history); the transient quota/`unavailable`
  signal is folded into the Agents card as a "paused" pill (the card's copy already
  referenced a "transient quota pause"). Drops the `:adapters` / `:unavailable` assigns
  and `list_adapters/0` from `Dashboard.Live`.

### Fixed

- **Empty-diff runs are verified instead of cancelled `:no_changes` (Task 159,
  codex delivery + reviewer salvage).** A run whose agent makes zero edits no
  longer short-circuits to `{:cancel, :no_changes}` before verification: when
  the agent completed normally (`kind: :exited`, no quota exhaustion) and the
  project has meaningful checks, harness grades the current branch state —
  green settles `:done` (the already-implemented case, e.g. rmap task 32 on
  cursor), red settles `:base_red`, and only a genuinely ungradeable no-op
  still cancels. The reviewer-salvaged gap: quota-exhausted/timed-out/crashed
  no-op agents stay failed (`normal_agent_completion?`), preserving
  quota-failover semantics. First landing reviewed-and-fixed by a cross-family
  agent per the reviewer-pair model (docs/reviewer-pair-architecture.md).

- **Baseline verification runs get the same diff-aware post_process as the agent
  worktree (Task 160, hand-built).** `run_baseline_stacks/4` never passed
  `:base_ref` into the baseline run's post-process opts, so
  `BaselineFilter.Credo` was a no-op on the baseline: any TagTODO tracked-debt
  comment on the base kept baseline credo `:fail`, and agent-introduced credo
  findings of the same check were then masked as `:pre_existing` →
  verdict `:base_red` — the run settled failed with `repair_attempts: 0` and the
  agent never got its own findings fed back. Observed live on both 2026-06-02
  interactive dispatches (runs `…cc989923` / `…69e683e9`). The baseline now
  re-grades by the same standard as the agent worktree, so inherited debt is
  filtered on both sides and agent faults stay `:fail` → repair loop fires.
  Genuinely-red bases (failures no post_process filters) still settle
  `:base_red`.

- **Post-green semantic gate fails open to `:done` when its grader is unavailable
  or disabled (Task 158, codex delivery).** A green verdict used to enter the
  semantic-gate consultation unconditionally when the gate was enabled — if no
  cross-family grader was dispatchable (or the operator disabled the grader), the
  gate rejected the green run and burned repair attempts on work the check stack
  had already passed. `Harness.Run` now routes green verdicts through
  `settle_green_verdict/1`: the gate is consulted only when it is enabled AND
  `semantic_gate_grader_available?/1` — otherwise the run settles `:done`
  directly. Mirrors Task 59's AuditReview availability semantics.

- **Interactive `dispatch-task` runs are now Oban-backed and restart-resilient
  (Task 156, codex delivery).** The MCP/chat fire-and-forget dispatch path now
  pre-generates a run id, persists it in the `Harness.Run.Worker` job args, and
  returns that id only after the Oban row is inserted. The worker reuses the
  stored id when it starts `Harness.Run`, so a BEAM restart can rescue/re-run the
  durable job instead of silently losing the run with no trace.

- **Orphaned `executing` Run.Worker rows are rescued at boot instead of
  zombie-ing forever (Task 157, codex delivery).** A BEAM restart mid-run used
  to strand the run's Oban job row in `executing` — never completing, blocking
  re-dispatch via the poller's unique gate, and pinning the rmap task
  `in_progress`. `Harness.Oban` now runs a boot-time reconcile sweep (a
  temporary Task child, after Oban / before QueueBootstrap) that flips
  `executing` `Harness.Run.Worker` rows back to `available` when no live run
  gen_statem exists, so the persisted job re-runs on the fresh node. The sweep
  is guarded by `Run.Supervisor.list_runs/0` — rows are never touched while any
  run is live — and a rescued row conflicts with (rather than duplicates) a
  re-dispatch of the same task.

- **Autonomous dispatch can now reach every registered agent, not just
  claude/codex/cursor.** Two stale 3-agent gates blocked grok/antigravity/pi end
  to end — surfaced live when an rmap `grok` task routed correctly but its run
  job was cancelled with `{:unsupported_adapter, …}`:
  - `Harness.Cron.RoadmapPoller` carried a hand-maintained `@assignee_agents`
    map covering only those three; a `grok` / `antigravity` / `pi` assignee
    silently fell back to `:claude` — skipped when Claude was disabled, or
    misrouted to a metered agent when enabled. Routing now resolves the
    `assignee` against `Harness.AgentRegistry` (the single source of truth), so a
    new adapter is dispatchable with zero poller edits. An assignee that names no
    harness adapter (e.g. `droid`) resolves to `{:unsupported_assignee, raw}` and
    is logged-and-skipped — never misrouted. A missing assignee still defaults to
    `@default_agent` (`:claude`).
  - `Harness.Run.Worker.agent_for_adapter/1` then re-narrowed the resolved agent
    with a stale `agent in [:claude, :codex, :cursor]` guard, cancelling any
    grok/antigravity/pi run as `{:unsupported_adapter, _}`. It now delegates to
    `AgentRegistry.agent_for_module/1` — any registered adapter is accepted; only
    a loaded module the registry doesn't know is cancelled.
  - `Harness.Roadmap.Item.t`'s `agent` field type (and the `Roadmap.ingest`
    `:agent` doc) listed only the original three despite `ingest` producing all
    six via `@valid_agents`; both now reference the registry's agent set.

- **Stale `Adapters`-on-index assertion broke the default suite (and falsified a
  dispatch verdict).** The dashboard refactor that moved adapter/unavailable
  state into Settings (cebe648) updated `live_test.exs` and
  `settings_live_test.exs` but missed `live_mount_test.exs`, leaving the default
  suite red on `development`. The first dispatch graded against that base
  (task 130, codex) got a false-red verdict for a failure it didn't cause. The
  assertion now matches the post-refactor index.

- **Flaky Task-150 hold/cancel test made deterministic (Task 152, grok
  delivery).** `run_test.exs` "cancel/1 from :held" raced `Run.cancel/1` against
  the graceful hold parking at the next settle boundary — under full-suite load
  the race lost and the test timed out at 60s. The test now subscribes to
  `RunFeed` and `assert_receive`s the `:held` status transition before calling
  `cancel/1`, so it genuinely exercises cancel-from-`:held`. Synchronization
  fix, no sleeps, no timeout bumps.

- **Postgres result store crashed the run gen_statem on tuple outcome kinds
  (`{:timed_out, :idle}`).** `Postgres.log_record_to_attrs/1` serialized
  `agent_outcome_kind` via `atom_or_string/1`, which has no clause for the tuple
  kinds in `Outcome.kind()` (`{:timed_out, _}`, `{:reflex_halted, _}`,
  `{:error, _}`) — so any run whose agent didn't exit cleanly raised a
  `FunctionClauseError` inside `settle/2`, killing the run process and discarding
  whatever was queued behind it (observed: a passing verification verdict). Two
  fixes: a dedicated kind↔string codec (tuples serialize as JSON `$tuple`/`$atom`
  marker text, bare atoms stay plain strings for back-compat with existing rows),
  and `record_run/2`'s rescue now covers serialization, so a future codec gap
  surfaces as `{:error, _}` to the caller's existing warning path instead of
  crashing the gen_statem. Regression coverage added to the shared
  `ResultStoreContract` so both File and Postgres backends roundtrip tuple kinds.

- **Crashed Oban-dispatched runs are now recorded and broadcast (Task 134, codex
  delivery).** When a supervised run process died before reaching its own
  `settle/2`, `Harness.Run.Worker.await_run` synthesized a `:failed` Result for
  Oban but never persisted it nor broadcast it — so a crashed cron/overnight run
  left zero `ResultStore` records and never appeared on the dashboard (the
  "ZERO records overnight" observation). The worker's `:DOWN` branch now routes
  the synthesized Result through the same path the happy path uses
  (`LogRecord.from_result` → `ResultStore.record_run` +
  `Run.Status.from_log_record` → `RunFeed.broadcast_settled`), built from what
  the worker has on hand (run/task/agent/adapter/project + wall-clock duration).
  Closes the backend residual of Task 134; the live-update UI half shipped
  earlier in 8bbbc5e.

- **Grok token usage now recovered from its on-disk session log (KPI showed 0).**
  Grok's headless `--output-format streaming-json` stdout — the stream harness
  captures over the Port — carries no token counts; its terminal `end` event is
  only `stopReason`/`sessionId`/`requestId`. So `Harness.TokenUsage.parse(:grok,
  …)` honestly returned empty and the KPI "Mean tokens" column read `0` for grok
  while cursor/codex showed real figures. Grok *does* record usage, but to a
  session log under `$HOME` (`~/.grok/sessions/<encoded cwd>/<id>/updates.jsonl`,
  cumulative `_meta.totalTokens`), which survives worktree teardown. New
  `Harness.TokenUsage.GrokSession` locates that file by the globally-unique
  `sessionId` (sidestepping the cwd percent-encoding; session id validated to
  the uuid charset so it can't traverse) and recovers the cumulative total.
  - `Harness.Run` accumulates grok usage by **replacing** (not summing) the
    running total with the recovered cumulative figure, since `--continue` repair
    attempts share one session log whose `totalTokens` already spans all attempts.
  - `Harness.TokenUsage.measured?/1` now treats a total-only usage (grok reports
    no input/output split) as measured, so the recovered figure surfaces in both
    the KPI rollup and the run-detail transcript token row.
  - Fix applies to grok runs settling after the change; a pre-fix run's persisted
    record keeps its `nil` total until re-run or backfilled.

- **Cross-agent transcript-rendering inconsistencies on the run dashboard.**
  Comparing live cursor/codex/grok runs surfaced four UX divergences in how the
  same dashboard renders different agents' transcripts:
  - **Cursor tool calls rendered as bare "OTHER" eyebrow rows.** The cursor
    parser assumed Claude's `assistant`/`tool_use` + `user`/`tool_result` block
    shape, but cursor actually emits `{"type":"tool_call","tool_call":{"<kind>ToolCall":{…}}}`
    (started/completed) and `{"type":"thinking","subtype":"delta"}` — all of which
    fell through to `:other`. Added explicit clauses: `tool_call` → `:assistant_tool_use`
    + `:tool_result` (name = inner key minus its `ToolCall` suffix; result surfaced
    from `tool_call.<kind>ToolCall.result`), `thinking` → `:thought` (the same
    reasoning lane grok uses). Cursor runs now render structured tool cards and a
    folded reasoning card instead of a flood of "OTHER" badges.
  - **Run-detail header showed "Agent kind: nil" for every live run.** The header
    surfaced `Status.agent_kind` (nil until termination) instead of the adapter
    resolved at run start. Now renders the resolved `@agent_kind` (`agent_label/2`),
    falling back to the Status field, so a running run's agent is legible.
  - **No token usage on the run-detail page.** Added a `Tokens` row
    (`token_label/2`) parsing the captured transcript with the same per-adapter
    parser the KPI ledger uses; agents that report no usage render "—".
  - **Codex's multiple `agent_message` items mashed into one wall of text.** The
    renderer folds consecutive `:assistant_text` (correct for grok's token deltas);
    codex now emits a trailing blank line per complete message so the fold separates
    them into paragraphs (grok's per-token text path is untouched).
  Found dogfooding non-default agents. (The `:unknown` "unknown chunk" rows for
  non-JSON agent output — codex skill-load stderr, grok ANSI noise — are kept
  by design: Task 86's "never silently drop" contract.)

- **Cursor token usage now parsed — the KPI page no longer shows blank tokens
  for cursor-dispatched runs.** `Harness.TokenUsage.parse(:cursor, …)` routed
  cursor through the Anthropic stream parser, which reads snake_case
  `input_tokens`; cursor actually reports cumulative usage on its terminal
  `result` event with **camelCase** keys (`inputTokens` / `outputTokens` /
  `cacheReadTokens` / `cacheWriteTokens`), so every cursor run parsed to all-`nil`
  (16 stored records measured nothing). Added a dedicated `parse_cursor/1` +
  `from_cursor_usage/1` reading the real shape; the stale "cursor mirrors
  Anthropic" test (which fed snake_case and so never caught this) is replaced
  with a real-cursor-shaped fixture. Found dogfooding non-default agents. (Grok
  is *not* affected: its `end` event can carry `usage` and `parse_grok/1` already
  extracts it defensively, but it isn't emitted every run/release — both captured
  grok runs' `end` events had no `usage` key, so all-`nil` is correct-when-absent.
  Antigravity is plain text with no usage. Surfacing all-`nil` as "—/not reported"
  rather than a misleading 0 on the KPI page is a display follow-up, not a parser bug.)

- **MCP tool names now use "-" (not "__") as the group/action delimiter.** Descripex
  emits `<group>__<action>` (e.g. `dispatch__task`); when MCP clients (grok, others)
  qualify as `<server>__<tool>`, this produced `harness__dispatch__task` (two "__"),
  causing "Skipping MCP tool" rejects for the entire harness surface. The fix is
  centralized in `Harness.Manifest` (the single source of truth for both the MCP
  server and `Harness.Chat.Tools`): post-process Descripex output, expose
  `tool_name_delimiter/0`, update the two reverse-lookup splits. All 35 tool names,
  docstrings, and tests updated at the convention source. Grok-style qualified names
  now contain exactly one "__". Added test asserting the invariant. Task 135.
- **The cron poller no longer re-dispatches completed-but-unlanded tasks every
  tick — the run lifecycle now claims a dispatched task `in_progress` on start.**
  Under `landing_policy: :manual`, a run could finish green yet stay unlanded, so
  the task remained `pending` and the next tick re-dispatched the same green work
  forever (Oban `{project, item}` uniqueness only dedups *in-flight*, not
  completed-then-pending). `Harness.Run.Worker` now best-effort claims the task
  `in_progress` before `start_run` (a failed writeback logs and continues, never
  fails the run) via the new `Harness.Roadmap.mark_in_progress/2`; a green-unlanded
  run *stays* `in_progress` (only an explicit land moves it to `done`), while a
  terminal failure reverts to `pending` (`Roadmap.mark_pending/2`, not `blocked`)
  so a later tick retries — transient failures snooze without reverting. Writeback
  owner is the run lifecycle, not the poller. Delivered by grok via harness
  dogfooding (run `run-1780277844276-9fec2836`, verdict `pass`), Task 131.
- **Grok (and any token-streamed) chain-of-thought now renders as one collapsed
  reasoning card instead of a wall of empty `THOUGHT` rows.** Grok streams
  reasoning token-by-token — one `{:system, kind: :thought}` event per token —
  and the run-detail transcript reducer emitted a separate block per event while
  the `eyebrow/1` renderer deliberately drops the `data` payload. A single thought
  therefore rendered as ~150 bare "THOUGHT" labels with the text discarded
  (the raw stream had every fragment; the parsed view threw it all away). The
  reducer now folds consecutive `:thought` events into one `:thought` block
  (mirroring the `:assistant_text` accumulator), rendered as a collapsed
  `<details>` "reasoning" card carrying the concatenated text — dim and secondary
  to assistant output. Found dogfooding a grok dispatch of Task 131.
- **Per-project Oban dispatch + landing queues now actually start at boot, so
  enqueued runs no longer sit `available` forever.** `Harness.Oban.ensure_project_queue/1`
  and `queue_headroom?/1` guarded queue starts on `Process.whereis(Harness.Oban)`,
  which is always `nil` — Oban registers its instance through `Oban.Registry`
  (a `{:via, ...}` name), never as a globally named process. The guard therefore
  short-circuited every start: config-registered projects' queues never left
  `[:cron]` at boot, and cron-enqueued `Run.Worker` jobs had no producer to run
  them (observed 2026-05-31: 5 jobs stuck `available` on `project_harness` until
  a manual `Oban.start_queue`). Both guards now use `Oban.whereis/1`, the
  registry-aware liveness check. Autonomous dispatch was inert before this fix
  (Task 133).
- **Autonomous cron polling no longer dispatches `handbuild` tasks headless, and
  now dispatches the whole parallel-safe batch per tick instead of one task.**
  `Harness.Cron.RoadmapPoller` selected work via `Harness.Roadmap.ingest(:next)`,
  which shells `rmap next` — a surface with no `--dispatchable`/negative-marker
  filter, so it returned `handbuild`-marked UI tasks that then idle-timed-out
  under headless dispatch (observed: task 127, a LiveView, dispatched to Claude).
  It also enqueued only the single `:next` task per tick. The poller now selects
  via new `Harness.Roadmap.ready/1` (`rmap ready --dispatchable --fields id,model,markers`),
  which excludes `handbuild` and returns the full deps-done set, and enqueues one
  `Run.Worker` per task — Oban's per-project queue caps concurrency at the
  project's `concurrency_cap` (the harness self-project now sets `concurrency_cap: 10`).
  Inserts are unique over `{project_name, item_id}` across non-terminal states, so
  a later tick won't re-enqueue an in-flight task. Each task routes to its agent
  via the `model` field (the harness roadmap's convention), then `cx`/`csr`
  markers, else `:claude`; a task whose agent is operator-disabled or
  quota-unavailable is skipped via `AgentRegistry.select/2`.
- **Run records (and chat sessions) written by a prior build are no longer
  silently dropped on read.** `Harness.ResultStore.File` and `Harness.Chat.Store`
  decoded their persisted `.term` files with `:erlang.binary_to_term(body, [:safe])`;
  `[:safe]` rejects any term referencing an atom not currently interned in the
  running BEAM, so a record/session whose `reason`/`agent`/`adapter` atom came from
  an older build failed to decode and vanished from the dashboard run history, the
  per-agent KPI ledger, and `load_batch/2` (observed: 30 of 45 real run records
  invisible). These are harness-owned files written by harness's own
  `term_to_binary`, not untrusted input, so `[:safe]` guarded a non-existent threat
  at the cost of dropping valid data. Both now decode without `:safe`; the existing
  `rescue ArgumentError` still catches genuinely torn bytes.

### Added

- **`roadmap__ready` MCP/chat tool.** `Harness.Roadmap.ready/1` — the parallel-safe,
  headless-dispatchable task set the cron poller fans out (`rmap ready --dispatchable`,
  `handbuild` excluded; Task 129) — is now descripex-`api()`-annotated, so it surfaces
  as `roadmap__ready` on the `/harness/mcp` endpoint and the in-process chat tool
  dispatcher. An external orchestrator can read the fan-out-safe batch as structured
  data without shelling rmap.
- **Per-agent enable/disable from the Settings page.** An operator takes an agent
  out of dispatch rotation (a flaky CLI, an exhausted paid plan, a model under
  evaluation) with a toggle on `/harness/settings` — an **Agents** card listing all
  six adapters with an enabled/disabled pill and a "not installed" hint when the CLI
  binary is off PATH. A disabled agent is skipped by `Harness.AgentRegistry.select/2`
  (the universal dispatch gate, so runs, batches, and cron ticks all honour it),
  returning `:no_available_agent` when no enabled+capable adapter remains.
  Operator-disable is **persisted** (`~/.harness/agent_settings.term`, mirroring
  `Harness.Chat.Store` / `Harness.Cron.Settings`; disable with
  `config :harness, :agent_settings, false`) and seeded into app env on boot — a
  durable operator decision, deliberately distinct from the transient,
  clears-on-restart quota hint (`available?/1`) it composes with (`select/2` needs
  both enabled AND available). Agents default ON; disabling is opt-in. Flips are
  audited at info level naming the actor. New module `Harness.Agent.Settings`.
- **Runtime cron-autonomy toggles — master + per-project (Tasks 109/110).** A
  persisted, dashboard-driven kill-switch for autonomous roadmap polling. The
  master flag (the fleet-wide incident switch) and a per-project flag are flipped
  at runtime from a dedicated **Settings page** (`/harness/settings`, linked from
  the navbar) — toggle switches over the existing dark design system, with a
  resolved-status pill and an armed/dispatching/paused state per project — no
  config edit, no restart. Effective autonomy is `master AND project`: a project dispatches only
  when both are on, so a new project stays non-autonomous (flag defaults OFF)
  until an operator opts it in, and the master switch pauses the whole fleet at
  once. The panel shows the resolved poll status (`RoadmapPoller.status/0`) and
  warns when master is ON but no project is enabled (nothing would dispatch).
  Flips are audited (info-level log naming the actor) and persisted to a
  file-backed term store (`~/.harness/cron_settings.term`, mirroring
  `Harness.Chat.Store`; disable with `config :harness, :cron_settings, false`),
  so a choice survives a BEAM restart — seeded back into app env on boot before
  Oban starts. The `Oban.Plugins.Cron` entry now registers **unconditionally**
  (previously gated on the boot-time `enabled` flag): the tick is always
  scheduled, and whether it *dispatches* is the live gate inside
  `RoadmapPoller.perform/1` — without this, toggling autonomy on from a
  disabled-at-boot node had no scheduled tick to act on. Per-project skips log at
  info level (no longer a silent debug line). `%Harness.Project{}` and
  `ProjectRegistry.register/1` are unchanged — absence-means-off lives entirely
  in the settings store.
- **Per-agent KPI aggregation over run records (Task 114).** `Harness.AgentKPI`
  rolls a list of `%Harness.Run.LogRecord{}` (e.g. from
  `ResultStore.list_run_records/1`) up by `agent` into a per-agent ledger:
  `success_rate` (`:pass` / total), `first_attempt_pass_rate` (`:pass` with zero
  repairs), `duration_ms` median + p90 (nearest-rank), mean tokens
  (input/output/total), mean `repair_attempts`, and a `cost_to_green` composite
  (mean total tokens per `:pass` run, `nil` when an agent has no green runs). No
  new capture — every input field already exists on `LogRecord`. Pure functions
  only: the caller supplies the records, so the rollup is testable without I/O.
- **Per-agent KPI dashboard (`Harness.Dashboard.KPILive`, Task 115).** A
  sortable per-agent trust ledger at `/harness/kpi` (linked from the dashboard
  topbar) that renders `Harness.AgentKPI.aggregate/1` over every persisted run
  record: run count, success rate, first-attempt-pass rate, mean repair
  attempts, mean tokens, and cost-to-green — one row per agent, every column
  click-to-sort. An empty store renders an explicit "no run records yet" state
  rather than a table of zeros. Reads the store at mount and re-aggregates on
  each `:harness_run_settled` fleet event (the only event that mints a new
  record). Resolves the Task 81 (`CompareLive`) relationship as a **deliberate
  sibling**: this is the fleet-wide aggregate ledger, Task 81 is the
  per-comparison A/B surface — neither subsumes the other.
- **Run change-set view on the run-detail page.** Each run now shows what it
  changed: an in-flight run lists the files the agent is editing (from its
  transcript tool calls), and a settled run shows the actual git diff — file
  list with `+/−` proportion bars and a colorized unified patch — read on
  demand from the run's `harness/<run_id>` branch (no diff is persisted). A
  branch the autonomous lander has already merged/cleaned up degrades to a
  graceful note. (`Harness.RunDiff`, `Harness.Dashboard.Live`,
  `Harness.Dashboard.Components`.)
- **JSON-native dispatch observe / control / fan-out surface.** The flat
  `dispatch__*` MCP + chat tool family gained the run-lifecycle half a JSON
  orchestrator was missing: `dispatch__status` / `dispatch__transcript` /
  `dispatch__transcript_events` follow a live run by `run_id`, `dispatch__cancel`
  kills it (idempotent), `dispatch__bundle` fans the next session-sized roadmap
  bundle out as one Oban-backed job per task (delegatable adapters only —
  claude/codex/cursor), `dispatch__compare` runs one task A/B across N adapters
  in isolated worktrees, and `dispatch__verdict_detail(run_id)` reads a settled
  run's per-failed-check captured output. The first three are generated by a new
  `Harness.Dispatch.RunTool` compile-time DSL (`defrun_tool/1`, schema-validated
  via `nimble_options`) that wraps the uniform `{:ok, _} | {:error, :not_found}`
  `Harness.Run` observers. `%Harness.Run.LogRecord{}` now carries `check_output`
  — the bounded (16 KB tail-truncated per check, failing checks only) stdout+stderr
  of each failed check — so `dispatch__verdict_detail` works after the run process
  is gone.

- **Persisted run history in the dashboard (Task 105).** The dashboard index and
  drill-down previously read only live state, so every settled run vanished from
  view on a BEAM restart even though it persists durably as a
  `%Harness.Run.LogRecord{}` under `~/.harness/results`. The index now renders a
  "Run history" table merged from the `ResultStore` (deduped against live runs —
  the live entry wins — newest-first, capped), and drilling into a settled run
  rebuilds its status snapshot (`Harness.Run.Status.from_log_record/1`) and
  replays its transcript from the record via the per-agent parser. Display-only;
  no new storage layer. `mix harness.status` terminal output and the topbar
  tallies stay live-only.

  The dashboard run tables are now **event-driven**: a new fleet PubSub feed
  (`Harness.Dashboard.RunFeed`, topic `harness:runs`) carries
  `{:harness_run_update, status}` on each non-terminal run transition and
  `{:harness_run_settled, status}` on settle, and both tables are
  `Phoenix.LiveView` streams patched per-row from those messages. This replaces
  the previous 1-second tick that re-read and decoded the entire persisted
  results directory from disk on every tick per connected client — history now
  loads once at mount and patches on settle. Sidebar metadata (projects,
  adapters, quota) refreshes on a slow 5-second metadata-only tick (no disk).

  The dashboard **project filter** now works: runs carry a `project_name`
  (threaded onto `Harness.Run.Status` and `%LogRecord{}` from the run's
  `%Project{}`), and the project switcher is a `phx-change` form (a bare
  `<select phx-change>` outside a form silently dropped the event), so selecting
  a project narrows both the active and history tables to that project and "All
  projects" restores the full view. Records persisted before `project_name`
  existed decode as "no project" and appear only under "All projects".

- **Mergeable-bar verification preset — `:elixir_precommit` (Task 97).** A green
  `:elixir` preset verdict could still be unmergeable under the project's own
  `mix precommit` (the divergence surfaced on Task 94: harness graded green
  while the project's 80% coverage gate measured 75.92%). The new
  `:elixir_precommit` preset mirrors that mergeable bar — on top of the default
  stack it adds `format --check-formatted`, `compile --warnings-as-errors`, a
  coverage threshold on `test`, and `doctor --raise` — so a project opts into
  "verdict ⇒ mergeable" via `preset: {:elixir_precommit, cover_threshold: 80,
  exclude: [:integration]}` in its registration config. The gates are ordinary
  `Harness.Verification.Check`s, so they flow through the existing per-check
  verdict display in the dashboard run-detail. The harness self-project now
  registers against `:elixir_precommit`; `:elixir` stays the lighter default.

- **Blocking dispatch — `dispatch__await` (Task 103).** A blocking companion to
  `dispatch__task` for the chat/MCP surface. Where `dispatch__task` returns a
  `run_id` the orchestrator must then poll, `Harness.Dispatch.await/5`
  (`dispatch__await`) subscribes the calling process to the run and **blocks
  until it settles**, returning a compact verdict summary (state, reason,
  per-check results, repair attempts, diagnostics) as the tool result — a
  tool-equipped LLM driving harness gets the answer in one call instead of a
  poll loop. The wait is bounded by a `timeout_ms` argument (default 30 min);
  on expiry it returns a structured `:timed_out` summary carrying the `run_id`
  (the run keeps going and stays observable/cancelable) rather than wedging the
  tool call. The bulky check output and raw agent transcript are dropped from
  the summary; read the `%Run.Result{}` / `LogRecord` for those.
  `dispatch__task` (fire-and-forget) is unchanged alongside it.

- **Per-run token capture — efficiency signal.** Harness now parses each
  adapter's raw transcript for input/output token counts (`Harness.TokenUsage`)
  and threads them through `%Harness.Run.Result{}`, `%Harness.Run.LogRecord{}`,
  and `%Harness.Batch.AgentEvaluation.Entry{}` — so an A/B comparison can weigh
  *token efficiency* (did the adapter solve the task in 50k tokens or 500k?),
  not only the binary pass/fail verdict, and cumulative burn becomes the input
  signal for predictive quota fail-over. Counts are summed across repair
  attempts, so a multi-attempt run's burn is attributable. Per-adapter parsing
  (Claude/Cursor stream-json `usage`, Codex `turn.completed`, Pi
  `message_update` deduped by `responseId`, Grok terminal `end`); a wire format
  that carries no usage records an empty usage (all-`nil`) and never crashes.
  Not dollar accounting — agents run on flat subscriptions.

- **Per-stack working directories — multi-language monorepos.** A project now
  holds a *list* of check stacks (`%Harness.Project{}.check_stacks`) instead of
  one, and each `%Harness.CheckStack{}` carries a `workdir` (relative to the
  worktree root). Because a git worktree is always repo-root-granular,
  `Harness.Verification.run/2` runs each stack's checks in its own
  subdirectory and flattens the results into a single verdict (green iff every
  stack is green). This lets a polyglot repo — e.g. a Rust crate in `rust/`
  next to a Phoenix app in `elixir/` — be graded correctly from one
  repo-root worktree; previously checks always ran at the worktree root, so a
  subdirectory build (rexex's `rust/Cargo.toml`) failed unrecoverably. Project
  registration gains a `stacks: [[preset:/check_stack:, workdir:], …]` form;
  singular `preset:`/`check_stack:` registration (and the `:check_stack` /
  `:checks` run options) remain valid as the one-stack-at-the-repo-root case.
  A misconfigured `workdir` now returns a clear `{:workdir_not_found, dir}`
  instead of a cryptic per-tool "manifest missing" failure.

- **v0_8 chat-orchestrator surface — roadmap browsing, playbooks, flat
  dispatch.** Builds on the v0_7 chat/MCP foundation so an orchestrator can
  pick *and* dispatch work end-to-end through tools, never by shelling `rmap`
  into the live checkout. `Harness.Roadmap.list/2` + `next_bundle/1`
  (`roadmap__list` / `roadmap__next_bundle`) expose a registered project's
  roadmap as JSON-native maps. `Harness.Playbooks` (`playbooks__list` /
  `playbooks__get`) serves version-controlled orchestration recipes from
  `priv/playbooks/*.md`, surfaced in the dashboard chat as prefill chips.
  `Harness.Dispatch.task/4` (`dispatch__task`) collapses the struct-passing
  `ingest → start_run` flow into one flat call taking only JSON scalars
  (project name, task selector, adapter, scrub-key) and returning a
  `run_id` — with the Claude OAuth secret-scrub and the non-delegatable
  ingest-then-dispatch two-step handled internally. The MCP `tools/list`
  now excludes struct-arg tools a stateless JSON caller cannot drive
  (`supervisor__start_run`, the `batch__*` / `agent_evaluation__*` tools);
  they remain on the full in-process Elixir driver surface. Companion fixes:
  keyword-typed params decode from JSON objects without crashing
  `Keyword.get/3`, and integer-keyed `tasks.toml` ids coerce to strings on
  ingest.
- **Chat session persistence + index page (Task 93).** Chat transcripts now
  survive a BEAM restart. `Harness.Chat.Store` is a file-backed term store
  (one `:erlang.term_to_binary` file per session under
  `config :harness, :chat_store, root: …`, written via a `.tmp` sibling +
  atomic rename; `false` disables it). `Harness.Chat.Session` persists its
  messages after each completed turn (bounded to the most recent 200,
  mirroring the live buffer cap) and rehydrates them on init, so reopening
  `/harness/chat/<session_id>` replays the prior turns. The bare
  `/harness/chat` route is now a session **index** listing live sessions
  (`Harness.Chat.Supervisor.list_sessions/0`) merged with persisted-but-dead
  ones — each with a derived label, message count, last-activity, and a deep
  link; a "New chat" button mints a fresh session.
- **v0_7 chat orchestrator (5 shipped, 1 superseded).** Harness now ships
  a third consumer surface alongside the verified-run lifecycle and the
  cheap driver path: a natural-language chat session backed by `claude -p`
  on the Claude subscription tier, with the same harness toolset exposed
  externally as a spec-compliant MCP server. `Harness.Chat.Session` runs
  the multi-turn tool-call loop; `Harness.Chat.Claude` is the default
  backend (raw-Port spawn of `claude -p --output-format stream-json`,
  `ANTHROPIC_API_KEY` scrubbed to force OAuth/subscription, per-session
  cwd for `--continue` resume); `Harness.Dashboard.MCPServer` (anubis_mcp,
  JSON-RPC 2.0 over Streamable HTTP at `/harness/mcp`) exposes the toolset
  to external orchestrators via standard `.mcp.json` HTTP transport;
  `Harness.Chat.Tools` is the single registry both the in-process loop
  and the external MCP surface dispatch through. Non-tool chat works
  end-to-end via the dashboard chat panel.
- **Live MCP tool-use end-to-end (Tasks 83 + 84).** The anubis Streamable
  HTTP transport now starts cleanly under `iex -S mix` — `claude -p`'s
  `initialize` (protocol "2025-11-25") returns 200, `tools/list` surfaces
  the harness manifest, and a tool-needing prompt drives a real
  `tools/call` round-trip the model summarises back. Fix was a one-line
  `transport: {:streamable_http, start: true}` on the `MCPServer` child
  spec in `Harness.Application`: anubis's auto-detect for whether to
  start the transport falls through to `:phoenix, :serve_endpoints`,
  which is `false` for harness because it's not a `phx.server` app
  (the dashboard is one opt-in surface, not the app's primary identity).
  Task 84 added `Harness.Dashboard.ErrorHTML` so the formerly-cascading
  500 — `Phoenix.Template` crashing on a missing template while trying
  to render the underlying error — no longer hides real stack traces.
- New dep `{:anubis_mcp, "~> 1.6"}` (Task 79 v1 audit rework). Direct
  runtime dep that supplies the MCP server behaviour and Streamable HTTP
  transport plug; transitively pulls in `peri` (validator) and `finch`
  (HTTP client) — Bandit on 4018 forwards `/harness/mcp` to it.
- Dev environment now self-registers the harness checkout as the default
  `"harness"` project on boot (Task 72). New `config/dev.exs` populates
  `config :harness, :projects`; `config/config.exs` conditionally imports it
  via `if config_env() == :dev`. `iex -S mix` therefore exposes
  `Harness.ProjectRegistry.lookup("harness")` without a manual
  `register/1` step, making the dispatch examples in
  `skills/harness-driver/SKILL.md` and `docs/dogfooding-workflow.md`
  literally true against the live node. `:test` and `:prod` are unchanged
  (no auto-registration). `config/dev.exs` now also conditionally imports a
  gitignored `config/dev.local.exs` (template: `config/dev.local.exs.example`)
  so operators can register host-local target projects without dirtying
  tracked config — the local file's `config :harness, :projects` call
  replaces the default list, so it must repeat the `"harness"` self-entry.
- Same-task A/B agent evaluation (Task 33). `Harness.Batch.AgentEvaluation.compare/4`
  fans one roadmap item to N adapters in parallel under the existing batch fan-out;
  `Harness.Batch.run_pinned/3` is the lower-level entry that pairs each item with a
  specific adapter. Per-agent metrics (verdict, repair_attempts, duration_ms,
  first_attempt_failed_check_count, agent_diff_size) collect into a `Comparison`
  struct as an additive layer — the verification stack stays the binary pass/fail
  grader. Adapter fail-over never crosses pins.
- Cross-agent grader as an opt-in repair-loop move (Task 59). When the same
  verification check fails twice in a row, the `Harness.Run` gen_statem can spend
  one repair attempt routing the failing diff through `Harness.AuditReview` for an
  opposite-agent verdict (Codex grading Claude, Claude grading Codex), then thread
  the rationale into the same-agent's next repair prompt. Disabled by default
  (`config :harness, :cross_agent_repair, enabled: false`); `:grader` required for
  implementers outside the `:claude ↔ :codex` auto-pair.
- Orchestration playbooks (`Harness.Playbooks`). Version-controlled markdown
  recipes — dispatch-single-task, dispatch-bundle, ab-adapter-compare,
  audit-grade-fix — embedded at compile time from `priv/playbooks/*.md` and
  surfaced as `playbooks__list` / `playbooks__get` tools on the same chat/MCP
  surface, so the orchestrator can fetch a ready-made tool sequence instead of
  assembling one.
- Structured roadmap browse (`Harness.Roadmap.list/2` + `next_bundle/1`,
  tools `roadmap__list` / `roadmap__next_bundle`). Resolves a registered
  project name to its roadmap and returns tasks/bundles as JSON-native maps, so
  the orchestrator picks a task id through a harness tool rather than shelling
  `rmap` from harness's own cwd (wrong root, and broken for `{:github, _}`
  sources).
- Run-detail transcript reworked from a raw stream-json `<pre>` dump to a
  chat-style parsed-event view (`<.transcript_view>`), grouping assistant text,
  tool-call/result pairs, system lines, and passthrough output; `?raw=1` on the
  run URL falls back to the legacy raw buffer.

### Changed

- **Semantic gate decoupled from auto-land (Task 123).** The cross-family
  semantic gate (Task 99) re-checks a green verdict against the task's
  acceptance criteria with an opposite-family grader, but its trigger was
  hardcoded to "on iff the project would auto-land". harness's own self-project
  lands manually, so its dogfooding dispatches ran with the one AC-aware check
  off — Task 108 settled green while objectively incomplete and was
  hand-finished on land. The trigger now consults a project-level
  `semantic_gate` mode on `%Harness.Project{}` — `:always` (gate every green
  run, even under manual landing), `:auto_land_only` (the default; preserves the
  original gate-iff-auto-land behaviour), or `:off` (never gate). A per-dispatch
  `semantic_gate: [enabled: true | false]` run opt — surfaced as a `semantic_gate`
  boolean on the `dispatch__task` / `dispatch__await` tools — forces the gate
  on/off for a single run regardless of landing policy. Default behaviour is
  unchanged (manual-landing projects stay un-gated unless explicitly enabled);
  the harness self-project registration (`config/dev.exs`) opts into
  `semantic_gate: :always` so its dogfooding now gets green-verdict scrutiny.
  The gate machinery (grader pairing, sentinel extraction, `:semantic_rejection`
  repair route) is reused from Task 99 unchanged — only the when-it-fires
  predicate moved.
- MCP surface reworked from a custom REST endpoint (`Harness.Dashboard.MCP`,
  `GET /harness/mcp/tools` + `POST /harness/mcp/call`) to a spec-compliant
  MCP server (`Harness.Dashboard.MCPServer`, JSON-RPC 2.0 over Streamable
  HTTP via `anubis_mcp`) on the same `/harness/mcp` path (Task 79 v1 audit
  rework). External consumers can now drive harness via standard
  `.mcp.json` HTTP transport — a prerequisite for Task 82's `claude -p`
  chat backend. `use Anubis.Server` provides `initialize`, `ping`, and
  prompts/resources defaults via a catch-all clause appended by
  `@before_compile`; harness overrides `tools/list` + `tools/call` to
  reuse `Harness.Chat.Tools` (the in-process chat orchestrator's registry
  + dispatcher), giving one source of truth for both surfaces. Supervised
  process gated on `:dashboard, :enabled` because the Streamable HTTP
  transport requires the Phoenix endpoint.
- `Harness.Chat.Schema.validate/2` now accepts both string-keyed and
  atom-keyed JSON-Schema maps via a single internal `fetch/3` helper.
  Previously only string keys (`%{"type" => "object", ...}`) validated;
  atom-keyed schemas (`%{type: "object", ...}` from
  `Descripex.MCP.tools/1`) silently no-op'd and let downstream code
  emit a generic `path: "#"` violation. Now the validator produces
  precise per-field violations (`path: "#/name"`) regardless of key style.
- `Harness.AgentAdapter` now exposes `permission_flag/2` and `resume_args/1`
  as shared public helpers, hoisted out of the Antigravity / Claude / Cursor
  / Grok / Pi adapters where they were byte-identical (same spirit as
  Task 27's classify/terminate/model_args hoist and Task 39's rule-injection
  hoist). `permission_flag/2` is term-agnostic — it returns the raw stored
  value, so adapters with string-flag modes (Antigravity/Claude/Grok) and
  Cursor's list-flag mode all flow through the same helper. Behavior
  preserved; error tuples (`:unsupported_permission_mode`,
  `:unsupported_session_token`) unchanged. Codex keeps its own
  permission/session shape (id-based resume, list-of-atoms modes) and does
  not adopt either helper.

### Fixed

- Multi-required-param tools dispatched arguments to the wrong positions
  (descripex 0.7 `param_order`). `Harness.Chat.Tools` ordered the positional
  `apply/3` args by `Map.keys/1` (hash order), so a tool like `roadmap__list`
  could receive its `status` value in the `project_name` slot. Now ordered by
  declaration via descripex 0.7's `param_order`; bumped `{:descripex, "~> 0.7"}`.
- Correctness + hardening pass from an independent multi-agent review of the two
  newest subsystems (chat/MCP, Oban dispatch) plus the OTP core. Notable fixes:
  the orphan-kill race in `AgentAdapter.OSProcess.kill/1` (the OS process could be
  reaped and its pid recycled before the external `kill` landed, so the signal now
  precedes the port close); a `MatchError` crash in `Worktree.diff_size/1` on
  unexpected `git diff --numstat` output (binary files); `Worktree.Isolation`
  allowlist patterns containing `/` (e.g. `config/*.exs`) now glob against the full
  path instead of the basename, so they actually match; chat-session terminal
  events (`loop_detected`, `backend_error`, `max_history_bytes`) now broadcast to
  stream subscribers like the abort path already did; UTF-8-safe truncation in the
  dashboard chat buffer (a byte-count prefix no longer splits a multi-byte
  codepoint); a catch-all in `Dashboard.MCPServer` so a novel `Tools.dispatch`
  error shape can't crash the request handler; `Chat.Tools` now distinguishes an
  explicit `null` argument from an absent one; the Oban worker now snoozes
  transient setup failures (boot-race project lookup, ingest/start-run hiccups)
  instead of permanently cancelling them, preserving Oban's restart-resilience,
  while genuinely malformed job data still cancels; `ResultStore.File` writes are
  now atomic (sibling `.tmp` + `File.rename/2`) so a racing reader can't observe a
  torn term file; and `Oban.QueueBootstrap` logs (rather than silently swallowing)
  a Postgres-not-up-at-boot failure.
- `Harness.ResultStore.File.list_run_records/2` now logs and skips undecodable
  term files instead of halting on the first one (Task 73). Previously a single
  atom-stale or corrupt file under `~/.harness/results/runs/` returned
  `{:error, {:invalid_term_file, _}}` for the whole query, masking every
  healthy sibling — breaking the Tidewave dispatch-and-observe pattern
  documented in `skills/harness-driver/SKILL.md`. `collect_records/2` now
  reduces with `Enum.reduce/3` (no short-circuit on `{:error, _}`),
  `Logger.warning`s the reason, and returns `{:ok, [healthy_records]}`.
- Batch test gate-file hygiene no longer leaks stale coordination files or
  orphaned polling shells (Task 70). Gate paths now register per-test cleanup,
  the fake adapter's shell waiter exits if it becomes reparented, and the batch
  test module clears `harness-batch-gate-*` files before and after the suite.
- `Harness.Run` now skips main-checkout pollution detection for adapters that
  declare `worktree_isolation: true` (Task 66). The capability is treated as the
  trust boundary: verified-isolation adapters no longer fail with
  `:checkout_polluted` because an operator or parallel session changed the
  source checkout while the agent worked in its run worktree. Adapters declaring
  `worktree_isolation: false` are still rejected before spawn.
- `Harness.Batch.fill_slots` no longer settles the entire pinned queue when one
  pinned adapter is unavailable (Task 67). In non-pinned mode every queued item
  shares the same adapter list, so one select failure still settles the whole
  queue (unchanged); in pinned mode (`run_pinned/3`, `AgentEvaluation.compare/4`)
  each slot owns its own adapter, so only the head is settled and the rest
  recurse with their own pinned adapters. Surfaced by the Round-5 audit of the
  Task 33 A/B mode delivery.
- `Harness.Batch.AgentEvaluation.from_batch/3` now raises `ArgumentError` on
  adapter/results length mismatch (Task 68). The previous `Enum.zip` would
  silently truncate to the shorter list, dropping entries from the comparison
  without telling the caller.
- `Harness.Worktree.Isolation` pollution allowlist now tracks both source and
  destination of `R old -> new` porcelain lines (Task 69) — an agent moving
  `lib/foo.ex` → `.claude/foo.ex` no longer evades pollution detection because
  the destination is allowlisted. The default allowlist gained a `**/<name>`
  recursive-basename pattern (gitignore-style); `.DS_Store` upgraded to
  `**/.DS_Store` so `docs/.DS_Store` is also ignored, not just the repo-root
  copy.
- Codex adapter now pins its working root via exec-level `--cd <worktree>` in
  addition to the Port's `:cd` (Task 41). Without the flag, Codex's heuristic
  workspace resolution could follow a linked worktree's `.git` pointer back to
  the main checkout's common git-dir and silently edit the parent repo — same
  shape as Task 32's Antigravity bug.
- `Harness.Worktree.Isolation` checkout-pollution diff now filters porcelain
  lines against an allowlist (Task 60). Defaults cover `.claude/`, `.DS_Store`,
  and common editor lock/temp files; overridable per project
  (`%Harness.Project{}.pollution_allowlist`), per run
  (`Harness.Run.Supervisor.start_run/4`'s `:pollution_allowlist`), or via
  app config. Roadmap files are deliberately NOT allowlisted — a genuine
  agent mutation to roadmap state is still a bug worth catching.
- Failure classification (Task 64) now clips `Outcome.output` and each
  `CheckResult.output` to its trailing 4 KiB before quota-pattern matching.
  Agents constantly read source and docs containing the trigger words
  (`quota`, `rate limit`, `subscription`), so matching the full stream-json
  transcript was wildly false-positive-prone — a benign mid-run source read
  could short-circuit the repair loop with a false `:quota_exhausted`
  classification. Terminal API errors (`billing_error`, HTTP 429, etc.)
  still detect correctly when they appear in the agent's terminal envelope.
- Dashboard transcript pane now backfills on mount instead of starting empty
  (Task 63). The per-run transcript at `/harness/runs/:run_id` was fed by
  fire-and-forget `Phoenix.PubSub` broadcasts, so opening the page mid-run
  showed "Waiting for output…" until the next chunk arrived — often minutes
  later for a quiet Claude session. The `Harness.Run` gen_statem now owns a
  bounded 200 KiB transcript buffer + a monotonic seq counter; the driver's
  `:on_output` callback sends each chunk to the gen_statem (which appends and
  re-broadcasts with seq); the LiveView subscribes first, fetches the buffer
  via the new `Harness.Run.transcript/1`, then drops PubSub messages whose
  `seq <= last_seq` to dedup chunks that landed during the snapshot call.
  Broadcast tuple is now `{:harness_transcript, run_id, seq, chunk}` (was
  3-element). `Harness.Dashboard.Transcript.append/3` is the shared trim
  helper so producer and consumer agree on the 200 KiB cap.

### Added

- Phoenix LiveView dashboard with embedded Oban Web (Task 50, closes milestone
  v0_5). `Harness.Dashboard.Endpoint` boots a standalone Bandit listener on
  port 4018 (configurable via `:harness, :dashboard, port:` or
  `HARNESS_DASHBOARD_PORT`), gated by `:dashboard, :enabled` plus a
  `Code.ensure_loaded?(Bandit)` check so mountable consumers can route the
  LiveView into their own endpoint instead. `Harness.Dashboard.Router` mounts
  `oban_dashboard("/harness/oban", oban_name: Harness.Oban)` for queue-centric
  introspection, then `live("/harness", ..., as: :dashboard)` and
  `live("/harness/runs/:run_id", ..., as: :dashboard)` for the harness-native
  view. `Harness.Dashboard.Live` renders a project switcher off
  `Harness.ProjectRegistry.list/0`, per-bucket counts and an active-run table
  off `Harness.StatusView.snapshot/0` + `classify/1`, and a per-run drill-down
  off `Harness.Run.status/1` — kept fresh by a 1s `:tick`. A live transcript
  pane subscribes to `Phoenix.PubSub` topic `harness:run:<id>:transcript`,
  fed by a new `:on_output` callback on `Harness.AgentAdapter.Driver.run/3`
  via `Harness.Dashboard.Transcript.broadcast/2` — every output chunk the
  agent emits is published to the topic, the LiveView keeps the last 200 KiB
  in a bounded buffer. Bandit flipped `optional: true` so a mountable
  consumer is not forced into a second HTTP server.
- GitHub project sources: `%Harness.Project{}` now accepts `source: {:github, url}`
  alongside the existing `{:local, path}`. On first run, harness clones the URL
  into a per-project cache directory under `:harness, :project, :cache_root`
  (default `~/_DATA/harness/projects`); on every subsequent run, harness
  `git fetch`es and fast-forwards the default branch, so a run never grades
  against a stale `main`. Cache-recovery is transparent: if the cache directory
  was removed between runs, the next call re-clones. New modules
  `Harness.Project.Source.Local` and `Harness.Project.Source.Github` carry the
  per-variant surface (`url/1`, `local_path/2`, `ensure_local/2`).
  `Harness.Worktree.create/2` now calls `Project.ensure_local_repo/2` before
  branching, so a `{:github, _}` project transparently boots from a fresh clone
  or a fetched cache. (Task 47)
- Precommit gate now fails on Sobelow findings (`sobelow --exit --skip`) and
  ships a `mix sobelow.baseline` alias for deliberately marking the current
  findings as skippable.
- Oban-backed dispatch for registered projects: runtime deps now include Oban,
  Ecto SQL, and Postgrex; `Harness.Repo` owns the Postgres connection; Oban
  jobs persist one run per roadmap item in per-project queues named
  `project_<name>`; `Harness.Run.Worker` spawns the existing run gen_statem and
  maps terminal results onto Oban's `:ok` / `:snooze` / `:cancel` worker
  return contract. (Task 48)
- `Harness.Worktree` — per-run git worktree lifecycle: `create/2` carves an
  isolated working directory and `harness/<id>` branch out of a target repo so
  concurrent runs never collide; `commit/2` captures the agent's work as a
  commit on that branch; `finish/3` makes the keep-or-teardown decision
  (tear down on success, retain on failure for inspection — configurable);
  `remove/1` is the unconditional teardown. Teardown removes only the working
  directory — the branch and its commits are the run's deliverable.
- `Harness.Worktree.Sweeper` — boot-time orphan reaper. A run that crashes
  before `finish/3` leaves its worktree behind; the sweeper runs once at
  application start, self-discovers parent repos from leftover worktrees, and
  reaps every orphan that is not a deliberately-retained failure.
- Worktree root is configurable via `:harness, :worktree` (`base_dir`,
  `retain_on_failure`, `sweep_on_boot`) and the `HARNESS_WORKTREE_ROOT` env var.
- `Harness.Roadmap` — ingests a task from an rmap roadmap (by id or the next
  pending one) and renders it as a ready-to-run agent prompt. Shells out to the
  `rmap` CLI (`show` / `next` / `delegate`) rather than parsing the roadmap
  itself, keeping rmap the single source of truth. The input half of the loop.
- `Harness.AgentAdapter` behaviour — the contract every headless coding-agent
  adapter implements: a capability declaration, headless-command construction,
  raw-output capture with termination detection, and cancellation. Raw
  passthrough only — no normalized event model. Agents are spawned over an OTP
  port through a `/bin/sh` wrapper that hands them a stdin already at EOF, so a
  headless CLI never stalls peeking for piped input.
- `Harness.AgentAdapter.Claude` — the first concrete adapter: drives Claude Code
  headlessly (`claude -p`, raw `stream-json` output, `--permission-mode
  bypassPermissions` for unattended runs, `--continue` session resume against
  the per-job worktree).
- `Harness.AgentAdapter.Codex` — the second concrete adapter, and the first
  proof the `AgentAdapter` contract is not Claude-shaped: drives Codex
  headlessly (`codex exec` raw `--json` JSONL,
  `--dangerously-bypass-approvals-and-sandbox` for unattended runs,
  `exec resume --last` session resume against the per-job worktree). Codex's
  invocation is structurally unlike Claude's — `exec` is a subcommand and
  resuming swaps in `exec resume` rather than adding a flag — yet it was built
  against the unchanged behaviour and passes the conformance suite unchanged,
  so no abstraction leak was surfaced.
- `Harness.AgentAdapter.Cursor` — the Cursor adapter: drives `cursor-agent -p`
  headlessly (raw `stream-json` output, `--force --trust` for unattended runs on
  a fresh worktree, `--continue` session resume). Passes the conformance suite
  unchanged — the contract held against a third agent with no behaviour leak.
- `Harness.AgentAdapter.Grok` — the Grok Build adapter: drives Grok headlessly
  (`grok -p`, raw `streaming-json` output, `--permission-mode bypassPermissions`
  for unattended runs, `--continue` session resume against the per-job
  worktree). Grok's headless-only extras (`--best-of-n`, `--check`, worktree
  flags) are deferred to the capability registry, not the core behaviour.
  Passes the conformance suite unchanged.
- `Harness.AgentAdapter.Antigravity` — the Antigravity CLI adapter: drives `agy`
  headlessly (`agy -p`, raw output captured verbatim,
  `--dangerously-skip-permissions` for unattended runs, `--continue` session
  resume). Passes the conformance suite unchanged.
- `Harness.AgentAdapter.Driver` — the generic run driver: spawns any adapter,
  captures raw output, and enforces two timeout guards — a total-run budget and
  an idle window reset on every output chunk — so a runaway or wedged run is
  killed. Termination is derived from the process closing or a deadline, never
  the exit code. Returns a `Harness.AgentAdapter.Outcome`; timeouts configurable
  via `:harness, :run`. An `:on_spawn` hook hands the run handle to the caller
  the moment the agent spawns, so a wrapping process can cancel it mid-run.
- `Harness.AgentAdapter.OSProcess` — shared port / OS-process lifecycle helper
  (os-pid lookup, idempotent close, mailbox drain, kill) every adapter reuses.
- `Harness.AgentAdapter.ConformanceCase` — the reusable conformance suite every
  adapter must pass, parameterized by adapter module: it pins the contract for
  invocation, verbatim raw-output capture, termination detection, timeout, and
  adapter-level cancellation. The contract checks are agent-free (synthesized
  port messages, a `/bin/sleep` stand-in); one `:integration`-tagged test drives
  the real agent end to end. The gate Codex and every later adapter (Cursor,
  Grok, Antigravity) are held to — a leak it catches is fixed in the behaviour,
  never patched around in the adapter. Run against every adapter — Claude,
  Codex, Cursor, Grok, Antigravity — and `Harness.FakeAdapter`.
- `Harness.Verification` — the run grader: runs a target project's check stack
  against a worktree and aggregates the results into a `Verdict`. This is how
  harness decides "did the job succeed?" objectively, never from the agent's
  self-reported exit code. Ships an Elixir preset (`mix test.json`,
  `mix dialyzer.json`, credo, doctor, sobelow); the stack is configurable via
  `:harness, :verification`. Each check is spawned over an OTP port with a
  per-check timeout, so a hung check is killed rather than wedging the run. The
  verification half of the loop.
- `Harness.Run` — the supervised run lifecycle: a `:gen_statem` that owns one
  job end to end, moving through `dispatched → running → committing → verifying
  → {done | failed}`. It carves the isolated worktree, dispatches the agent,
  waits for termination, commits the agent's work to the run branch, runs the
  verification stack, and settles on a verdict — the single-agent core loop
  working end to end. A run that produced no diff settles `:no_changes`. Each
  step runs in a monitored task so a crashing step never crashes the run; a
  per-run lifetime budget and `cancel/1` both abort cleanly, SIGKILLing the
  agent; `status/1` exposes live state. A run is graded by the verification
  stack alone, never by the agent's exit code — a run whose agent timed out is
  still verified.
- `Harness.Run.Supervisor` — the `:one_for_one` `DynamicSupervisor` each
  `Harness.Run` starts under as a `:temporary` child, so one run crashing is
  isolated from its siblings and a failed run is never restarted. `start_run/4`
  is the entry point; runs are looked up by id through a `Registry`.
- Autonomous repair loop — a red verification verdict is no longer terminal.
  While repair attempts remain, `Harness.Run` resumes the **same** agent with a
  prompt (`Harness.Run.RepairPrompt`) carrying the failing checks' output,
  re-commits, and re-grades. The objective check stack stays the grader, so the
  agent is repairing rather than self-grading. The loop stops on green, at the
  attempt cap, or on a non-red terminal failure of an attempt — a quota-starved
  agent that produces no diff settles `:no_changes` instead of burning the
  remaining attempts. `repair_attempts` on `Harness.Run.Result` and
  `Harness.Run.Status` reports how many attempts a run made.
- `Harness.Batch` — the batch layer: fans a set of tasks out across supervised
  `Harness.Run` children under a configurable concurrency cap, tolerates partial
  failure (one red or crashed run never aborts the batch), and collects one
  `Harness.Run.Result` per task — in input order — into a `Harness.Batch.Result`.
  A batch is typically an `rmap` bundle or `rmap next-bundle` result.
- `Harness.Run.RetryPolicy` + `Harness.Run.FailureClass` — failure-classified
  retry: a failed run is classified `:transient` (a process crash or flaky
  check — retried with capped exponential backoff), `:quota_exhausted` (a
  subscription agent at its cap — stops retrying that agent at once and marks it
  for fail-over, since the reset window is hours, not a backoff timescale), or
  `:terminal` (a genuine red verdict — never retried). The policy is available
  as a standalone helper (`RetryPolicy.run/2`) and configurable via
  `:harness, :retry_policy`. Wired into `Harness.Batch` (Task 28, below).
- Run lifecycle timeouts and the repair-attempt cap are configurable via
  `:harness, :run` (`lifetime_timeout`, `terminal_linger`,
  `max_repair_attempts`) alongside the existing agent `total_timeout` /
  `idle_timeout`.
- Caller-controlled agent environment — `Harness.AgentAdapter.Invocation` carries
  an `env` map threaded through every adapter's `build_command/1` into the port
  spawn: `%{"KEY" => "value"}` sets a variable, `%{"KEY" => false}` scrubs an
  inherited one (e.g. removing `ANTHROPIC_API_KEY` so `claude` falls back to its
  subscription OAuth). Passed per run via the `:env` opt to `start_run/4`; the
  orchestrator BEAM's own environment is never mutated. The conformance suite
  gates both injection and scrubbing on every adapter.
- `Harness.AgentRules` + `priv/agent_rules/canonical.md` — the canonical,
  harness-owned rule set every dispatched agent receives. A curated filterable
  subset: verification gates (coverage thresholds, dialyzer-zero,
  credo-strict) are deliberately excluded because the verification runner
  enforces them, not prose the agent is trusted to honour.
- `Harness.AgentAdapter.RulesInjection` — per-adapter rule-set injection
  threaded through every adapter's `build_command/1`. Claude uses
  `--append-system-prompt-file`; Codex and Cursor render an ephemeral rule
  file into the run worktree; Grok and Antigravity prompt-prepend (neither
  exposes a system-prompt flag or a native rule file). Two different agents
  dispatched by harness now receive the same canonical rules without any
  hand-maintained per-repo file.
- `Harness.AgentRegistry` — declarative per-adapter capability listing plus
  availability state. `Harness.Batch` and `Harness.Run.Supervisor` gain a
  capability check before dispatch: a run requesting an unsupported
  capability is rejected up front, never mid-run. A quota-exhausted agent is
  marked unavailable and the batch routes its task to another capable
  adapter with headroom; fail-over routing is observable via
  `Harness.Batch.Result` events.
- `Harness.StatusView` + `mix harness.status` — a human-readable fleet view
  (`Harness.StatusView`) that aggregates live `Harness.Run.Status` snapshots
  from `Harness.Run.Supervisor` and unavailable agents from
  `Harness.AgentRegistry`, classifying runs into `IN FLIGHT` / `REPAIRING` /
  `GREEN` / `RED` with the failure reason for red runs and the attempt count
  for runs in repair. `Harness.AgentRegistry.list_unavailable/0` exposes the
  unavailable adapter list, and `Harness.Run.Status` gains a `:reason` field
  so the view can surface why a run settled. The Mix task is a thin
  IO.puts wrapper around `StatusView.snapshot/0` and `StatusView.render/1`.
- `Harness.ResultStore` + `Harness.ResultStore.File` — pluggable result-store
  boundary. `Harness.ResultStore` declares the `record_run/2`, `save_batch/2`,
  `load_batch/2`, `list_run_records/2` callbacks; `Harness.ResultStore.File`
  is the file-backed default, persisting Erlang external terms under a
  configurable root (`~/.harness/results` by default). Persistence is
  best-effort: store errors are logged via `Logger.warning/1` and never crash
  a run or a batch. Configured via `config :harness, :result_store` as
  `module()`, `{module(), keyword()}`, `nil`, or `false` (the last two
  disable persistence).
- `Harness.Run.LogRecord` — structured, queryable per-run-attempt record
  (`agent`, `adapter`, `verdict`, `reason`, `duration_ms`, `repair_attempts`,
  `first_attempt_failed_check_count`, `agent_diff_size`, `failure_cause`,
  `agent_outcome_kind`, `agent_exit_status`, `agent_output`). Emitted by
  `Harness.Run` when a run settles and by `Harness.Batch` when a run crashes
  before delivering a result. Failure causes — including the failing-check
  summary — are reconstructable from the record alone, no live run process
  needed.
- `Harness.Batch.Result` gains a `:batch_id` field. `Harness.Batch.run/4`
  generates one when the caller does not supply it, threads it through
  `Harness.Run`'s state, and persists the aggregate `BatchResult` via
  `ResultStore.save_batch/2` so batches survive process exit. Reloadable
  via `Harness.ResultStore.load_batch/2`.
- `Harness.Run.Result` gains `:first_attempt_failed_check_count` and
  `:agent_diff_size`. The diff size is measured by `Harness.Worktree.diff_size/1`
  (a `git add -A` + `git diff --cached --numstat HEAD` pair) before commit,
  so the count matches what `commit/2` captures.
- `Harness.AuditReview` — HIGH-tier second-grader dispatch wrapper for the
  codified `staged-review:audit-review` skill. `grade_fix/1` dispatches the
  opposite-agent grader (`:claude ↔ :codex` auto-pair; explicit `:grader`
  overrides) via `Harness.AgentAdapter.Driver.run/3` directly — bypassing
  `Harness.Run` and the verification stack on purpose (the grader's *text* IS
  the verdict, not a green/red check). Parses a `<<<VERDICT:APPROVE|REJECT>>>`
  sentinel from the raw transcript with last-match-wins, returning
  `{:ok, %{verdict, outcome, grader}}` for any dispatch that spawned. Synchronous;
  one-shot and read-only. (Task 58)

### Fixed

- `Harness.Batch` no longer crashes with a `MatchError` when every capable
  adapter has been marked unavailable (typically by quota fail-over) mid-batch.
  Queued items that have not yet been dispatched now settle as `:failed`
  `Harness.Run.Result`s with reason `{:no_available_agent, reason}` and emit
  a per-item `{:no_available_agent, task_id, reason}` event on the batch's
  event log instead of orphaning active runs. The reason type on
  `Harness.Run.Result` widens to include `{:no_available_agent, term()}` for
  this terminal state.
- `Harness.Worktree.commit/2` (and `diff_size/1`) no longer commits the harness-injected agent rules into the run branch. `Harness.AgentRules.cleanup_injected_rules/1` removes the Claude / Cursor rule files outright and strips only the harness-injected block from Codex's `AGENTS.md`, preserving legitimate agent edits below the block. (Task 36)
- `Harness.Worktree.commit/2` now asserts the worktree's HEAD still points at its own `harness/<id>` branch (via `rev-parse` + `symbolic-ref` check) before staging. An agent that ran `git switch` or detached HEAD inside the worktree would previously land the commit off-branch and have its deliverable lost at teardown; the run now settles `{:commit_failed, {:head_moved, where}}` cleanly instead. (Task 30)
- `Harness.Batch`'s internal `fill_slots` loop no longer crashes the whole batch when `Harness.Run.Supervisor.start_run/4` returns an error tuple (e.g. duplicate `run_id`, `DynamicSupervisor.start_child/2` failure after adapter selection). The failed item settles `:failed` with the start_run error reason; sibling items in the batch continue to run. (Task 35)
- `Harness.Run.FailureClass.classify/2` correctly classifies quota exhaustion *before* a repair-loop resume can fire. The repair loop previously treated a quota-classified failure as repairable, burning a repair attempt on an agent that physically cannot make progress; the classifier now short-circuits with `:quota_exhausted` so the run settles immediately and routes to fail-over via `Harness.AgentRegistry`. (Task 37)
- `Harness.Run` releases its batch concurrency slot the moment the result is delivered to the subscriber, not after `terminal_linger` expires. Status remains observable through the linger window for late `status/1` callers, but the slot is free for the next item — fixes a multi-second stall on every batch under the previous behaviour. (Task 38)
- `Harness.Run` force-settles `:failed` with reason `:timed_out` when the lifetime budget elapses, even if the agent's `{:run_handle, _}` message never arrived. Previously a hanging `build_command/1` could wedge the run indefinitely; the lifetime timer now fires unconditionally and `force_settle_lifetime/1` replies to any deferred cancel caller before transitioning. (Task 29)
- `Harness.Verification` preset tightened to silence Round-4 false positives without weakening the gate: `sobelow_skip ["CI.System"]` annotations cover the `System.cmd("mix", ...)` invocation in `BaselineFilter.Credo` (literal-only argv, never shell-interpolated), and `:jason` is added to `:dialyzer.plt_add_apps` so dialyzer recognises the new `Jason.decode/1` call site under `plt_add_deps: :apps_direct`. (closeout of Tasks 36 + 43)
- Initial OTP application scaffold with a supervision tree (`Harness.Application`).
- Standard Elixir dev/test tooling stack: Styler (formatter plugin), Credo,
  Dialyxir, Doctor, Sobelow, `ex_unit_json`, `dialyzer_json`, `ex_dna`, `ex_ast`,
  and Reach + Boxart for OTP analysis.
- `descripex` as the agent-facing API dependency.
- `tidewave` + `bandit` for the dev MCP/HTTP surface (Tidewave on port 4016).
- `cli/0` preferred-env wiring for `mix test.json` / `mix dialyzer.json`.
- Dialyzer configured with `plt_add_deps: :apps_direct`; PLTs under `priv/plts/`.
- Project configs: `.doctor.exs`, `.dialyzer_ignore.exs`, `.reach.exs`, `.mcp.json`.
- `Harness.AgentAdapter` — hoisted the byte-identical `classify_message/2`, `terminate/1`, and `--model` argv helper into the behaviour via `use Harness.AgentAdapter` + `defoverridable` (with top-level default providers). A new adapter now implements only `capabilities/0` + `build_command/1` and passes the conformance suite; all 6 existing adapters were updated (duplication removed) and continue to pass unchanged. Added `model_args/1` public helper. (Task 27)
- `Harness.Batch` now dispatches every Run start through `Harness.Run.RetryPolicy.run/2`, so the orchestrator consumes failure classifications natively: transient errors (worktree-create, lock contention) are retried up to the policy's cap, quota classifications halt fan-out for the affected adapter, and exhausted-retry surrender settles the slot as `:failed` with the last classification. The wired-in policy is exposed via `Batch.start_link/1` opts. (Task 28)
- `Harness.Verification.Check` gains an optional `post_process` hook (`{module, function}`) re-graded against the per-run baseline. `Harness.Verification.BaselineFilter.Credo` is the first hook: it runs `git diff --name-only base..HEAD` to scope inherited debt out of credo's `TagTODO` findings, so pre-existing `TODO:` comments no longer red the verification stack on otherwise-clean dispatched work. `Harness.Worktree` now captures `:base_sha` at carve-out (stable for the worktree's lifetime) and `Harness.Verification.run/2` threads `:base_ref` through `post_process_opts`. (Task 43)
- Baseline `.gitignore`, `README.md`, and this changelog.
