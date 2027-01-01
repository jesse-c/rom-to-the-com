defmodule RomToTheComWeb.TransportTest do
  use RomToTheComWeb.ConnCase

  test "Railway HTTPS responses set HSTS and secure session cookies while health checks stay local",
       %{conn: conn} do
    config = Config.Reader.read!("config/prod.exs", env: :prod)
    options = Plug.SSL.init(config[:rom_to_the_com][@endpoint][:force_ssl])

    response =
      conn
      |> put_req_header("x-forwarded-proto", "https")
      |> Plug.SSL.call(options)
      |> RomToTheComWeb.Endpoint.call([])

    assert response.status == 200
    assert ["max-age=" <> _] = get_resp_header(response, "strict-transport-security")
    assert Enum.any?(get_resp_header(response, "set-cookie"), &String.contains?(&1, "; secure"))

    check = Plug.SSL.call(Plug.Test.conn(:get, "/healthz"), options)
    refute check.halted
    assert check.scheme == :http
  end

  test "static files use gzip only when the client accepts it", %{conn: conn} do
    plain = get(conn, "/robots.txt")
    compressed = conn |> put_req_header("accept-encoding", "gzip") |> get("/robots.txt")

    assert get_resp_header(plain, "content-encoding") == []
    assert get_resp_header(compressed, "content-encoding") == ["gzip"]
    assert :zlib.gunzip(response(compressed, 200)) == response(plain, 200)
  end
end
