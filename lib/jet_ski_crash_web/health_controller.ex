defmodule JetSkiCrashWeb.HealthController do
  use Phoenix.Controller, formats: [:json]

  alias JetSkiCrash.Heartbeats

  def health(conn, _params) do
    json(conn, %{status: "ok"})
  end

  def ready(conn, _params) do
    case Heartbeats.ready?() do
      :ok ->
        json(conn, %{status: "ready"})

      {:error, _reason} ->
        conn
        |> put_status(:service_unavailable)
        |> json(%{status: "not_ready"})
    end
  end
end
