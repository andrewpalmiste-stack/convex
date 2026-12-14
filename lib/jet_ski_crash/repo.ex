defmodule JetSkiCrash.Repo do
  use Ecto.Repo,
    otp_app: :jet_ski_crash,
    adapter: Ecto.Adapters.Postgres
end
