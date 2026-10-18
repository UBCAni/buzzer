import Config

# For development, we disable any cache and enable debugging.
#
# The Vite dev server (http://localhost:5173) proxies /socket to
# this endpoint, so run it alongside `mix phx.server`.
config :reach, ReachWeb.Endpoint,
  http: [ip: {127, 0, 0, 1}, port: 4000],
  check_origin: false,
  debug_errors: true,
  secret_key_base: "qYhK/VsOincVOtID8yW+P5ur/QDCMx2x2t9WosqiEErxxdwb8OslC6IA9H+BAMME",
  watchers: [npm: ["run", "dev", cd: Path.expand("../assets", __DIR__)]]

# Do not include metadata nor timestamps in development logs
config :logger, :default_formatter, format: "[$level] $message\n"

# Set a higher stacktrace during development. Avoid configuring such
# in production as building large stacktraces may be expensive.
config :phoenix, :stacktrace_depth, 20
