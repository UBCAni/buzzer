defmodule ReachWeb.ChannelCase do
  @moduledoc """
  This module defines the test case to be used by
  channel tests.

  Each test gets its own `Reach.Game` broadcasting on its own topic, so
  channel tests can run concurrently without sharing state.
  """

  use ExUnit.CaseTemplate

  using do
    quote do
      # Import conveniences for testing with channels
      import Phoenix.ChannelTest
      import ReachWeb.ChannelCase

      # The default endpoint for testing
      @endpoint ReachWeb.Endpoint
    end
  end

  setup tags do
    topic = "reach:game:#{System.unique_integer([:positive])}"
    teams = Map.get(tags, :teams, ["red", "blue"])

    game =
      ExUnit.Callbacks.start_supervised!(
        {Reach.Game, name: nil, teams: teams, pubsub: Reach.PubSub, topic: topic}
      )

    {:ok, game: game, topic: topic}
  end

  @doc """
  Builds a socket bound to the test's game.
  """
  defmacro game_socket(context) do
    quote do
      Phoenix.ChannelTest.socket(ReachWeb.UserSocket, nil, %{
        game: unquote(context).game,
        topic: unquote(context).topic
      })
    end
  end
end
