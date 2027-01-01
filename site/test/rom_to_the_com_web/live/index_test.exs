defmodule RomToTheComWeb.Live.IndexTest do
  use RomToTheComWeb.ConnCase

  import Phoenix.LiveViewTest

  test "a rate-limited edit keeps the form open", %{conn: conn} do
    ip = {192, 0, 2, 10}
    key = "edit_save:192.0.2.10"
    on_exit(fn -> RomToTheCom.RateLimit.set(key, :timer.minutes(10), 0) end)
    RomToTheCom.RateLimit.hit(key, :timer.minutes(10), 10, 10)
    {:ok, view, _html} = live(Plug.Test.put_peer_data(conn, %{address: ip}), "/")
    view |> element("tbody tr:first-child [phx-click=edit_open]") |> render_click()
    assert render_submit(view, "edit_save", %{}) =~ "Try again later!"
    assert has_element?(view, "#edit-form")
  end

  test "stale edits leave the page usable", %{conn: conn} do
    {:ok, view, _} = live(conn, "/")
    render_click(view, "edit_open", %{"id" => "retired-film"})
    render_click(view, "edit_reset")
    render_change(view, "edit_validate", %{})
    render_submit(view, "edit_save", %{})
    refute has_element?(view, "#edit-form")
    assert has_element?(view, "#rom-com-slider")
  end

  test "search rejects invalid values and retains the last valid text", %{conn: conn} do
    {:ok, view, _} = live(conn, "/")

    for query <- ["Love", String.duplicate("a", 257), nil] do
      render_hook(view, "search", %{"search" => query})
      assert has_element?(view, "#search-input[value=Love]")
    end
  end

  test "slider percentages follow the position and invalid positions are ignored", %{conn: conn} do
    {:ok, view, _} = live(conn, "/")

    for {pos, label} <- [{0, "99%/1%"}, {100, "1%/99%"}, {35, "65%/35%"}, {37, "65%/35%"}] do
      render_hook(view, "slider-update", %{pos: pos, displayRom: 50, displayCom: 50})
      assert has_element?(view, "#slider-value", label)
    end
  end

  test "slider movements share one pending write with the latest selection", %{conn: conn} do
    {:ok, view, _} = live(conn, "/")
    for pos <- [15, 25, 40], do: render_hook(view, "slider-update", %{pos: pos})
    send(view.pid, {:record_event, :drag})
    render(view)

    await_events()
    assert [%{properties: %{"rom" => 60, "com" => 40}}] = RomToTheCom.Repo.all(RomToTheCom.Event)
  end

  test "saved suggestions survive a notification timeout", %{conn: conn} do
    previous = Req.default_options()
    on_exit(fn -> Req.default_options(previous) end)
    parent = self()

    Req.default_options(
      plug: fn conn ->
        send(parent, :attempted)
        Req.Test.transport_error(conn, :timeout)
      end,
      retry: false
    )

    {:ok, view, _} = live(conn, "/")

    assert render_submit(view, "suggestion_save", %{
             "imdb-link" => "https://www.imdb.com/title/tt1234567/",
             "romance-percentage" => "45",
             "comedy-percentage" => "55"
           }) =~ "Suggestion submitted!"

    assert_receive :attempted, 1000
    assert RomToTheCom.Repo.aggregate(RomToTheCom.Suggestion, :count) == 1
  end

  test "Railway visitors behind the same proxy have independent submission limits", %{conn: conn} do
    Application.put_env(:rom_to_the_com, :railway_proxy, true)
    on_exit(fn -> Application.delete_env(:rom_to_the_com, :railway_proxy) end)
    key = "suggestion_save:192.0.2.22"
    RomToTheCom.RateLimit.set(key, :timer.minutes(10), 10)
    on_exit(fn -> RomToTheCom.RateLimit.set(key, :timer.minutes(10), 0) end)
    {:ok, first, _} = live(put_req_header(conn, "x-real-ip", "192.0.2.22"), "/")
    {:ok, second, _} = live(put_req_header(conn, "x-real-ip", "192.0.2.23"), "/")
    assert render_submit(first, "suggestion_save", %{}) =~ "Try again later!"
    refute render_submit(second, "suggestion_save", %{}) =~ "Try again later!"
  end

  test "previews record only visible posters and use catalogue metadata", %{conn: conn} do
    {:ok, view, _} = live(conn, "/")
    render_change(view, "search", %{"search" => "Mannequin"})
    id = "da565472-d057-4c01-9c0f-39095dd5c7bd"
    assert has_element?(view, "#film-results button[data-film-id='#{id}']", "Mannequin")
    render_hook(view, "poster-preview", %{id: id, interaction: "tap", title: "ignored"})
    assert_push_event view, "track-event", %{name: "Poster preview", props: props}
    assert props == %{film_id: id, title: "Mannequin", interaction: "tap"}

    render_hook(view, "poster-preview", %{id: id, interaction: "invalid"})
    render_change(view, "search", %{"search" => "Splash"})
    render_hook(view, "poster-preview", %{id: id, interaction: "hover"})
    refute_push_event view, "track-event", %{name: "Poster preview"}
    await_events()

    assert [
             %{
               type: :poster_preview,
               properties: %{"film_id" => ^id, "title" => "Mannequin", "interaction" => "tap"}
             }
           ] = RomToTheCom.Repo.all(RomToTheCom.Event)
  end

  test "a settled hover produces one Plausible event", %{conn: conn} do
    {:ok, view, _} = live(conn, "/")
    id = "da565472-d057-4c01-9c0f-39095dd5c7bd"
    render_hook(view, "poster-preview", %{id: id, interaction: "hover"})

    assert_push_event view, "track-event", %{
      name: "Poster preview",
      props: %{film_id: ^id, title: "Mannequin", interaction: "hover"}
    }

    refute_push_event view, "track-event", %{name: "Poster preview"}
    await_events()
  end

  test "only settled searches are recorded, including those without results", %{conn: conn} do
    {:ok, view, _} = live(conn, "/")

    for query <- ["Man", "Mannequin"] do
      view |> form("#film-search", search: query) |> render_change()
    end

    send(view.pid, {:timeout, make_ref(), {:search_settled, %{term: "Man", result_count: 3}}})
    refute_push_event view, "track-event", _, 100
    assert RomToTheCom.Repo.all(RomToTheCom.Event) == []
    assert_push_event view, "track-event", %{name: "Film search", props: props}, 1500
    assert props == %{term: "Mannequin", result_count: 1}
    await_events()
    assert [%{type: :search, properties: properties}] = RomToTheCom.Repo.all(RomToTheCom.Event)
    assert properties == %{"term" => "Mannequin", "result_count" => 1}
    render_change(view, "search", %{"search" => "Missing film xyz"})
    assert_push_event view, "track-event", %{name: "Film search", props: unmatched}, 1500
    assert unmatched == %{result_count: 0}
    await_events()

    assert Enum.any?(RomToTheCom.Repo.all(RomToTheCom.Event), fn event ->
             event.properties == %{"term" => "Missing film xyz", "result_count" => 0}
           end)
  end

  test "blank, oversized and contact-like search terms stay out of analytics", %{conn: conn} do
    {:ok, view, _} = live(conn, "/")

    for term <- [
          "   ",
          String.duplicate("a", 101),
          "me@example.org",
          "+44 7700 900123",
          "https://example.org"
        ] do
      render_change(view, "search", %{"search" => term})
    end

    refute_push_event view, "track-event", _, 800
    await_events()
    assert RomToTheCom.Repo.all(RomToTheCom.Event) == []
  end

  test "an oversized search cancels analytics for the previous value", %{conn: conn} do
    {:ok, view, _} = live(conn, "/")
    render_change(view, "search", %{"search" => "Mannequin"})
    render_change(view, "search", %{"search" => String.duplicate("x", 257)})
    refute_push_event view, "track-event", _, 800
    await_events()
    assert RomToTheCom.Repo.all(RomToTheCom.Event) == []
  end

  defp await_events do
    for pid <- Task.Supervisor.children(RomToTheCom.AnalyticsTasks) do
      ref = Process.monitor(pid)
      assert_receive {:DOWN, ^ref, :process, ^pid, _}, 1000
    end
  end
end
