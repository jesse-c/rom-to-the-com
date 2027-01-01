# This file is responsible for configuring your application
# and its dependencies with the aid of the Config module.
#
# This configuration file is loaded before any dependency and
# is restricted to this project.

# General application configuration
import Config

config :sentry, client: RomToTheCom.SentryClient

config :rom_to_the_com,
  ecto_repos: [RomToTheCom.Repo],
  generators: [timestamp_type: :utc_datetime]

# Configures the endpoint
config :rom_to_the_com, RomToTheComWeb.Endpoint,
  url: [host: "localhost"],
  adapter: Bandit.PhoenixAdapter,
  render_errors: [
    formats: [html: RomToTheComWeb.ErrorHTML, json: RomToTheComWeb.ErrorJSON],
    layout: false
  ],
  pubsub_server: RomToTheCom.PubSub,
  live_view: [signing_salt: "VApJ9RlN"]

# Configure esbuild (the version is required)
config :esbuild,
  version: "0.25.4",
  rom_to_the_com: [
    args:
      ~w(js/app.js --bundle --target=es2022 --outdir=../priv/static/assets/js --external:/fonts/* --external:/images/* --alias:@=.),
    cd: Path.expand("../assets", __DIR__),
    env: %{"NODE_PATH" => [Path.expand("../deps", __DIR__), Mix.Project.build_path()]}
  ]

# Configure tailwind (the version is required)
config :tailwind,
  version: "4.3.5",
  rom_to_the_com: [
    args: ~w(
      --input=assets/css/app.css
      --output=priv/static/assets/css/app.css
    ),
    cd: Path.expand("..", __DIR__),
    env: %{"NODE_PATH" => [Path.expand("../deps", __DIR__), Mix.Project.build_path()]}
  ]

# Configures Elixir's Logger
config :logger, :console,
  format: "$time $metadata[$level] $message\n",
  metadata: [:request_id]

# Use Jason for JSON parsing in Phoenix
config :phoenix, :json_library, Jason

# Import environment specific config. This must remain at the bottom
# of this file so it overrides the configuration defined above.
import_config "#{config_env()}.exs"
