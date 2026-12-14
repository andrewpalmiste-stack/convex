defmodule JetSkiCrash.Ledger.Transfer do
  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  schema "ledger_transfers" do
    field(:tenant_id, :string)
    field(:from_account_id, :binary_id)
    field(:to_account_id, :binary_id)
    field(:amount_minor_units, :integer)
    field(:currency, :string)
    field(:idempotency_key, :string)
    field(:reference, :string)

    timestamps(updated_at: false, type: :utc_datetime_usec)
  end

  def changeset(transfer, attrs) do
    changeset =
      transfer
      |> cast(attrs, [
        :tenant_id,
        :from_account_id,
        :to_account_id,
        :amount_minor_units,
        :currency,
        :idempotency_key,
        :reference
      ])
      |> validate_required([
        :tenant_id,
        :from_account_id,
        :to_account_id,
        :amount_minor_units,
        :currency,
        :idempotency_key
      ])
      |> validate_length(:tenant_id, min: 1, max: 128)
      |> validate_number(:amount_minor_units,
        greater_than: 0,
        less_than_or_equal_to: 9_223_372_036_854_775_807
      )
      |> validate_format(:currency, ~r/\A[A-Z]{3}\z/)
      |> validate_length(:idempotency_key, min: 1, max: 128)
      |> validate_length(:reference, max: 256)

    changeset = validate_distinct_accounts(changeset)

    unique_constraint(changeset, [:tenant_id, :idempotency_key])
  end

  defp validate_distinct_accounts(changeset) do
    from_account_id = get_field(changeset, :from_account_id)
    to_account_id = get_field(changeset, :to_account_id)

    if not is_nil(from_account_id) and from_account_id == to_account_id do
      add_error(changeset, :to_account_id, "must differ from the source account")
    else
      changeset
    end
  end
end
