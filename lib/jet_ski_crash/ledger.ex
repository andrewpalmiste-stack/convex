defmodule JetSkiCrash.Ledger do
  import Ecto.Query

  alias JetSkiCrash.Ledger.{Account, Entry, Transfer}
  alias JetSkiCrash.Repo

  def create_account(attrs) when is_map(attrs) do
    %Account{}
    |> Account.changeset(attrs)
    |> Repo.insert()
  end

  def record_external_credit(attrs) when is_map(attrs) do
    with {:ok, tenant_id} <- required_string(attrs, :tenant_id),
         {:ok, account_id} <- required_string(attrs, :account_id),
         {:ok, amount} <- positive_amount(attrs),
         {:ok, currency} <- valid_currency(attrs),
         {:ok, idempotency_key} <- required_string(attrs, :idempotency_key),
         {:ok, account} <- fetch_account(tenant_id, account_id),
         :ok <- account_currency(account, currency),
         {:ok, clearing_account} <- external_clearing_account(tenant_id, currency) do
      transfer(%{
        tenant_id: tenant_id,
        from_account_id: clearing_account.id,
        to_account_id: account.id,
        amount_minor_units: amount,
        currency: currency,
        idempotency_key: idempotency_key,
        reference: Map.get(attrs, :reference)
      })
    end
  end

  def transfer(attrs) when is_map(attrs) do
    changeset = Transfer.changeset(%Transfer{}, attrs)

    if changeset.valid? do
      transfer = Ecto.Changeset.apply_changes(changeset)

      case Repo.transaction(fn -> post_transfer(transfer) end) do
        {:ok, {:created, posted_transfer}} -> {:ok, posted_transfer}
        {:ok, {:existing, existing_transfer}} -> {:ok, existing_transfer}
        {:error, reason} -> {:error, reason}
      end
    else
      {:error, changeset}
    end
  end

  def balance(tenant_id, account_id) do
    with {:ok, tenant_id} <- required_string(%{tenant_id: tenant_id}, :tenant_id),
         {:ok, id} <- Ecto.UUID.cast(account_id) do
      case Repo.get_by(Account, id: id, tenant_id: tenant_id) do
        nil -> {:error, :account_not_found}
        account -> {:ok, account.balance_minor_units, account.currency}
      end
    else
      :error -> {:error, :account_not_found}
    end
  end

  defp required_string(attrs, key) do
    case Map.get(attrs, key) do
      value when is_binary(value) and value != "" -> {:ok, value}
      _ -> {:error, {:invalid_field, key}}
    end
  end

  defp positive_amount(attrs) do
    case Map.get(attrs, :amount_minor_units) do
      amount when is_integer(amount) and amount > 0 and amount <= 9_223_372_036_854_775_807 ->
        {:ok, amount}

      _ ->
        {:error, {:invalid_field, :amount_minor_units}}
    end
  end

  defp valid_currency(attrs) do
    case Map.get(attrs, :currency) do
      currency when is_binary(currency) ->
        if Regex.match?(~r/\A[A-Z]{3}\z/, currency) do
          {:ok, currency}
        else
          {:error, {:invalid_field, :currency}}
        end

      _ ->
        {:error, {:invalid_field, :currency}}
    end
  end

  defp fetch_account(tenant_id, account_id) do
    with {:ok, id} <- Ecto.UUID.cast(account_id) do
      case Repo.get_by(Account, id: id, tenant_id: tenant_id) do
        nil -> {:error, :account_not_found}
        account -> {:ok, account}
      end
    else
      :error -> {:error, :account_not_found}
    end
  end

  defp account_currency(%Account{currency: currency}, currency), do: :ok
  defp account_currency(_account, _currency), do: {:error, :currency_mismatch}

  defp external_clearing_account(tenant_id, currency) do
    now = DateTime.utc_now() |> DateTime.truncate(:microsecond)

    Repo.insert_all(
      Account,
      [
        %{
          id: Ecto.UUID.generate(),
          tenant_id: tenant_id,
          owner_id: "verified-payment-clearing",
          account_type: "external",
          currency: currency,
          balance_minor_units: 0,
          inserted_at: now,
          updated_at: now
        }
      ],
      on_conflict: :nothing,
      conflict_target: [:tenant_id, :owner_id, :account_type, :currency]
    )

    case Repo.get_by(Account,
           tenant_id: tenant_id,
           owner_id: "verified-payment-clearing",
           account_type: "external",
           currency: currency
         ) do
      nil -> {:error, :clearing_account_unavailable}
      account -> {:ok, account}
    end
  end

  defp post_transfer(transfer) do
    now = DateTime.utc_now() |> DateTime.truncate(:microsecond)
    transfer_id = Ecto.UUID.generate()

    transfer_attrs = %{
      id: transfer_id,
      tenant_id: transfer.tenant_id,
      from_account_id: transfer.from_account_id,
      to_account_id: transfer.to_account_id,
      amount_minor_units: transfer.amount_minor_units,
      currency: transfer.currency,
      idempotency_key: transfer.idempotency_key,
      reference: transfer.reference,
      inserted_at: now
    }

    case Repo.insert_all(Transfer, [transfer_attrs],
           on_conflict: :nothing,
           conflict_target: [:tenant_id, :idempotency_key],
           returning: [:id]
         ) do
      {0, _rows} ->
        resolve_duplicate(transfer)

      {1, _rows} ->
        apply_transfer(transfer, transfer_id, now)

      other ->
        Repo.rollback({:unexpected_transfer_insert_result, other})
    end
  end

  defp resolve_duplicate(transfer) do
    case Repo.get_by(Transfer,
           tenant_id: transfer.tenant_id,
           idempotency_key: transfer.idempotency_key
         ) do
      nil ->
        Repo.rollback(:idempotency_conflict)

      existing ->
        if same_transfer?(existing, transfer) do
          {:existing, existing}
        else
          Repo.rollback(:idempotency_conflict)
        end
    end
  end

  defp apply_transfer(transfer, transfer_id, now) do
    account_ids = [transfer.from_account_id, transfer.to_account_id]

    accounts =
      Repo.all(
        from(account in Account,
          where: account.id in ^account_ids and account.tenant_id == ^transfer.tenant_id,
          order_by: account.id,
          lock: "FOR UPDATE"
        )
      )

    if length(accounts) != 2 do
      Repo.rollback(:account_not_found)
    end

    source = Enum.find(accounts, &(&1.id == transfer.from_account_id))
    destination = Enum.find(accounts, &(&1.id == transfer.to_account_id))

    cond do
      source.currency != transfer.currency or destination.currency != transfer.currency ->
        Repo.rollback(:currency_mismatch)

      source.account_type != "external" and
          source.balance_minor_units < transfer.amount_minor_units ->
        Repo.rollback(:insufficient_funds)

      true ->
        update_balance!(transfer.tenant_id, source.id, -transfer.amount_minor_units)
        update_balance!(transfer.tenant_id, destination.id, transfer.amount_minor_units)
        insert_entries!(transfer, transfer_id, now)
        {:created, Repo.get!(Transfer, transfer_id)}
    end
  end

  defp update_balance!(tenant_id, account_id, amount) do
    {1, _} =
      Repo.update_all(
        from(account in Account,
          where: account.id == ^account_id and account.tenant_id == ^tenant_id
        ),
        inc: [balance_minor_units: amount]
      )
  end

  defp insert_entries!(transfer, transfer_id, now) do
    entries = [
      %{
        id: Ecto.UUID.generate(),
        tenant_id: transfer.tenant_id,
        transfer_id: transfer_id,
        account_id: transfer.from_account_id,
        amount_minor_units: -transfer.amount_minor_units,
        currency: transfer.currency,
        inserted_at: now
      },
      %{
        id: Ecto.UUID.generate(),
        tenant_id: transfer.tenant_id,
        transfer_id: transfer_id,
        account_id: transfer.to_account_id,
        amount_minor_units: transfer.amount_minor_units,
        currency: transfer.currency,
        inserted_at: now
      }
    ]

    {2, _} = Repo.insert_all(Entry, entries)
  end

  defp same_transfer?(existing, requested) do
    existing.tenant_id == requested.tenant_id and
      existing.from_account_id == requested.from_account_id and
      existing.to_account_id == requested.to_account_id and
      existing.amount_minor_units == requested.amount_minor_units and
      existing.currency == requested.currency and
      existing.reference == requested.reference
  end
end
