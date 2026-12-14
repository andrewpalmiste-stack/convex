defmodule JetSkiCrash.Repo.Migrations.CreateLedger do
  use Ecto.Migration

  def change do
    create table(:ledger_accounts, primary_key: false) do
      add(:id, :binary_id, primary_key: true)
      add(:tenant_id, :string, null: false)
      add(:owner_id, :string, null: false)
      add(:account_type, :string, null: false)
      add(:currency, :string, size: 3, null: false)
      add(:balance_minor_units, :bigint, null: false, default: 0)
      add(:inserted_at, :utc_datetime_usec, null: false)
      add(:updated_at, :utc_datetime_usec, null: false)
    end

    create(unique_index(:ledger_accounts, [:tenant_id, :owner_id, :account_type, :currency]))
    create(unique_index(:ledger_accounts, [:tenant_id, :id]))

    create(
      constraint(:ledger_accounts, :ledger_accounts_balance_nonnegative,
        check: "balance_minor_units >= 0 OR account_type = 'external'"
      )
    )

    create(
      constraint(:ledger_accounts, :ledger_accounts_account_type,
        check: "account_type IN ('player', 'house', 'payments', 'external')"
      )
    )

    create(
      constraint(:ledger_accounts, :ledger_accounts_currency_format,
        check: "currency ~ '^[A-Z]{3}$'"
      )
    )

    create table(:ledger_transfers, primary_key: false) do
      add(:id, :binary_id, primary_key: true)
      add(:tenant_id, :string, null: false)
      add(:from_account_id, :binary_id, null: false)
      add(:to_account_id, :binary_id, null: false)
      add(:amount_minor_units, :bigint, null: false)
      add(:currency, :string, size: 3, null: false)
      add(:idempotency_key, :string, null: false)
      add(:reference, :string)
      add(:inserted_at, :utc_datetime_usec, null: false)
    end

    create(unique_index(:ledger_transfers, [:tenant_id, :idempotency_key]))
    create(unique_index(:ledger_transfers, [:tenant_id, :id]))
    create(index(:ledger_transfers, [:from_account_id]))
    create(index(:ledger_transfers, [:to_account_id]))

    create(
      constraint(:ledger_transfers, :ledger_transfers_positive_amount,
        check: "amount_minor_units > 0"
      )
    )

    create(
      constraint(:ledger_transfers, :ledger_transfers_distinct_accounts,
        check: "from_account_id <> to_account_id"
      )
    )

    create(
      constraint(:ledger_transfers, :ledger_transfers_currency_format,
        check: "currency ~ '^[A-Z]{3}$'"
      )
    )

    create table(:ledger_entries, primary_key: false) do
      add(:id, :binary_id, primary_key: true)
      add(:tenant_id, :string, null: false)
      add(:transfer_id, :binary_id, null: false)
      add(:account_id, :binary_id, null: false)
      add(:amount_minor_units, :bigint, null: false)
      add(:currency, :string, size: 3, null: false)
      add(:inserted_at, :utc_datetime_usec, null: false)
    end

    create(unique_index(:ledger_entries, [:tenant_id, :transfer_id, :account_id]))
    create(index(:ledger_entries, [:tenant_id, :account_id, :inserted_at]))

    create(
      constraint(:ledger_entries, :ledger_entries_nonzero_amount,
        check: "amount_minor_units <> 0"
      )
    )

    create(
      constraint(:ledger_entries, :ledger_entries_currency_format,
        check: "currency ~ '^[A-Z]{3}$'"
      )
    )

    create table(:audit_events, primary_key: false) do
      add(:id, :binary_id, primary_key: true)
      add(:tenant_id, :string, null: false)
      add(:event_type, :string, null: false)
      add(:actor_id, :string)
      add(:subject_id, :string)
      add(:correlation_id, :string, null: false)
      add(:metadata, :map, null: false, default: %{})
      add(:inserted_at, :utc_datetime_usec, null: false)
    end

    create(unique_index(:audit_events, [:tenant_id, :event_type, :correlation_id]))
    create(index(:audit_events, [:tenant_id, :inserted_at]))

    create(
      constraint(:audit_events, :audit_events_event_type_format,
        check: "event_type ~ '^jackpot\\.[a-z][a-z0-9_-]{0,63}$'"
      )
    )

    execute(
      """
      ALTER TABLE ledger_transfers
      ADD CONSTRAINT ledger_transfers_from_account_tenant_fk
      FOREIGN KEY (tenant_id, from_account_id)
      REFERENCES ledger_accounts (tenant_id, id)
      """,
      "ALTER TABLE ledger_transfers DROP CONSTRAINT ledger_transfers_from_account_tenant_fk"
    )

    execute(
      """
      ALTER TABLE ledger_transfers
      ADD CONSTRAINT ledger_transfers_to_account_tenant_fk
      FOREIGN KEY (tenant_id, to_account_id)
      REFERENCES ledger_accounts (tenant_id, id)
      """,
      "ALTER TABLE ledger_transfers DROP CONSTRAINT ledger_transfers_to_account_tenant_fk"
    )

    execute(
      """
      ALTER TABLE ledger_entries
      ADD CONSTRAINT ledger_entries_transfer_tenant_fk
      FOREIGN KEY (tenant_id, transfer_id)
      REFERENCES ledger_transfers (tenant_id, id)
      """,
      "ALTER TABLE ledger_entries DROP CONSTRAINT ledger_entries_transfer_tenant_fk"
    )

    execute(
      """
      ALTER TABLE ledger_entries
      ADD CONSTRAINT ledger_entries_account_tenant_fk
      FOREIGN KEY (tenant_id, account_id)
      REFERENCES ledger_accounts (tenant_id, id)
      """,
      "ALTER TABLE ledger_entries DROP CONSTRAINT ledger_entries_account_tenant_fk"
    )

    execute(
      """
      CREATE FUNCTION reject_ledger_mutation() RETURNS trigger AS $$
      BEGIN
        RAISE EXCEPTION 'ledger records are immutable';
      END;
      $$ LANGUAGE plpgsql
      """,
      "DROP FUNCTION reject_ledger_mutation()"
    )

    execute(
      """
      CREATE TRIGGER ledger_transfers_immutable
      BEFORE UPDATE OR DELETE ON ledger_transfers
      FOR EACH ROW EXECUTE FUNCTION reject_ledger_mutation()
      """,
      "DROP TRIGGER ledger_transfers_immutable ON ledger_transfers"
    )

    execute(
      """
      CREATE TRIGGER ledger_entries_immutable
      BEFORE UPDATE OR DELETE ON ledger_entries
      FOR EACH ROW EXECUTE FUNCTION reject_ledger_mutation()
      """,
      "DROP TRIGGER ledger_entries_immutable ON ledger_entries"
    )

    execute(
      """
      CREATE TRIGGER audit_events_immutable
      BEFORE UPDATE OR DELETE ON audit_events
      FOR EACH ROW EXECUTE FUNCTION reject_ledger_mutation()
      """,
      "DROP TRIGGER audit_events_immutable ON audit_events"
    )
  end
end
