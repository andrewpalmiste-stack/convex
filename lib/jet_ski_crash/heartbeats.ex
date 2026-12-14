defmodule JetSkiCrash.Heartbeats do
  @ttl_seconds 45

  def touch(key) do
    case Redix.command(:valkey, ["SET", key, "1", "EX", Integer.to_string(@ttl_seconds)],
           timeout: 1_000
         ) do
      {:ok, "OK"} -> :ok
      {:error, reason} -> {:error, reason}
    end
  end

  def ready? do
    case Redix.command(:valkey, ["PING"], timeout: 500) do
      {:ok, "PONG"} -> :ok
      {:error, reason} -> {:error, reason}
      {:ok, response} -> {:error, {:unexpected_response, response}}
    end
  end
end
