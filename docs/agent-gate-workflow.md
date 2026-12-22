# The Agent-Gate Workflow — Settled Architecture

**Date settled:** 2026-06-03
**Status:** THE architecture. Landed as the agent-gate rebuild (hand-built, 2026-06-03).
**Supersedes:** `docs/reviewer-pair-architecture.md` (2026-06-02) and, transitively, everything
*it* superseded — the mechanical verification stack (`Harness.Verification`, `Harness.CheckStack`,
presets), verdicts, the `:verifying` state, `review_green`, `max_review_iterations`, lander
re-verification, and the mechanical benchmark corpus.

## The workflow

```
worktree → implementer AI → reviewer AI (THE GATE) → MERGE → audit AI

dispatched → running (implementer) → committing → recovering (bounded AI) → reviewing (reviewer) → done | failed
                                                                            ↓ (done + :auto or :pr)
                                                              MERGE (lander: rebase, then ff-push or open PR)
                                                                            ↓
                                                              AUDIT (post-merge audit agent)
```

There is **no mechanical test runner / verification gate** in harness. The reviewer AI runs the
project's checks itself. Having harness also run them mechanically added wall-clock, crash
surface, false verdicts, and config burden for zero added judgment.

This is the autonomous version of the human worktree workflow
(`~/.claude/includes/worktree-workflow.md`) with every human/GitHub stage replaced by an AI:
implement (Claude session → implementer AI), gate (GitHub CI/reviewer → reviewer AI), merge
(`gh pr merge` → lander ff-push, or `gh pr create` under `landing_policy: :pr`), audit
(`staged-review:audit-review` skill → audit AI worker).
The reviewer AI remains the gate — a GitHub PR is not a second review loop. Under `:auto`,
MERGE is a rebase + ff-push to `origin/<target>`. Under `:pr`, MERGE rebases the same way,
pushes `origin/harness/<run-id>`, and opens a PR; rmap writeback and the post-merge audit
wait until that PR is merged.

## The principle

**Everything that interprets meaning is an agent's job, never harness code.** Is the work good?
Why did a run fail? What does an empty diff mean? Does the code satisfy the acceptance criteria?
Do the tests pass *in a way that matters*? — all judgment, all agent work.

Harness code is mechanical substrate only: worktrees, git, Ports, Oban persistence, counters,
timers/watchdogs, reading the reviewer's verdict file.

One mechanical substrate duty is per-run test database isolation. Harness injects a
run-unique, DB-name-safe suffix into the implementer and reviewer Port environment,
defaulting to `MIX_TEST_PARTITION`. Phoenix/Ecto projects generated with the default
`config/test.exs` database pattern already honor this by resolving names like
`my_app_test_h_<run-suffix>`; projects with a different convention set
`%Harness.Project{test_db_isolation_env: "NAME"}`, and non-DB/self-isolating projects
set it to `false` or `"none"`.

The same environment hides harness's own `HARNESS_DATABASE_URL` and `HARNESS_DB_NAME`,
which name the runtime ledger on a service node (Task 464). As a backstop, harness's
`config/runtime.exs` aborts under `MIX_ENV=test` unless the database name ends in `_test`
(plus the partition suffix).

This restores the per-worktree test DB provisioning that Task 145 added and the
2026-06-03 agent-gate rebuild deleted with `Harness.Verification` / `CheckStack`.
Without it, concurrent worktree runs of the same project shared one test DB while
their branches carried divergent migrations, which produced the tapakly
shared-`tapakly_test` contamination first observed on task 85 at 2026-06-10
13:25:42. Teardown is best-effort: if the worktree's `config/test.exs` references
the isolation env, harness runs `MIX_ENV=test mix ecto.drop --quiet`; failure is
logged and never gates settle or landing.

Projects requiring operator-installed extensions can opt into
[`test_db_template`](test-db-templates.md). Harness consumes only the explicitly
prepared, frozen template, validates Ecto's effective partition, and cleans up
using a run ownership marker. The independent reviewer still runs migrations and
project checks.

**The evidence that settled it:** every run-lifecycle bug from 2026-05-26 → 06-03 (tasks 153–163,
168, 169, 171, 172, the task-41 verifier crash, the task-172 failure) traced to the *harness
verification/lifecycle machinery* — false reds, false greens, verifier crashes, timeout
misconfig, preset gaps. Zero traced to an agent's judgment. 32 salvage/repair/fix commits in 257.

## The stages

### Implementer AI

Works in the isolated worktree (`harness/<run-id>` branch), commits — or leaves edits for
harness's mechanical `committing` step to commit. Its self-report is never trusted.

### Reviewer AI — cross-family, mandatory, THE gate

Gets: worktree + task + acceptance criteria + implementer transcript tail + diff stat + the
project's `check_command` hint (free text, e.g. `"mix check.dispatch"` for Elixir).

It reviews, **runs the checks itself**, fixes inline (its own edits, its own commits), then
writes `.harness/review.json`:

```json
{
  "verdict": "approve" | "reject",
  "run_id": "<HARNESS_RUN_ID>",
  "review_attempt": "<HARNESS_REVIEW_ATTEMPT>",
  "report": "prose — what it found, what it fixed, why the verdict",
  "checks": {
    "mix check.dispatch": { "passed": true, "output": "short relevant output", "mechanism": "" }
  },
  "concerns": [],
  "facets": { "language": "elixir", "surface": "otp", "archetype": "feature" },
  "skills": { "otp": { "score": 1-10, "note": "one-line evidence" } },
  "ratings": { "performance": 1-10, "truthfulness": 1-10, "code_quality": 1-10, "idiom_usage": 1-10 }
}
```

Harness reads the file mechanically (`Harness.Run.Review`):

- `approve` → run settles `:done`, reason `:approved` → landing enqueued (if `landing_policy` in `[:auto, :pr]` with a target branch)
- `reject` → run settles `:failed`, reason `{:review_rejected, report}` → task back to the queue
- approved `checks` containing a reviewer-authored `passed: false`, or non-empty `concerns`, surface as
  `review_warning` facts on the run record / notification / dashboard. Harness flags them loudly but
  never auto-blocks or classifies the prose.
- unreadable (missing or malformed `.harness/review.json`) → re-prompted **once** in the same
  worktree (Task 203 generalized by 228); a second unreadable settles `:failed`, reason
  `{:review_stuck, report}`. Mechanical re-issue of the mandatory write — no judgment.
- identity mismatch (`run_id` / `review_attempt` not this invocation) is treated as missing
  (Task 393). The artifact is removed before every reviewer spawn — primary, re-prompt,
  rotation, and dispatch-rereview — so a killed reviewer's stale approve cannot settle the
  run, and an implementer-written approve cannot pass the gate.
- reviewer spawn/idle timeout → rotate to next eligible cross-family reviewer from the finite
  slate (rejection-rate prioritized; explicit list pins order); exhausts → `:review_stuck`.
  Also mechanical (no content inspection).

The `.harness/` directory is excluded from commits and diff measurement — the artifact is a
side channel, never part of the deliverable.

**Fix-and-approve is the near-absolute default.** A rejection costs two more full agent runs
(re-dispatch → re-implement → re-review) — roughly 2× the tokens of the reviewer just fixing the
problem. The reviewer prompt biases hard toward fixing: wrong approach, bugs, missing tests,
style — fix it all and approve. Rejection is reserved for degenerate cases only: an
empty/unusable worktree, destructive or fully off-task work, worktree corruption.

**The ratings block** scores the implementer (performance, truthfulness — self-report vs what
the reviewer actually found, code quality, idiom usage) and feeds `Harness.AgentKPI` /
`Harness.CapabilityScore`. Since rejection is near-never, approve/reject rate is *not* the
implementer quality signal — the ratings and the reviewer's fix-diff size
(`reviewer_diff_size`) are.

**Reviewer selection:** the ordered cross-family slate (dispatchable agents ≠ implementer family,
prioritized by historical rejection rate from the result store for rotation order; unmeasured keep
registry order). Head is primary; tail are rotation fallbacks on timeout. Explicit `reviewer: Atom`
pins one; `reviewer: [A, B, C]` supplies a custom rotation order (validated cross-family + dispatchable).
No reviewer available → `:review_stuck`.

**False-green feedback:** when the post-merge audit AI reports a red `cold_check` for a run the
reviewer approved, harness persists `approved_then_found_red` on that run record: reviewer
adapter/model, facets/domains, and the raw `cold_check`. KPI/routing surfaces count the fact as a
false-approval rate per reviewer/model. Harness does not parse audit prose and does not apply a
score penalty, weight, percentile gate, or auto-exclusion; the scout/orchestrator AI judges reviewer
routing from the counted facts.

### MERGE — the lander

`Harness.Lander`, on the project's serialized `landing_<name>` Oban queue (limit 1):
fetch → detached worktree → rebase `harness/<run-id>` onto `origin/<target>`. No
re-verification — the reviewer already gated the work.

- **`:auto`** — **ff-push** the tip to `origin/<target>` (never `--force`). The operator's
  checkout is untouched (`Git.TargetSync` may fast-forward the local target when that is
  safe). A successful push writes rmap `done --verified --shipped-in <sha>` immediately
  and enqueues the audit job (base_sha = the pre-land `origin/<target>` tip).
- **`:pr`** — force-with-lease-push the rebased tip to `origin/harness/<run-id>` (never the
  target) and open a GitHub pull request with `gh pr create --base <target> --head harness/<run-id>`.
  `Git.TargetSync` is not run. The run record stores `pr_url`; the rmap task stays
  `in_progress` (`--landing-ref <url>` when rmap supports it). A cron poller
  (`Harness.Lander.PRPoller`) reads `gh pr view --json state,mergeCommit,mergedAt`.
  MERGED performs the same three writebacks `:auto` does at push time (rmap `done` +
  post-merge audit + `:landed`). CLOSED-unmerged marks the task `blocked` with the PR URL
  in the reason and retains the branch. An unauthenticated or missing `gh` fails the landing
  job with a witnessed reason and never falls back to a direct push.

Outcomes: `{:landed, sha}` · `{:pr_opened, url}` · `{:gh_failed, reason}` · `{:conflict, out}` · `{:push_rejected, out}` · `{:reflex_halt, r}`
· `{:skipped, r}` · `{:error, r}`. `Harness.Lander.Resilience` routes each: a `{:conflict, _}`
(returned only *after* the in-worktree merge-resolver agent already failed) retains the
reviewer-approved `harness/<run-id>` branch, marks the task `blocked`, and witnesses the
conflict — **never a fresh implementer run**; recovery is operator-driven `dispatch-reland`
(zero-token re-land of the retained branch). `{:push_rejected, _}` re-lands the same branch
under the attempt cap (the rebase succeeded, the push lost a race); a non-command
`{:reflex_halt, _}` re-dispatches under the cap; all routes mark `blocked` at the cap.
`{:gh_failed, _}` cancels with a witnessed reason and retains the branch.

### Audit AI — post-merge, batched, best-effort

`Harness.Audit` (mechanics) + `Harness.Audit.Worker` (Oban shell, global `:audit` queue,
unique per project while available/scheduled). A third-family agent (∉ {implementer, reviewer})
gets a fresh detached worktree of `origin/<target>` and audits the **unaudited commit range**
(last `audit(...)` commit on the branch, falling back to the land's base_sha → HEAD).

The audit worktree is intentionally **un-warmed**. The audit AI runs the project's clean-build/check
itself in that cold tree and reports `cold_check` in `.harness/audit.json` (`passed`, `command`,
`tail`). Harness persists that agent-written fact and never shells out the build or reads an exit
code. A reported red cold check files a blocked follow-up task and fires a notification; it never
blocks the already-complete merge, reverts, unmerges, or changes an approve/reject decision.

It reuses `staged-review:audit-review`'s proven conventions: `.audit/<short-sha>.md` report
files committed in the repo, a single `audit(<short-sha>): ...` commit per pass, fix-forward
hygiene fixes committed inline. Harness ff-pushes only if HEAD advanced.

Outcomes: `{:audited, sha}` · `:noop` (range empty / already audited) · `:no_changes` (auditor
committed nothing) · `{:push_rejected, out}` · `{:skipped, r}` · `{:error, r}`.

### Roadmap state transitions — durable git, not local-file writes

Every rmap status transition the lifecycle makes on a project's *canonical*
`roadmap/tasks.toml` — `in_progress` at dispatch start (`Harness.Run.Worker`),
`pending` on terminal run failure, `done --verified --shipped-in` at land
(`Harness.Lander`), `blocked` on a retained land conflict or land-cap exhaustion (`Harness.Lander.Resilience`)
— is a **durable git operation**, not an uncommitted local-file write. All four
funnel through `Harness.Roadmap.mark_*`, which (when the project carries a
`target_branch` + local source) delegates to `Harness.Roadmap.Durable`: fetch the
target → mutate a fresh detached worktree at its tip → commit
(`roadmap: task <id> -> <status>`) → ff-push (non-ff push re-fetches, replays,
retries — never `--force`) → **fast-forward the operator's local `<target>`** to
the pushed commit (`Harness.Git.TargetSync`, ff-only, never touching a
dirty/diverged checkout).

That last step matters: pushing to origin but leaving the operator's working copy
stale is exactly how `roadmap/tasks.toml` drifts behind origin and a later merge
conflicts or silently loses the harness transition — so the local sync is part of
the durable write, not an afterthought. The same `TargetSync` core does the
lander's post-code-push local sync. Together they let concurrent sessions, cloud
agents, and other harness runs neither clobber *nor* fall behind each other's
roadmap edits (rmap's validate-then-write guards *invalid* writes, not *lost*
ones). A project without a `target_branch` (or a `{:github, _}` source) falls
back to the historical local rmap write. Mechanical substrate only — no judgment
branch added to harness code.

Reviewer and audit agents never file roadmap tasks. The reviewer writes
`proposed_tasks` into `.harness/review.json`; the audit agent lists shipping
blockers under `## Proposed tasks` in its committed `.audit/<sha>.md` report and
fixes hygiene (lint, docs, coverage) inline or drops it. The orchestrator decides
what gets filed. The one harness-filed task is the `blocked` cold-check follow-up,
which needs an explicit release before it can dispatch.

**Never blocks, never reverts.** A failed audit is logged and dropped; the merge stands.

## What is code vs what is judgment

The test for every line of harness code: **is it mechanical?**

| Stays code (mechanical) | Is agent judgment (never code) |
|---|---|
| Worktree create/commit/diff/teardown | Is the work good? Does it meet the AC? |
| Git operations, ff-push, rebase | Why did the run fail? |
| Port spawn, raw output capture | What does an empty diff mean? |
| Oban queues, persistence, retry backoff | Do the checks pass in a way that matters? |
| Counters, timers, watchdogs (`Harness.Run.Reflex`) | Is a check failure the agent's fault or pre-existing debt? |
| Reading `.harness/review.json` / `.harness/audit.json` facts (`cold_check`, reports) | Whether to fix or reject |
| Setting per-run test DB env + best-effort drop | Whether a red suite is acceptable |

**Rules for every session:**

- A run-lifecycle bug is fixed by **moving judgment into an agent prompt or verdict artifact** —
  never by adding a branch/regex/filter/classifier to harness code.
- Do not reintroduce: `Harness.Verification`, `Harness.CheckStack`, presets, verdicts,
  `:verifying`, baseline anything, repair loops, semantic gates, quota regexes, `review_green`,
  `max_review_iterations`, lander re-verification, the mechanical benchmark corpus.

## Run outcome vocabulary

| `state` / `reason` | Meaning |
|---|---|
| `:done` / `:approved` | Reviewer approved (possibly after fixing inline). Deliverable on `harness/<run-id>`. |
| `:failed` / `{:review_rejected, report}` | Reviewer found nothing salvageable. Task back to queue; `report` says why. |
| `:failed` / `{:review_stuck, report}` | Reviewer never wrote a readable `.harness/review.json`. |
| `:failed` / `{:worktree_failed, _}` `{:agent_spawn_failed, _}` `{:driver_crashed, _}` `{:commit_failed, _}` | Mechanical harness-side failure. |
| `:failed` / `{:checkout_polluted, status}` | Agent wrote outside its worktree (isolation trap fired by design). |
| `:failed` / `:timed_out` | Lifetime budget elapsed. |

## KPI semantics

- run_records `verdict` column stores `"approve"` / `"reject"` (the reviewer's decision).
- **success** = run `:done` (reviewer approved).
- **first_attempt_pass** = approved AND `reviewer_diff_size == 0` (implementer's work needed
  zero reviewer fixes).
- The reviewer's **ratings** block + **reviewer_diff_size** are the implementer quality signal.
- Reviewers get counted too: rejection rate, no-verdict rate, and post-audit false-approval
  rate are surfaced as facts. AI-written routing advice decides what those facts mean.

## Rejection writeback (pending rmap support)

The reviewer's rejection report should be written back to the rmap task so the next dispatch —
possibly a different implementer — sees why the last attempt was rejected. rmap has no surface
for this today (filed in `../rmap/`'s roadmap). Interim: the report is persisted in run_records
and can be injected into the next dispatch prompt for the same task id.
