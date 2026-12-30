defmodule RomToTheCom.SuggestionTest do
  use ExUnit.Case, async: true

  alias RomToTheCom.Suggestion

  test "only the canonical IMDb title URL is stored even with a long sharing query" do
    link = "https://m.imdb.com/title/tt1234567/?ref=" <> String.duplicate("a", 300)

    changeset =
      Suggestion.create_changeset(%Suggestion{}, %{
        imdb_link: link,
        romance_percentage: 40,
        comedy_percentage: 60
      })

    assert changeset.valid?
    assert changeset.changes.imdb_link == "https://www.imdb.com/title/tt1234567/"
  end
end
