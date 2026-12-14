defmodule JetSkiCrash.Ledger.Entry do
  use Ecto.Schema

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  schema "ledger_entries" do
    field(:tenant_id, :string)
    field(:transfer_id, :binary_id)
    field(:account_id, :binary_id)
    field(:amount_minor_units, :integer)
    field(:currency, :string)

    timestamps(updated_at: false, type: :utc_datetime_usec)
  end
end
