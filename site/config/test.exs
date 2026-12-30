import Config

# Configure your database
#
# The MIX_TEST_PARTITION environment variable can be used
# to provide built-in test partitioning in CI environment.
# Run `mix help test` for more information.
config :rom_to_the_com, RomToTheCom.Repo,
  username: "postgres",
  password: "postgres",
  hostname: "localhost",
  database: "rom_to_the_com_test#{System.get_env("MIX_TEST_PARTITION")}",
  pool: Ecto.Adapters.SQL.Sandbox,
  pool_size: System.schedulers_online() * 2

# We don't run a server during test. If one is required,
# you can enable the server option below.
config :rom_to_the_com, RomToTheComWeb.Endpoint,
  url: [host: "www.example.com"],
  http: [ip: {127, 0, 0, 1}, port: 4002],
  secret_key_base: "ZzQ+8hoxlkEd2kwOHJDIr0IzYPEtRxrHk83xmdVoWQ0W8xfHrPme6/pd0pxqRnij",
  server: false

# Print only warnings and errors during test
config :logger, level: :warning

# Initialize plugs at runtime for faster test compilation
config :phoenix, :plug_init_mode, :runtime

# Enable helpful, but potentially expensive runtime checks
config :phoenix_live_view,
  enable_expensive_runtime_checks: true

# Disable OpenTelemetry exporter during tests
config :opentelemetry, traces_exporter: :none
