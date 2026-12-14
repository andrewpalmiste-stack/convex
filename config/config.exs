import Config

config :jet_ski_crash,
  ecto_repos: [JetSkiCrash.Repo]

config :jet_ski_crash, JetSkiCrash.Repo,
  url: "ecto://postgres:postgres@localhost/jet_ski_crash_dev",
  pool_size: 10

config :jet_ski_crash, JetSkiCrashWeb.Endpoint,
  adapter: Bandit.PhoenixAdapter,
  url: [host: "localhost"],
  http: [ip: {0, 0, 0, 0}, port: 4000],
  server: true,
  pubsub_server: JetSkiCrash.PubSub,
  secret_key_base:
    "development-secret-key-base-not-for-production-00000000000000000000000000000000"

config :jet_ski_crash, :valkey_url, "redis://localhost:6379"

import_config "#{config_env()}.exs"
