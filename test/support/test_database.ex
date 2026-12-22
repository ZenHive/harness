defmodule Harness.TestDatabase do
  @moduledoc """
  Provisioning and cleanup for tests that commit rows outside the SQL Sandbox
  (multi-connection locks, Repo restarts). Everything else uses `Harness.DataCase`.
  """

  import Ecto.Query

  alias Ecto.Adapters.SQL.Sandbox
  alias Harness.Repo

  @doc "Creates and migrates the configured test database. Idempotent."
  @spec provision!() :: :ok
  def provision! do
    config = Repo.config()

    case Repo.__adapter__().storage_up(config) do
      :ok -> :ok
      {:error, :already_up} -> :ok
      {:error, reason} -> raise "cannot create #{inspect(config[:database])}: #{inspect(reason)}"
    end

    {:ok, _, _} =
      Ecto.Migrator.with_repo(Repo, &Ecto.Migrator.run(&1, :up, all: true, log: false),
        pool: DBConnection.ConnectionPool,
        pool_size: 2
      )

    :ok
  end

  @doc """
  Runs `fun` with committed writes, starting the Repo if needed.

  `on_exit` runs after ExUnit stops supervised children, so a cleanup that
  assumes a live Repo is silently skipped there.
  """
  @spec with_repo((-> result)) :: result when result: term()
  def with_repo(fun) when is_function(fun, 0) do
    case Repo.start_link() do
      {:ok, pid} ->
        try do
          Sandbox.mode(Repo, :auto)
          fun.()
        after
          Supervisor.stop(pid)
        end

      {:error, {:already_started, _pid}} ->
        fun.()
    end
  end

  @doc "Deletes every row a maintenance fixture project committed."
  @spec purge_maintenance_project(String.t()) :: :ok
  def purge_maintenance_project(name) when is_binary(name) do
    with_repo(fn ->
      Repo.delete_all(from(p in "projects", where: p.name == ^name))

      Repo.delete_all(
        from(d in "maintenance_documents",
          where: d.id in ^["settings/" <> name, "progress/" <> name] or fragment("?->>'project'", d.data) == ^name
        )
      )

      Repo.delete_all(
        from(j in Oban.Job,
          where: fragment("?->>'project'", j.args) == ^name or fragment("?->>'project_name'", j.args) == ^name
        )
      )
    end)

    :ok
  end

  @doc "Counts committed projects, documents and jobs whose fixture name starts with `prefix`."
  @spec maintenance_row_count(String.t()) :: non_neg_integer()
  def maintenance_row_count(prefix) when is_binary(prefix) do
    %{rows: [[count]]} =
      with_repo(fn ->
        Repo.query!(
          """
          SELECT (SELECT count(*) FROM projects WHERE starts_with(name, $1))
               + (SELECT count(*) FROM maintenance_documents
                  WHERE starts_with(id, 'settings/' || $1) OR starts_with(data->>'project', $1))
               + (SELECT count(*) FROM oban_jobs
                  WHERE starts_with(args->>'project', $1) OR starts_with(args->>'project_name', $1))
          """,
          [prefix]
        )
      end)

    count
  end
end
