defmodule JetSkiCrash.MixProject do
  use Mix.Project

  def project do
    [
      app: :jet_ski_crash,
      version: "0.1.0",
      elixir: "~> 1.14",
      start_permanent: Mix.env() == :prod,
      deps: deps(),
      aliases: aliases()
    ]
  end

  def application do
    [
      extra_applications: [:logger, :crypto],
      mod: {JetSkiCrash.Application, []}
    ]
  end

  defp deps do
    [
      {:ecto_sql, "~> 3.11"},
      {:phoenix, "~> 1.7"},
      {:bandit, "~> 1.5"},
      {:redix, "~> 1.2"},
      {:postgrex, "~> 0.17"},
      {:telemetry, "~> 1.2"}
    ]
  end

  defp aliases do
    [
      setup: ["deps.get", "ecto.setup"],
      "ecto.setup": ["ecto.create", "ecto.migrate"],
      "ecto.reset": ["ecto.drop", "ecto.setup"],
      test: ["ecto.create --quiet", "ecto.migrate", "test"]
    ]
  end
end
