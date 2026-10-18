defmodule ReachWeb.GameChannel do
  @moduledoc """
  Passes client requests to `Reach.Game`. Pushes each new game state to the
  client as a `"state"` event.

  Each request gets a reply of `{:ok, %{state: state}}` or
  `{:error, %{reason: reason}}`. Clients see the result of their own request
  without waiting for the broadcast.
  """

  use ReachWeb, :channel

  alias Reach.Game

  @impl true
  def join("game:default", params, socket) do
    # Tests assign their own game. Everyone else uses the default one.
    socket =
      socket
      |> assign(:game, Map.get(socket.assigns, :game, Game))
      |> assign(:topic, Map.get(socket.assigns, :topic, Game.topic()))

    # Subscribe before reading the state so no update is missed. Clients
    # ignore any snapshot older than the one they have.
    :ok = Phoenix.PubSub.subscribe(socket.pubsub_server, socket.assigns.topic)

    # A reconnecting client sends its player details to rejoin.
    case params do
      %{"team" => team, "name" => name, "token" => token} ->
        case Game.join(socket.assigns.game, team, name, token, self()) do
          {:ok, state} ->
            {:ok, %{state: state}, socket}

          {:error, reason} ->
            {:ok, %{state: Game.state(socket.assigns.game), error: reason}, socket}
        end

      _ ->
        {:ok, %{state: Game.state(socket.assigns.game)}, socket}
    end
  end

  def join(_topic, _params, _socket), do: {:error, %{reason: "unknown_game"}}

  @impl true
  def handle_info({:game_state, state}, socket) do
    push(socket, "state", state)
    {:noreply, socket}
  end

  @impl true
  def handle_in("join:team", %{"team" => team, "name" => name, "token" => token}, socket) do
    socket.assigns.game
    |> Game.join(team, name, token, self())
    |> respond(socket)
  end

  def handle_in("leave", _params, socket) do
    socket.assigns.game |> Game.leave(self()) |> respond(socket)
  end

  def handle_in("buzz", _params, socket) do
    socket.assigns.game |> Game.buzz(self()) |> respond(socket)
  end

  def handle_in("kick", %{"name" => name}, socket) do
    socket.assigns.game |> Game.kick(name) |> respond(socket)
  end

  def handle_in("add:team", %{"team" => team}, socket) do
    socket.assigns.game |> Game.add_team(team) |> respond(socket)
  end

  def handle_in("remove:team", %{"team" => team}, socket) do
    socket.assigns.game |> Game.remove_team(team) |> respond(socket)
  end

  def handle_in("change:score", %{"team" => team, "points" => points}, socket)
      when is_integer(points) do
    socket.assigns.game |> Game.change_score(team, points) |> respond(socket)
  end

  def handle_in("open", _params, socket) do
    socket.assigns.game |> Game.open() |> respond(socket)
  end

  def handle_in("reset:question", _params, socket) do
    socket.assigns.game |> Game.reset_question() |> respond(socket)
  end

  def handle_in("reset:game", _params, socket) do
    socket.assigns.game |> Game.reset_game() |> respond(socket)
  end

  def handle_in(_event, _params, socket) do
    {:reply, {:error, %{reason: :bad_request}}, socket}
  end

  defp respond({:ok, state}, socket), do: {:reply, {:ok, %{state: state}}, socket}
  defp respond({:error, reason}, socket), do: {:reply, {:error, %{reason: reason}}, socket}
end
