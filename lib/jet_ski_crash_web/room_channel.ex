defmodule JetSkiCrashWeb.RoomChannel do
  use Phoenix.Channel

  alias JetSkiCrash.Heartbeats

  @heartbeat_interval_seconds 10
  @room_id_pattern ~r/\A[a-zA-Z0-9_-]{1,64}\z/

  @impl true
  def join("tenant:" <> tenant_and_room, _payload, socket) do
    case String.split(tenant_and_room, ":room:", parts: 2) do
      [tenant_id, room_id] ->
        if tenant_id == socket.assigns.tenant_id and Regex.match?(@room_id_pattern, room_id) do
          join_room(tenant_id, room_id, socket)
        else
          {:error, %{reason: "invalid_tenant_or_room"}}
        end

      _ ->
        {:error, %{reason: "invalid_room"}}
    end
  end

  @impl true
  def handle_in("heartbeat", _payload, socket) do
    now = System.monotonic_time(:second)
    elapsed = now - socket.assigns.last_heartbeat_at

    if elapsed >= @heartbeat_interval_seconds do
      case Heartbeats.touch(socket.assigns.heartbeat_key) do
        :ok -> {:noreply, assign(socket, :last_heartbeat_at, now)}
        {:error, _reason} -> {:stop, :heartbeat_store_unavailable, socket}
      end
    else
      {:noreply, socket}
    end
  end

  defp join_room(tenant_id, room_id, socket) do
    connection_id = :crypto.strong_rand_bytes(16) |> Base.url_encode64(padding: false)
    heartbeat_key = "heartbeat:#{tenant_id}:#{room_id}:#{connection_id}"

    case Heartbeats.touch(heartbeat_key) do
      :ok ->
        {:ok,
         socket
         |> assign(:heartbeat_key, heartbeat_key)
         |> assign(:last_heartbeat_at, System.monotonic_time(:second))}

      {:error, _reason} ->
        {:error, %{reason: "heartbeat_store_unavailable"}}
    end
  end
end
