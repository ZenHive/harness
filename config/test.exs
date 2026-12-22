import Config

alias Harness.Dashboard.Endpoint
alias Harness.Dashboard.ErrorHTML

# Tests create their own isolated per-test worktree roots and pass them
# explicitly, so the configured base_dir is only a fallback. A boot-time sweep
# would race the async suite, and the default base_dir points at real
# worktrees — disable it and redirect the fallback to a tmp path.
config :harness, Endpoint,
  adapter: Bandit.PhoenixAdapter,
  http: [ip: {127, 0, 0, 1}, port: 4099],
  server: false,
  pubsub_server: Harness.PubSub,
  live_view: [signing_salt: "harness-dashboard-test-salt"],
  secret_key_base: "harness-dashboard-test-secret-key-base-64-chars-min-or-phoenix-rejects-it",
  render_errors: [formats: [html: ErrorHTML], layout: false]

# The standalone Endpoint isn't supervised in test (dashboard enabled: false);
# test/test_helper.exs starts it directly for Phoenix.LiveViewTest. server:
# false means it never binds :4018 (the dev BEAM holds it) — LiveViewTest
# drives the in-process LiveView client, no real socket server needed.
config :harness, Endpoint, server: false

# The database NAME is resolved in runtime.exs: `harness_test` plus
# MIX_TEST_PARTITION, and never a non-test database (Task 464). Suite health and
# per-run teardown read this file to decide whether to create, migrate and drop
# the partition, so it must keep mentioning both Ecto and MIX_TEST_PARTITION.
config :harness, Harness.Repo,
  pool: Ecto.Adapters.SQL.Sandbox,
  pool_size: 10

config :harness, Oban, testing: :inline
config :harness, :dashboard, enabled: false, port: 4018
config :harness, :oban_enabled, false
config :harness, :repo_enabled, false
config :harness, :result_store, {Harness.ResultStore.Memory, scope: :test_default}

# Disable the node-pressure admission gate (Task 202) by default so worker
# tests aren't coupled to the live host's free RAM; the gate's own tests
# override mem_lowwater_kb to a deterministic positive value.
config :harness, :run, mem_lowwater_kb: 0

# repo_enabled is false in test, so the production settings store would be the
# ephemeral no-op backend. The suite needs a *persistent* (within-BEAM) store
# to prove a flip survives a simulated restart without a live DB, so default to
# the test-only in-memory backend; the ephemeral-path test overrides this to
# `false`, and the Postgres integration test overrides it to the PG backend.
config :harness, :settings_store, {Harness.Test.SettingsStoreMemory, scope: :test_default}

config :harness, :worktree,
  base_dir: Path.join(System.tmp_dir!(), "harness_worktrees_test"),
  sweep_on_boot: false,
  reap_on_crash: false
