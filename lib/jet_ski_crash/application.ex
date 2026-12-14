defmodule JetSkiCrash.Application do
  use Application

  @impl true
  def start(_type, _args) do
    valkey_url = Application.fetch_env!(:jet_ski_crash, :valkey_url)

    valkey_children =
      if Application.get_env(:jet_ski_crash, :start_valkey, true) do
        [{Redix, {valkey_url, [name: :valkey]}}]
      else
        []
      end

    children =
      [JetSkiCrash.Repo, {Phoenix.PubSub, name: JetSkiCrash.PubSub}] ++
        valkey_children ++ [JetSkiCrashWeb.Endpoint]

    Supervisor.start_link(children, strategy: :one_for_one, name: JetSkiCrash.Supervisor)
  end

  @impl true
  def config_change(changed, _new, removed) do
    JetSkiCrashWeb.Endpoint.config_change(changed, removed)
    :ok
  end
end
