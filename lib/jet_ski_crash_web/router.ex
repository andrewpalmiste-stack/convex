defmodule JetSkiCrashWeb.Router do
  use Phoenix.Router

  get("/health", JetSkiCrashWeb.HealthController, :health)
  get("/ready", JetSkiCrashWeb.HealthController, :ready)
end
