defmodule JetSkiCrash.Ledger.Account do
  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  schema "ledger_accounts" do
    field(:tenant_id, :string)
    field(:owner_id, :string)
    field(:account_type, :string)
    field(:currency, :string)
    field(:balance_minor_units, :integer, default: 0)

    timestamps(type: :utc_datetime_usec)
  end

  def changeset(account, attrs) do
    account
    |> cast(attrs, [:tenant_id, :owner_id, :account_type, :currency])
    |> validate_required([:tenant_id, :owner_id, :account_type, :currency])
    |> validate_length(:tenant_id, min: 1, max: 128)
    |> validate_length(:owner_id, min: 1, max: 128)
    |> validate_inclusion(:account_type, ["player", "house", "payments", "external"])
    |> validate_format(:currency, ~r/\A[A-Z]{3}\z/)
    |> unique_constraint([:tenant_id, :owner_id, :account_type, :currency])
  end
end
