defmodule RomToTheComWeb.Live.Index do
  @moduledoc false
  use RomToTheComWeb, :live_view

  alias RomToTheCom.Repo
  alias RomToTheCom.Suggestion
  alias RomToTheCom.Event
  alias RomToTheCom.Edit

  NimbleCSV.define(MyParser, separator: ",", escape: "\"")

  @poster_base_url "https://image.tmdb.org/t/p/w500/"
  @default_rom 50
  @default_com 50
  @default_pos 50

  def mount(_params, _session, socket) do
    {:ok, all_films} = load_csv()

    rom = @default_rom
    com = @default_com
    pos = @default_pos

    search = ""

    {:ok, filtered_films} = filter_films(all_films, rom, com, search)

    socket =
      assign(
        socket,
        all_films: all_films,
        filtered_films: filtered_films,
        rom: rom,
        com: com,
        pos: pos,
        search: search,
        suggestion:
          to_form(
            Ecto.Changeset.change(%Suggestion{
              romance_percentage: rom,
              comedy_percentage: com
            })
          ),
        edit: nil,
        details_open: false,
        pending_events: %{},
        search_timer: nil,
        client_ip: if(connected?(socket), do: client_ip(socket))
      )

    {:ok, socket}
  end

  def handle_event("slider-update", %{"pos" => pos}, socket) when pos in 0..100//5 do
    com = pos |> max(1) |> min(99)
    rom = 100 - com

    {:ok, filtered_films} =
      filter_films(socket.assigns.all_films, rom, com, socket.assigns.search)

    socket = queue_event(socket, :drag, :slider_drag, rom, com)

    {
      :noreply,
      assign(
        socket,
        filtered_films: filtered_films,
        rom: rom,
        com: com,
        pos: pos
      )
    }
  end

  def handle_event("slider-update", _, socket), do: {:noreply, socket}

  def handle_event("poster-preview", %{"id" => id, "interaction" => interaction}, socket)
      when is_binary(id) and interaction in ["hover", "tap", "keyboard"] do
    case Enum.find(socket.assigns.filtered_films, &(&1.id == id)) do
      %{poster: poster} = film when is_binary(poster) ->
        props = %{film_id: film.id, title: film.title, interaction: interaction}
        record_interest(socket, :poster_preview, props)
        {:noreply, push_event(socket, "track-event", %{name: "Poster preview", props: props})}

      _ ->
        {:noreply, socket}
    end
  end

  def handle_event("poster-preview", _, socket), do: {:noreply, socket}

  def handle_event("toggle_details", _params, socket) do
    socket =
      socket
      |> push_event("track-event", %{name: "Suggestion form toggle"})
      |> assign(details_open: not socket.assigns.details_open)

    {:noreply, socket}
  end

  def handle_event("feeling_lucky", _params, socket) do
    rom = generate_random_percentage()
    com = 100 - rom

    pos =
      case com do
        1 -> 0
        99 -> 100
        n -> n
      end

    {:ok, filtered_films} =
      filter_films(socket.assigns.all_films, rom, com, socket.assigns.search)

    socket = queue_event(socket, :click, :im_feeling_lucky_button, rom, com)

    {
      :noreply,
      socket
      |> push_event("track-event", %{name: "Feeling lucky"})
      |> assign(
        filtered_films: filtered_films,
        rom: rom,
        com: com,
        pos: pos
      )
    }
  end

  def handle_event("suggestion_validate", params, socket) do
    params =
      %{
        imdb_link: params["imdb-link"],
        romance_percentage: params["romance-percentage"],
        comedy_percentage: params["comedy-percentage"]
      }

    suggestion =
      %Suggestion{}
      |> Suggestion.create_changeset(params)
      |> to_form(action: :validate)

    {:noreply, assign(socket, suggestion: suggestion)}
  end

  def handle_event("suggestion_save", params, socket) do
    params =
      %{
        imdb_link: params["imdb-link"],
        romance_percentage: params["romance-percentage"],
        comedy_percentage: params["comedy-percentage"]
      }

    changeset =
      %Suggestion{}
      |> Suggestion.create_changeset(params)
      |> Map.put(:action, :insert)

    cond do
      match?(
        {:deny, _limit},
        RomToTheCom.RateLimit.hit(
          "suggestion_save:#{socket.assigns[:client_ip]}",
          :timer.minutes(10),
          10
        )
      ) ->
        socket =
          socket
          |> assign(suggestion: to_form(changeset))
          |> clear_flash()
          |> put_flash(:error, "Try again later!")

        {:noreply, socket}

      changeset.valid? ->
        case Repo.insert(changeset) do
          {:ok, _suggestion} ->
            RomToTheCom.Notifications.send_message(
              "Suggestion submitted! IMDB link: #{Ecto.Changeset.get_field(changeset, :imdb_link)}, romance percentage: #{Ecto.Changeset.get_field(changeset, :romance_percentage)}%, comedy percentage: #{Ecto.Changeset.get_field(changeset, :comedy_percentage)}%"
            )

            socket =
              socket
              |> put_flash(:info, "Suggestion submitted!")
              |> push_event("track-event", %{name: "Submit suggestion"})
              |> assign(
                suggestion:
                  to_form(
                    Ecto.Changeset.change(%Suggestion{
                      romance_percentage: @default_rom,
                      comedy_percentage: @default_com
                    })
                  ),
                details_open: false
              )

            {:noreply, socket}

          {:error, %Ecto.Changeset{} = changeset} ->
            {:noreply, assign(socket, suggestion: to_form(changeset))}
        end

      true ->
        {:noreply, assign(socket, suggestion: to_form(changeset))}
    end
  end

  def handle_event("edit_open", params, socket) do
    case Enum.find(socket.assigns.all_films, &(&1.id == params["id"])) do
      nil -> {:noreply, assign(socket, edit: nil)}
      film -> open_edit(socket, film)
    end
  end

  def handle_event(event, _params, %{assigns: %{edit: nil}} = socket)
      when event in ["edit_save", "edit_validate", "edit_reset"] do
    {:noreply, socket}
  end

  def handle_event("edit_save", params, socket) do
    film = socket.assigns.edit.film

    params =
      %{
        film_id: film.id,
        romance_percentage: params["romance-percentage"],
        comedy_percentage: params["comedy-percentage"]
      }

    changeset =
      %Edit{}
      |> Edit.create_changeset(params)
      |> Map.put(:action, :insert)

    cond do
      match?(
        {:deny, _limit},
        RomToTheCom.RateLimit.hit(
          "edit_save:#{socket.assigns[:client_ip]}",
          :timer.minutes(10),
          10
        )
      ) ->
        socket =
          socket
          |> assign(edit: %{film: film, form: to_form(changeset)})
          |> clear_flash()
          |> put_flash(:error, "Try again later!")

        {:noreply, socket}

      changeset.valid? ->
        case Repo.insert(changeset) do
          {:ok, _edit} ->
            RomToTheCom.Notifications.send_message(
              "Edit submitted! Title: #{socket.assigns.edit.film.title}, romance percentage: #{socket.assigns.edit.film.rank.rom} → #{Ecto.Changeset.get_field(changeset, :romance_percentage)}%, comedy percentage: #{socket.assigns.edit.film.rank.com} → #{Ecto.Changeset.get_field(changeset, :comedy_percentage)}%"
            )

            socket =
              socket
              |> put_flash(:info, "Edit submitted!")
              |> push_event("track-event", %{name: "Save edit"})
              |> assign(edit: nil)

            {:noreply, socket}

          {:error, %Ecto.Changeset{} = changeset} ->
            {:noreply, assign(socket, edit: %{film: film, form: to_form(changeset)})}
        end

      true ->
        {:noreply, assign(socket, edit: %{film: film, form: to_form(changeset)})}
    end
  end

  def handle_event("edit_validate", params, socket) do
    params =
      %{
        romance_percentage: params["romance-percentage"],
        comedy_percentage: params["comedy-percentage"]
      }

    form =
      %Edit{}
      |> Edit.create_changeset(params)
      |> to_form(action: :validate)

    {:noreply,
     assign(socket,
       edit: %{
         film: socket.assigns.edit.film,
         form: form
       }
     )}
  end

  def handle_event("edit_reset", _params, socket) do
    form =
      to_form(
        Ecto.Changeset.change(%Edit{
          romance_percentage: socket.assigns.edit.film.rank.rom,
          comedy_percentage: socket.assigns.edit.film.rank.com
        })
      )

    {
      :noreply,
      socket
      |> push_event("track-event", %{name: "Reset edit"})
      |> assign(
        edit: %{
          film: socket.assigns.edit.film,
          form: form
        }
      )
    }
  end

  def handle_event("edit_cancel", _params, socket) do
    {
      :noreply,
      socket
      |> push_event("track-event", %{name: "Cancel edit"})
      |> assign(edit: nil)
    }
  end

  def handle_event("search", %{"search" => search}, socket)
      when is_binary(search) and byte_size(search) <= 256 do
    {:ok, filtered_films} =
      filter_films(socket.assigns.all_films, socket.assigns.rom, socket.assigns.com, search)

    socket =
      socket
      |> cancel_search_timer()
      |> assign(filtered_films: filtered_films, search: search)
      |> schedule_search(String.trim(search))

    {:noreply, socket}
  end

  def handle_event("search", _, socket), do: {:noreply, cancel_search_timer(socket)}

  defp cancel_search_timer(socket) do
    if timer = socket.assigns.search_timer, do: Process.cancel_timer(timer)
    assign(socket, :search_timer, nil)
  end

  defp schedule_search(socket, term) do
    if recordable_search?(term) do
      # The form already debounces input for 200 ms.
      properties = %{term: term, result_count: length(socket.assigns.filtered_films)}
      timer = :erlang.start_timer(600, self(), {:search_settled, properties})
      assign(socket, :search_timer, timer)
    else
      socket
    end
  end

  # Avoid collecting obvious contact details, web addresses and long identifiers.
  defp recordable_search?(term) do
    byte_size(term) in 1..100 and
      not Regex.match?(
        ~r/@|https?:|www\.|\w\.[a-z]{2,}\b|(?:\d[\s()+.-]*){7}|[a-z0-9_-]{32}/iu,
        term
      )
  end

  defp client_ip(socket) do
    peer = get_connect_info(socket, :peer_data).address

    # Only Railway's public ingress supplies a trusted X-Real-IP.
    address =
      with true <- Application.get_env(:rom_to_the_com, :railway_proxy, false),
           [ip] <- for({"x-real-ip", value} <- get_connect_info(socket, :x_headers), do: value),
           {:ok, parsed} <- :inet.parse_strict_address(String.to_charlist(ip)) do
        parsed
      else
        _ -> peer
      end

    address |> :inet.ntoa() |> to_string()
  end

  defp queue_event(socket, type, element, rom, com) do
    pending = socket.assigns.pending_events

    unless Map.has_key?(pending, type),
      do: Process.send_after(self(), {:record_event, type}, 1000)

    properties = %{element: element, rom: rom, com: com}
    assign(socket, :pending_events, Map.put(pending, type, properties))
  end

  def handle_info(
        {:timeout, ref, {:search_settled, properties}},
        %{assigns: %{search_timer: ref}} = socket
      ) do
    record_interest(socket, :search, properties)
    event = %{name: "Film search", props: plausible_search_props(properties)}

    {:noreply, socket |> assign(:search_timer, nil) |> push_event("track-event", event)}
  end

  # Cancellation can race with a timeout already in the mailbox.
  def handle_info({:timeout, _, {:search_settled, _}}, socket), do: {:noreply, socket}

  def handle_info({:record_event, type}, socket) do
    {properties, pending} = Map.pop(socket.assigns.pending_events, type)

    if properties, do: record_event(type, properties)
    {:noreply, assign(socket, :pending_events, pending)}
  end

  # Only share terms that occur in a public catalogue title. Unmatched text
  # may contain personal information even after the contact details check.
  defp plausible_search_props(%{result_count: 0}), do: %{result_count: 0}

  defp plausible_search_props(%{term: term, result_count: count}) do
    %{term: term, result_count: count}
  end

  defp record_interest(socket, type, properties) do
    key = "analytics:#{type}:#{socket.assigns.client_ip}"

    if match?({:allow, _}, RomToTheCom.RateLimit.hit(key, :timer.minutes(1), 60)) do
      record_event(type, properties)
    end
  end

  defp record_event(type, properties) do
    # Analytics are best effort. Drop a sample if both workers are busy.
    Task.Supervisor.start_child(RomToTheCom.AnalyticsTasks, fn ->
      %Event{}
      |> Event.create_changeset(%{type: type, version: 1, properties: properties})
      |> Repo.insert()
    end)
  end

  defp open_edit(socket, film) do
    form =
      to_form(
        Ecto.Changeset.change(%Edit{
          romance_percentage: film.rank.rom,
          comedy_percentage: film.rank.com
        })
      )

    {
      :noreply,
      socket
      |> push_event("track-event", %{name: "Edit film"})
      |> assign(
        edit: %{
          film: film,
          form: form
        }
      )
    }
  end

  defp load_csv do
    path = Application.app_dir(:rom_to_the_com, "priv/films.csv")

    with {:ok, content} <- File.read(path),
         parsed_csv <- MyParser.parse_string(content),
         [_headers | rows] <- parsed_csv do
      {:ok, Enum.map(rows, &process_row/1)}
    else
      {:error, reason} -> {:error, reason}
      _ -> {:error, "Failed to parse CSV"}
    end
  end

  defp process_row([id, title, year, rank, poster]) do
    [rom, com] = String.split(rank, "/")

    {year, _rem} = Integer.parse(year)
    {rom, _rem} = Integer.parse(rom)
    {com, _rem} = Integer.parse(com)

    %{
      id: id,
      title: title,
      year: year,
      rank: %{rom: rom, com: com},
      poster: poster_to_url(poster)
    }
  end

  defp poster_to_url(poster)
  defp poster_to_url(""), do: nil
  defp poster_to_url(poster), do: Path.join([@poster_base_url, poster])

  defp filter_films(films, target_rom, target_com, search)

  defp filter_films(films, target_rom, target_com, "") do
    {
      :ok,
      Enum.filter(films, fn %{rank: %{rom: rom, com: com}} ->
        rom == target_rom && com == target_com
      end)
    }
  end

  defp filter_films(films, _target_rom, _target_com, search) do
    query = String.downcase(search)

    {
      :ok,
      Enum.filter(films, fn %{title: title} ->
        title
        |> String.downcase()
        |> String.contains?(query)
      end)
    }
  end

  defp generate_random_percentage do
    case Enum.random(1..20) do
      1 -> 1
      20 -> 99
      n -> n * 5
    end
  end
end
