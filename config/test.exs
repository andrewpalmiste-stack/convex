import Config

config :jet_ski_crash, JetSkiCrashWeb.Endpoint, server: false

config :jet_ski_crash, JetSkiCrash.Repo,
  url: "ecto://postgres:postgres@localhost/jet_ski_crash_test",
  pool: Ecto.Adapters.SQL.Sandbox

config :jet_ski_crash, :start_valkey, false
