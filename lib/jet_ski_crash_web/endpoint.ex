defmodule JetSkiCrashWeb.Endpoint do
  use Phoenix.Endpoint, otp_app: :jet_ski_crash

  socket("/socket", JetSkiCrashWeb.UserSocket,
    websocket: true,
    longpoll: false
  )

  plug(JetSkiCrashWeb.Router)
end
