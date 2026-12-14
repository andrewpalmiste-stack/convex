defmodule JetSkiCrash.Game.FairnessTest do
  use ExUnit.Case, async: true

  alias JetSkiCrash.Game.Fairness

  test "committed seed deterministically proves a tenant-bound crash result" do
    server_seed = :crypto.hash(:sha256, "server-seed")
    {:ok, commitment} = Fairness.seed_commitment(server_seed)

    {:ok, multiplier} =
      Fairness.crash_multiplier_bps("aggregator-one", "round-42", server_seed, "client-seed", 7)

    proof = %{
      tenant_id: "aggregator-one",
      round_id: "round-42",
      server_seed: server_seed,
      seed_commitment: commitment,
      client_seed: "client-seed",
      nonce: 7,
      crash_multiplier_bps: multiplier
    }

    assert :ok = Fairness.verify_round(proof)

    assert {:ok, ^multiplier} =
             Fairness.crash_multiplier_bps(
               "aggregator-one",
               "round-42",
               server_seed,
               "client-seed",
               7
             )

    assert {:ok, other_tenant_multiplier} =
             Fairness.crash_multiplier_bps(
               "aggregator-two",
               "round-42",
               server_seed,
               "client-seed",
               7
             )

    refute multiplier == other_tenant_multiplier

    assert {:error, :invalid_proof} =
             Fairness.verify_round(%{proof | crash_multiplier_bps: 10_000})
  end

  test "rejects malformed seeds and nonpositive context" do
    assert {:error, :invalid_server_seed} = Fairness.seed_commitment("short")
    assert {:error, :invalid_inputs} = Fairness.crash_multiplier_bps("", "r", <<0::256>>, "c", 1)

    assert {:error, :invalid_inputs} =
             Fairness.crash_multiplier_bps("t", "r", <<0::256>>, "c", -1)
  end
end
