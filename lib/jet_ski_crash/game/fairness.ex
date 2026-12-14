defmodule JetSkiCrash.Game.Fairness do
  import Bitwise

  @sample_space 1 <<< 52
  @house_edge_bps 100
  @max_multiplier_bps 100_000_000

  def generate_server_seed do
    :crypto.strong_rand_bytes(32)
  end

  def seed_commitment(server_seed)
      when is_binary(server_seed) and byte_size(server_seed) == 32 do
    {:ok, :crypto.hash(:sha256, server_seed) |> Base.encode16(case: :lower)}
  end

  def seed_commitment(_server_seed), do: {:error, :invalid_server_seed}

  def crash_multiplier_bps(tenant_id, round_id, server_seed, client_seed, nonce)
      when is_binary(tenant_id) and byte_size(tenant_id) > 0 and is_binary(round_id) and
             byte_size(round_id) > 0 and is_binary(server_seed) and byte_size(server_seed) == 32 and
             is_binary(client_seed) and byte_size(client_seed) > 0 and is_integer(nonce) and
             nonce >= 0 do
    message = :erlang.term_to_binary({:jet_ski_crash_v1, tenant_id, round_id, client_seed, nonce})

    <<sample::unsigned-integer-size(52), _rest::bitstring>> =
      :crypto.mac(:hmac, :sha256, server_seed, message)

    denominator = @sample_space - sample

    multiplier =
      div(@sample_space * (10_000 - @house_edge_bps), denominator)
      |> max(10_000)
      |> min(@max_multiplier_bps)

    {:ok, multiplier}
  end

  def crash_multiplier_bps(_tenant_id, _round_id, _server_seed, _client_seed, _nonce),
    do: {:error, :invalid_inputs}

  def verify_round(proof) when is_map(proof) do
    with {:ok, commitment} <- seed_commitment(Map.get(proof, :server_seed)),
         true <- commitment == Map.get(proof, :seed_commitment),
         {:ok, multiplier} <-
           crash_multiplier_bps(
             Map.get(proof, :tenant_id),
             Map.get(proof, :round_id),
             Map.get(proof, :server_seed),
             Map.get(proof, :client_seed),
             Map.get(proof, :nonce)
           ),
         true <- multiplier == Map.get(proof, :crash_multiplier_bps) do
      :ok
    else
      _ -> {:error, :invalid_proof}
    end
  end

  def verify_round(_proof), do: {:error, :invalid_proof}
end
