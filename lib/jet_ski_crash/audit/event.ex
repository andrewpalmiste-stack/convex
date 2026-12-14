defmodule JetSkiCrash.Audit.Event do
  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :binary_id, autogenerate: true}

  schema "audit_events" do
    field(:tenant_id, :string)
    field(:event_type, :string)
    field(:actor_id, :string)
    field(:subject_id, :string)
    field(:correlation_id, :string)
    field(:metadata, :map, default: %{})

    timestamps(updated_at: false, type: :utc_datetime_usec)
  end

  def changeset(event, attrs) do
    event
    |> cast(attrs, [
      :tenant_id,
      :event_type,
      :actor_id,
      :subject_id,
      :correlation_id,
      :metadata
    ])
    |> validate_required([:tenant_id, :event_type, :correlation_id, :metadata])
    |> validate_length(:tenant_id, min: 1, max: 128)
    |> validate_length(:correlation_id, min: 1, max: 128)
    |> validate_length(:actor_id, max: 128)
    |> validate_length(:subject_id, max: 128)
    |> validate_inclusion(:event_type, [
      "jackpot.contribution",
      "jackpot.draw",
      "jackpot.payout",
      "jackpot.rollover"
    ])
    |> unique_constraint([:tenant_id, :event_type, :correlation_id])
  end
end
