defmodule RomToTheCom.SentryClient do
  @moduledoc false
  @behaviour Sentry.HTTPClient

  @impl true
  def child_spec do
    Supervisor.child_spec({Finch, name: __MODULE__}, id: __MODULE__)
  end

  @impl true
  def post(url, headers, body) do
    request = Finch.build(:post, url, headers, body)

    case Finch.request(request, __MODULE__) do
      {:ok, response} -> {:ok, response.status, response.headers, response.body}
      {:error, reason} -> {:error, reason}
    end
  end
end
