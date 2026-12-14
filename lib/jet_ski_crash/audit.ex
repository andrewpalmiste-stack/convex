defmodule JetSkiCrash.Audit do
  alias JetSkiCrash.Audit.Event
  alias JetSkiCrash.Repo

  def record_jackpot_event(attrs) when is_map(attrs) do
    case %Event{} |> Event.changeset(attrs) |> Repo.insert() do
      {:ok, event} ->
        :telemetry.execute(
          [:jet_ski_crash, :jackpot, :audited],
          %{count: 1},
          %{tenant_id: event.tenant_id, event_type: event.event_type}
        )

        {:ok, event}

      {:error, changeset} ->
        {:error, changeset}
    end
  end
end
