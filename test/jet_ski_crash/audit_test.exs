defmodule JetSkiCrash.AuditTest do
  use ExUnit.Case, async: false

  alias Ecto.Adapters.SQL.Sandbox
  alias JetSkiCrash.Audit
  alias JetSkiCrash.Audit.Event
  alias JetSkiCrash.Repo

  setup do
    owner = Sandbox.start_owner!(Repo, shared: true)
    on_exit(fn -> Sandbox.stop_owner(owner) end)
    :ok
  end

  test "persists tenant-scoped jackpot audit events and rejects duplicate correlation IDs" do
    handler_id = {:audit_test, make_ref()}

    :ok =
      :telemetry.attach(
        handler_id,
        [:jet_ski_crash, :jackpot, :audited],
        fn event, measurements, metadata, test_pid ->
          send(test_pid, {:telemetry_event, event, measurements, metadata})
        end,
        self()
      )

    on_exit(fn -> :telemetry.detach(handler_id) end)

    attrs = %{
      tenant_id: "aggregator-one",
      event_type: "jackpot.payout",
      actor_id: "system",
      subject_id: "player-42",
      correlation_id: "round-123",
      metadata: %{"amount_minor_units" => 500, "currency" => "USD"}
    }

    assert {:ok, event} = Audit.record_jackpot_event(attrs)

    assert_receive {:telemetry_event, [:jet_ski_crash, :jackpot, :audited], %{count: 1},
                    %{tenant_id: "aggregator-one", event_type: "jackpot.payout"}}

    assert Repo.get!(Event, event.id).tenant_id == "aggregator-one"

    assert {:error, changeset} = Audit.record_jackpot_event(attrs)
    assert changeset.errors[:correlation_id]

    assert {:ok, other_tenant_event} =
             Audit.record_jackpot_event(%{attrs | tenant_id: "aggregator-two"})

    refute other_tenant_event.id == event.id
  end
end
