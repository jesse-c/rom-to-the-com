defmodule RomToTheComWeb.Router do
  use RomToTheComWeb, :router

  pipeline :browser do
    plug :accepts, ["html"]
    plug :fetch_session
    plug :fetch_live_flash
    plug :put_root_layout, html: {RomToTheComWeb.Layouts, :root}
    plug :protect_from_forgery
    plug :put_secure_browser_headers
    plug :redirect_www
  end

  def redirect_www(conn, _opts) do
    host = RomToTheComWeb.Endpoint.host()

    if host == "localhost" or conn.host == host do
      conn
    else
      url = "https://#{host}#{conn.request_path}"
      url = if conn.query_string != "", do: "#{url}?#{conn.query_string}", else: url

      conn
      |> Phoenix.Controller.redirect(external: url)
      |> Plug.Conn.halt()
    end
  end

  pipeline :api do
    plug :accepts, ["json"]
  end

  scope "/", RomToTheComWeb do
    get "/healthz", HealthController, :healthz
  end

  scope "/", RomToTheComWeb do
    pipe_through(:browser)

    live_session :default do
      live("/", Live.Index)
    end
  end

  # Enable LiveDashboard in development
  if Application.compile_env(:rom_to_the_com, :dev_routes) do
    # If you want to use the LiveDashboard in production, you should put
    # it behind authentication and allow only admins to access it.
    # If your application does not have an admins-only section yet,
    # you can use Plug.BasicAuth to set up some basic authentication
    # as long as you are also using SSL (which you should anyway).
    import Phoenix.LiveDashboard.Router

    scope "/dev" do
      pipe_through :browser

      live_dashboard "/dashboard", metrics: RomToTheComWeb.Telemetry
    end
  end
end
