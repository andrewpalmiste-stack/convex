defmodule JetSkiCrash.LedgerTest do
  use ExUnit.Case, async: false

  import Ecto.Query

  alias Ecto.Adapters.SQL.Sandbox
  alias JetSkiCrash.Ledger
  alias JetSkiCrash.Ledger.{Account, Entry, Transfer}
  alias JetSkiCrash.Repo

  @tenant_id "aggregator-one"

  setup do
    owner = Sandbox.start_owner!(Repo, shared: true)
    on_exit(fn -> Sandbox.stop_owner(owner) end)
    :ok
  end

  test "posts balanced transfers once for an idempotency key" do
    {:ok, source} = create_account("player-source")
    {:ok, destination} = create_account("player-destination")
    {:ok, deposit} = credit(source, 1_000, "deposit-source-1")
    assert {:ok, repeated_deposit} = credit(source, 1_000, "deposit-source-1")
    assert repeated_deposit.id == deposit.id

    transfer_attrs = %{
      tenant_id: @tenant_id,
      from_account_id: source.id,
      to_account_id: destination.id,
      amount_minor_units: 350,
      currency: "USD",
      idempotency_key: "transfer-1",
      reference: "round-42"
    }

    assert {:ok, transfer} = Ledger.transfer(transfer_attrs)
    assert {:ok, repeated_transfer} = Ledger.transfer(transfer_attrs)
    assert repeated_transfer.id == transfer.id
    assert {:ok, 650, "USD"} = Ledger.balance(@tenant_id, source.id)
    assert {:ok, 350, "USD"} = Ledger.balance(@tenant_id, destination.id)
    assert Repo.get!(Account, deposit.from_account_id).balance_minor_units == -1_000

    entries = Repo.all(from(entry in Entry, where: entry.transfer_id == ^transfer.id))

    assert length(entries) == 2
    assert Enum.sum(Enum.map(entries, & &1.amount_minor_units)) == 0

    assert Repo.get(Transfer, deposit.id)

    assert Repo.aggregate(from(t in Transfer, where: t.idempotency_key == "transfer-1"), :count) ==
             1
  end

  test "rejects overdrafts without leaving a transfer or changing balances" do
    {:ok, source} = create_account("player-limited")
    {:ok, destination} = create_account("player-recipient")
    {:ok, _deposit} = credit(source, 100, "deposit-source-2")

    assert {:error, :insufficient_funds} =
             Ledger.transfer(%{
               tenant_id: @tenant_id,
               from_account_id: source.id,
               to_account_id: destination.id,
               amount_minor_units: 101,
               currency: "USD",
               idempotency_key: "overdraft-attempt"
             })

    assert {:ok, 100, "USD"} = Ledger.balance(@tenant_id, source.id)
    assert {:ok, 0, "USD"} = Ledger.balance(@tenant_id, destination.id)

    assert Repo.get_by(Transfer,
             tenant_id: @tenant_id,
             idempotency_key: "overdraft-attempt"
           ) == nil
  end

  test "rejects reusing an idempotency key with different transfer details" do
    {:ok, source} = create_account("player-idempotent-source")
    {:ok, first_destination} = create_account("player-idempotent-target-a")
    {:ok, second_destination} = create_account("player-idempotent-target-b")
    {:ok, _deposit} = credit(source, 500, "deposit-source-3")

    attrs = %{
      tenant_id: @tenant_id,
      from_account_id: source.id,
      to_account_id: first_destination.id,
      amount_minor_units: 100,
      currency: "USD",
      idempotency_key: "transfer-reused"
    }

    assert {:ok, _transfer} = Ledger.transfer(attrs)

    assert {:error, :idempotency_conflict} =
             Ledger.transfer(%{attrs | to_account_id: second_destination.id})
  end

  test "rejects same-account transfers before touching the database" do
    {:ok, account} = create_account("player-self-transfer")

    assert {:error, changeset} =
             Ledger.transfer(%{
               tenant_id: @tenant_id,
               from_account_id: account.id,
               to_account_id: account.id,
               amount_minor_units: 1,
               currency: "USD",
               idempotency_key: "self-transfer"
             })

    assert Keyword.has_key?(changeset.errors, :to_account_id)
  end

  test "tenant scoping prevents cross-tenant account access and allows scoped idempotency" do
    {:ok, tenant_one_account} = create_account("same-owner", @tenant_id)
    {:ok, tenant_two_account} = create_account("same-owner", "aggregator-two")

    assert {:ok, tenant_one_deposit} = credit(tenant_one_account, 100, "shared-provider-event")

    assert {:ok, tenant_two_deposit} = credit(tenant_two_account, 100, "shared-provider-event")

    refute tenant_one_deposit.id == tenant_two_deposit.id
    assert {:error, :account_not_found} = Ledger.balance("aggregator-two", tenant_one_account.id)

    assert {:error, :account_not_found} =
             Ledger.transfer(%{
               tenant_id: @tenant_id,
               from_account_id: tenant_one_account.id,
               to_account_id: tenant_two_account.id,
               amount_minor_units: 1,
               currency: "USD",
               idempotency_key: "cross-tenant-transfer"
             })
  end

  defp create_account(owner_id) do
    create_account(owner_id, @tenant_id)
  end

  defp create_account(owner_id, tenant_id) do
    Ledger.create_account(%{
      tenant_id: tenant_id,
      owner_id: owner_id,
      account_type: "player",
      currency: "USD"
    })
  end

  defp credit(account, amount, idempotency_key) do
    Ledger.record_external_credit(%{
      tenant_id: account.tenant_id,
      account_id: account.id,
      amount_minor_units: amount,
      currency: "USD",
      idempotency_key: idempotency_key,
      reference: "verified-test-payment"
    })
  end
end
