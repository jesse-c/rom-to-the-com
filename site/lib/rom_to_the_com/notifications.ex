defmodule RomToTheCom.Notifications do
  @moduledoc false
  require Logger

  def send_message(message) do
    case Task.Supervisor.start_child(RomToTheCom.NotificationTasks, fn -> deliver(message) end) do
      {:ok, _pid} -> :ok
      {:error, _} -> Logger.warning("Pushover notification skipped because workers are busy")
    end
  end

  defp deliver(message) do
    config = Application.fetch_env!(:rom_to_the_com, RomToTheComWeb.Pushover)

    payload = %{
      token: config[:pushover_api_key],
      user: config[:pushover_user_key],
      message: message
    }

    case Req.post("https://api.pushover.net/1/messages.json",
           json: payload,
           retry: false,
           redirect: false,
           receive_timeout: 5000
         ) do
      {:ok, %{status: 200, body: %{"status" => 1}}} ->
        :ok

      {:ok, %{status: status}} ->
        Logger.warning("Pushover rejected notification (HTTP #{status})")

      {:error, _} ->
        Logger.warning("Pushover notification failed")
    end
  end
end
