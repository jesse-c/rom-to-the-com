defmodule RomToTheComWeb.Live.IndexTest do
  use RomToTheComWeb.ConnCase

  import Phoenix.LiveViewTest

  test "a rate-limited edit keeps the form open", %{conn: conn} do
    ip = {192, 0, 2, 10}
    key = "edit_save:192.0.2.10"
    on_exit(fn -> RomToTheCom.RateLimit.set(key, :timer.minutes(10), 0) end)
    RomToTheCom.RateLimit.hit(key, :timer.minutes(10), 10, 10)
    {:ok, view, _html} = live(%{conn | remote_ip: ip}, "/")
    view |> element("tbody tr:first-child button") |> render_click()
    assert render_submit(view, "edit_save", %{}) =~ "Try again later!"
    assert has_element?(view, "#edit-form")
  end
end
