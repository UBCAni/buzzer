defmodule ReachWeb.GameChannelTest do
  use ReachWeb.ChannelCase, async: true

  alias Reach.Game
  alias ReachWeb.GameChannel

  defp join_game(context, params \\ %{}) do
    {:ok, reply, socket} =
      context |> game_socket() |> subscribe_and_join(GameChannel, "game:default", params)

    {reply, socket}
  end

  defp join_team!(socket, team, name) do
    ref = push(socket, "join:team", %{"team" => team, "name" => name, "token" => "#{name}-t"})
    assert_reply ref, :ok, %{state: _}
    socket
  end

  describe "joining" do
    test "replies with the current state", context do
      assert {%{state: %{version: 0, teams: %{"red" => _, "blue" => _}}}, _} = join_game(context)
    end

    test "rejects unknown games", context do
      assert {:error, %{reason: "unknown_game"}} =
               context |> game_socket() |> subscribe_and_join(GameChannel, "game:other", %{})
    end

    test "uses the shared game by default" do
      socket = socket(ReachWeb.UserSocket, nil, %{})
      assert {:ok, %{state: state}, _} = subscribe_and_join(socket, GameChannel, "game:default")
      assert state == Game.state()
    end

    test "rejoins the player passed in the params", context do
      params = %{"team" => "red", "name" => "ann", "token" => "t"}
      assert {%{state: state}, _} = join_game(context, params)
      assert state.teams["red"].players == ["ann"]
    end

    test "still joins as a spectator when the player cannot rejoin", context do
      {:ok, _} =
        Game.join(context.game, "red", "ann", "mine", spawn(fn -> Process.sleep(:infinity) end))

      params = %{"team" => "blue", "name" => "ann", "token" => "someone-else"}
      assert {%{state: state, error: :name_taken}, _} = join_game(context, params)
      assert state.teams["red"].players == ["ann"]
    end
  end

  describe "state updates" do
    test "are pushed to every client", context do
      {_, _} = join_game(context)
      {:ok, state} = Game.add_team(context.game, "green")

      assert_push "state", ^state
    end

    test "a crashed channel's player is removed", context do
      {_, socket} = join_game(context)
      join_team!(socket, "red", "ann")
      assert_push "state", %{teams: %{"red" => %{players: ["ann"]}}}

      Process.unlink(socket.channel_pid)
      Process.exit(socket.channel_pid, :kill)

      assert %{teams: %{"red" => %{players: []}}} =
               eventually(fn -> Game.state(context.game) end, &(&1.teams["red"].players == []))
    end

    test "a closed channel's player is removed", context do
      {_, socket} = join_game(context)
      join_team!(socket, "red", "ann")

      Process.unlink(socket.channel_pid)
      ref = leave(socket)
      assert_reply ref, :ok

      assert eventually(fn -> Game.state(context.game) end, &(&1.teams["red"].players == []))
    end
  end

  describe "players" do
    setup context do
      {_, socket} = join_game(context)
      {:ok, socket: socket}
    end

    test "join:team adds the player", %{socket: socket} do
      ref = push(socket, "join:team", %{"team" => "red", "name" => "ann", "token" => "t"})
      assert_reply ref, :ok, %{state: %{teams: %{"red" => %{players: ["ann"]}}}}
    end

    test "join:team reports why it failed", %{socket: socket} do
      ref = push(socket, "join:team", %{"team" => "green", "name" => "ann", "token" => "t"})
      assert_reply ref, :error, %{reason: :no_such_team}
    end

    test "names cannot be claimed twice", context do
      join_team!(context.socket, "red", "ann")
      {_, other} = join_game(context)

      ref = push(other, "join:team", %{"team" => "blue", "name" => "ann", "token" => "x"})
      assert_reply ref, :error, %{reason: :name_taken}
    end

    test "leave removes the player", %{socket: socket} do
      join_team!(socket, "red", "ann")

      ref = push(socket, "leave", %{})
      assert_reply ref, :ok, %{state: %{teams: %{"red" => %{players: []}}}}
    end

    test "kick removes another player", context do
      {_, other} = join_game(context)
      join_team!(other, "blue", "bob")

      ref = push(context.socket, "kick", %{"name" => "bob"})
      assert_reply ref, :ok, %{state: %{teams: %{"blue" => %{players: []}}}}

      ref = push(other, "buzz", %{})
      assert_reply ref, :error, %{reason: :not_joined}
    end
  end

  describe "buzzing" do
    setup context do
      {_, ann} = join_game(context)
      {_, bob} = join_game(context)
      {_, host} = join_game(context)
      join_team!(ann, "red", "ann")
      join_team!(bob, "blue", "bob")
      {:ok, ann: ann, bob: bob, host: host}
    end

    test "is rejected until the host opens it", %{ann: ann, host: host} do
      ref = push(ann, "buzz", %{})
      assert_reply ref, :error, %{reason: :not_open}

      ref = push(host, "open", %{})
      assert_reply ref, :ok, %{state: %{status: "open"}}

      ref = push(ann, "buzz", %{})

      assert_reply ref, :ok, %{
        state: %{status: "answering", answering: %{team: "red", name: "ann"}}
      }
    end

    test "buzzes as the channel's own player, ignoring the payload", %{ann: ann, host: host} do
      assert_reply push(host, "open", %{}), :ok

      ref = push(ann, "buzz", %{"team" => "blue", "name" => "bob"})
      assert_reply ref, :ok, %{state: %{answering: %{team: "red", name: "ann"}}}
    end

    test "only the first buzz wins", %{ann: ann, bob: bob, host: host} do
      ref = push(host, "open", %{})
      assert_reply ref, :ok

      # The two channels race each other; whoever reaches the game first wins
      ann_ref = push(ann, "buzz", %{})
      bob_ref = push(bob, "buzz", %{})

      assert_reply ann_ref, ann_status, ann_reply
      assert_reply bob_ref, bob_status, bob_reply

      assert Enum.sort([ann_status, bob_status]) == [:error, :ok]
      assert %{reason: :not_open} in [ann_reply, bob_reply]
    end

    test "reset:question lets everyone buzz again", %{ann: ann, host: host} do
      assert_reply push(host, "open", %{}), :ok
      ref = push(ann, "buzz", %{})
      assert_reply ref, :ok

      ref = push(host, "reset:question", %{})
      assert_reply ref, :ok, %{state: %{status: "closed", teams: %{"red" => %{buzzed: false}}}}
    end
  end

  describe "hosting" do
    setup context do
      {_, socket} = join_game(context)
      {:ok, socket: socket}
    end

    test "add:team and remove:team", %{socket: socket} do
      ref = push(socket, "add:team", %{"team" => "green"})
      assert_reply ref, :ok, %{state: %{teams: %{"green" => _}}}

      ref = push(socket, "add:team", %{"team" => "green"})
      assert_reply ref, :error, %{reason: :team_exists}

      ref = push(socket, "remove:team", %{"team" => "green"})
      assert_reply ref, :ok, %{state: %{teams: teams}}
      refute Map.has_key?(teams, "green")
    end

    test "change:score adjusts the score", %{socket: socket} do
      ref = push(socket, "change:score", %{"team" => "red", "points" => 2})
      assert_reply ref, :ok, %{state: %{teams: %{"red" => %{score: 2}}}}
    end

    test "change:score on a removed team is an error rather than a crash", %{socket: socket} do
      ref = push(socket, "change:score", %{"team" => "green", "points" => 1})
      assert_reply ref, :error, %{reason: :no_such_team}
    end

    test "change:score requires integer points", %{socket: socket} do
      ref = push(socket, "change:score", %{"team" => "red", "points" => "1"})
      assert_reply ref, :error, %{reason: :bad_request}
    end

    test "reset:game clears the scores", %{socket: socket} do
      push(socket, "change:score", %{"team" => "red", "points" => 2})

      ref = push(socket, "reset:game", %{})
      assert_reply ref, :ok, %{state: %{teams: %{"red" => %{score: 0}}}}
    end

    test "unknown events are rejected", %{socket: socket} do
      ref = push(socket, "freeze", %{"team" => "red", "name" => "ann"})
      assert_reply ref, :error, %{reason: :bad_request}
    end
  end

  # Polls until the condition holds, for effects that happen asynchronously.
  defp eventually(fun, condition, attempts \\ 50) do
    value = fun.()

    cond do
      condition.(value) -> value
      attempts == 0 -> flunk("condition never held, last value: #{inspect(value)}")
      true -> Process.sleep(10) && eventually(fun, condition, attempts - 1)
    end
  end
end
