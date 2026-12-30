defmodule Mix.Tasks.CheckDuplicates do
  @moduledoc """
  Mix task to check for duplicate UUIDs and films in the films CSV file.

  ## Usage

      mix check_duplicates

  This task will:
  - Load all films from priv/films.csv
  - Check for duplicate UUIDs
  - Check for duplicate films by normalised title and year
  - Exit with error if duplicates are found
  """
  use Mix.Task

  NimbleCSV.define(FilmsParser, separator: ",", escape: "\"")

  @shortdoc "Check for duplicate UUIDs and films in films.csv"

  @impl Mix.Task
  def run(args) do
    Mix.shell().info("Checking for duplicate UUIDs and films in films.csv...")

    case load_films(args) do
      {:ok, films} ->
        check_for_duplicates(films)

      {:error, reason} ->
        Mix.raise("Failed to load films: #{inspect(reason)}")
    end
  end

  defp load_films([path | _]), do: load_films_from(path)
  defp load_films([]), do: load_films_from(Application.app_dir(:rom_to_the_com, "priv/films.csv"))

  defp load_films_from(path) do
    case File.read(path) do
      {:ok, content} ->
        films =
          content
          |> FilmsParser.parse_string()
          |> Enum.map(&extract_film_data/1)

        {:ok, films}

      {:error, reason} ->
        {:error, reason}
    end
  end

  defp extract_film_data([id, title, year | _]) do
    %{id: id, title: title, year: year}
  end

  defp check_for_duplicates(films) do
    duplicate_ids = find_duplicates(films, & &1.id)
    duplicate_films = find_duplicates(films, &film_identity/1)

    case {duplicate_ids, duplicate_films} do
      {[], []} ->
        Mix.shell().info(
          "✓ No duplicate UUIDs found and no duplicate films found. " <>
            "All #{length(films)} films are unique."
        )

      {duplicate_ids, duplicate_films} ->
        report_duplicate_ids(duplicate_ids)
        report_duplicate_films(duplicate_films)

        Mix.raise("Found duplicate entries in films.csv")
    end
  end

  defp find_duplicates(films, key_fun) do
    films
    |> Enum.group_by(key_fun)
    |> Enum.filter(fn {_key, entries} -> length(entries) > 1 end)
  end

  defp film_identity(film) do
    {normalise_title(film.title), film.year}
  end

  defp normalise_title(title) do
    words =
      title
      |> String.normalize(:nfkd)
      |> String.downcase()
      |> String.replace(~r/\p{Mn}/u, "")
      |> then(&Regex.scan(~r/[\p{L}\p{N}]+/u, &1))
      |> List.flatten()

    words
    |> drop_leading_article()
    |> Enum.join()
  end

  defp drop_leading_article([article | words]) when article in ~w(a an the), do: words
  defp drop_leading_article(words), do: words

  defp report_duplicate_ids([]), do: :ok

  defp report_duplicate_ids(duplicates) do
    Mix.shell().error("\n✗ Found #{length(duplicates)} duplicate UUID(s):\n")
    Enum.each(duplicates, &report_duplicate_id/1)
  end

  defp report_duplicate_id({id, dupes}) do
    Mix.shell().error("UUID: #{id} (used #{length(dupes)} times)")
    Enum.each(dupes, fn film -> Mix.shell().error("  - #{film.title} (#{film.year})") end)
    Mix.shell().error("")
  end

  defp report_duplicate_films([]), do: :ok

  defp report_duplicate_films(duplicates) do
    Mix.shell().error("\n✗ Found #{length(duplicates)} duplicate film(s):\n")
    Enum.each(duplicates, &report_duplicate_film/1)
  end

  defp report_duplicate_film({{_normalised_title, year}, dupes}) do
    Mix.shell().error("Film: #{hd(dupes).title} (#{year}) (used #{length(dupes)} times)")

    Enum.each(dupes, fn film ->
      Mix.shell().error("  - #{film.title} [#{film.id}]")
    end)

    Mix.shell().error("")
  end
end
