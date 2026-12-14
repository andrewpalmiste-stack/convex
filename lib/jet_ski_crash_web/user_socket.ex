defmodule JetSkiCrashWeb.UserSocket do
  use Phoenix.Socket

  channel("tenant:*", JetSkiCrashWeb.RoomChannel)

  @impl true
  def connect(%{"token" => token}, socket, _connect_info) when is_binary(token) do
    case Phoenix.Token.verify(JetSkiCrashWeb.Endpoint, "tenant-socket", token, max_age: 900) do
      {:ok, %{"tenant_id" => tenant_id}} when is_binary(tenant_id) ->
        if Regex.match?(~r/\A[a-zA-Z0-9_-]{1,64}\z/, tenant_id) do
          {:ok, assign(socket, :tenant_id, tenant_id)}
        else
          :error
        end

      {:error, _reason} ->
        :error
    end
  end

  def connect(_params, _socket, _connect_info), do: :error

  @impl true
  def id(_socket), do: nil
end
