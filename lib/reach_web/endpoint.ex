defmodule ReachWeb.Endpoint do
  use Phoenix.Endpoint, otp_app: :reach

  socket "/socket", ReachWeb.UserSocket,
    websocket: true,
    longpoll: false

  # Serve the files built by Vite (see assets/vite.config.js) from
  # "priv/static". Hashed filenames make them safe to cache forever.
  plug Plug.Static,
    at: "/",
    from: :reach,
    gzip: false,
    only: ReachWeb.static_paths()

  plug Plug.RequestId
  plug Plug.Telemetry, event_prefix: [:phoenix, :endpoint]

  plug Plug.Parsers,
    parsers: [:urlencoded, :multipart, :json],
    pass: ["*/*"],
    json_decoder: Phoenix.json_library()

  plug Plug.MethodOverride
  plug Plug.Head
  plug ReachWeb.Router
end
