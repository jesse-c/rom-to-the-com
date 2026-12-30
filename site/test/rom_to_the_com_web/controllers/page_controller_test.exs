defmodule RomToTheComWeb.PageControllerTest do
  use RomToTheComWeb.ConnCase

  test "GET /", %{conn: conn} do
    conn = get(conn, ~p"/")
    assert html_response(conn, 200) =~ "Rom-to-the-Com"
  end

  test "Railway domain redirects to the configured host with the query intact", %{conn: conn} do
    conn = get(%{conn | host: "example-production.up.railway.app"}, "/?a=1")
    assert redirected_to(conn) == "https://www.example.com/?a=1"
  end
end
