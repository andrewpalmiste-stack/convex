import Config

config :jet_ski_crash, :valkey_url, System.get_env("VALKEY_URL", "redis://localhost:6379")

config :jet_ski_crash, JetSkiCrash.Repo,
  url: System.get_env("DATABASE_URL", "ecto://postgres:postgres@localhost/jet_ski_crash_dev"),
  pool_size: String.to_integer(System.get_env("POOL_SIZE", "10"))

if config_env() == :prod do
  config :jet_ski_crash, JetSkiCrashWeb.Endpoint,
    secret_key_base: System.fetch_env!("SECRET_KEY_BASE"),
    http: [
      ip: {0, 0, 0, 0},
      port: String.to_integer(System.get_env("PORT", "4000"))
    ]
end
