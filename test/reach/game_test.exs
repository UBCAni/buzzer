defmodule Reach.GameTest do
  use ExUnit.Case, async: true

  alias Reach.Game

  setup do
    topic = "reach:game:#{System.unique_integer([:positive])}"
    Phoenix.PubSub.subscribe(Reach.PubSub, topic)

    game =
      start_supervised!(
        {Game, name: nil, teams: ["red", "blue"], pubsub: Reach.PubSub, topic: topic}
      )

    {:ok, game: game}
  end

  # Spawns a process standing in for a player's channel.
  defp player do
    spawn(fn ->
      receive do
        :stop -> :ok
      end
    end)
  end

  defp join!(game, team, name, token \\ nil) do
    pid = player()
    assert {:ok, _} = Game.join(game, team, name, token || "#{name}-token", pid)
    pid
  end

  describe "start_link/1" do
    test "starts with the default teams" do
      game = start_supervised!({Game, name: nil}, id: :defaults)
      assert game |> Game.state() |> Map.fetch!(:teams) |> Map.keys() == ["shiani", "tano"]
    end

    test "registers under the module name by default" do
      assert Process.whereis(Game) |> is_pid()
      assert %{version: _} = Game.state()
    end
  end

  describe "state/1" do
    test "describes a fresh game", %{game: game} do
      assert %{id: id} = state = Game.state(game)
      assert is_binary(id)

      assert state == %{
               id: id,
               version: 0,
               status: "closed",
               answering: nil,
               teams: %{
                 "blue" => %{name: "blue", players: [], score: 0, buzzed: false},
                 "red" => %{name: "red", players: [], score: 0, buzzed: false}
               }
             }
    end
  end

  describe "broadcasting" do
    test "publishes each change with an increasing version", %{game: game} do
      {:ok, first} = Game.add_team(game, "green")
      {:ok, second} = Game.change_score(game, "green", 2)

      assert_receive {:game_state, ^first}
      assert_receive {:game_state, ^second}
      assert second.version == first.version + 1
    end

    test "does not publish failed changes", %{game: game} do
      assert {:error, :no_such_team} = Game.change_score(game, "green", 1)
      refute_receive {:game_state, _}
    end

    test "each game has its own id", %{game: game} do
      other = start_supervised!({Game, name: nil}, id: :other)
      assert Game.state(game).id != Game.state(other).id
    end

    test "works without a pubsub server" do
      game = start_supervised!({Game, name: nil, teams: ["red"]}, id: :quiet)
      assert {:ok, %{version: 1}} = Game.open(game)
    end
  end

  describe "teams" do
    test "can be added", %{game: game} do
      assert {:ok, %{teams: %{"green" => %{score: 0}}}} = Game.add_team(game, " green ")
    end

    test "must have a unique, valid name", %{game: game} do
      assert {:error, :team_exists} = Game.add_team(game, "red")
      assert {:error, :invalid_name} = Game.add_team(game, "   ")
      assert {:error, :invalid_name} = Game.add_team(game, String.duplicate("x", 33))
      assert {:error, :invalid_name} = Game.add_team(game, 42)
    end

    test "can be removed along with their players", %{game: game} do
      ann = join!(game, "red", "ann")
      join!(game, "blue", "bob")

      assert {:ok, state} = Game.remove_team(game, "red")
      refute Map.has_key?(state.teams, "red")

      # ann's name is free again and her process no longer counts as a player
      assert {:error, :not_joined} = Game.buzz(game, ann)
      assert {:ok, _} = Game.join(game, "blue", "ann", "other", player())
    end

    test "removing the answering team closes the question", %{game: game} do
      ann = join!(game, "red", "ann")
      Game.open(game)
      {:ok, _} = Game.buzz(game, ann)

      assert {:ok, %{status: "closed", answering: nil}} = Game.remove_team(game, "red")
    end

    test "removing another team leaves the answering player alone", %{game: game} do
      ann = join!(game, "red", "ann")
      Game.open(game)
      {:ok, _} = Game.buzz(game, ann)

      assert {:ok, %{status: "answering"}} = Game.remove_team(game, "blue")
    end

    test "cannot remove a team that does not exist", %{game: game} do
      assert {:error, :no_such_team} = Game.remove_team(game, "green")
    end
  end

  describe "join/5" do
    test "adds the player to the team", %{game: game} do
      assert {:ok, state} = Game.join(game, "red", " ann ", "t", player())
      assert state.teams["red"].players == ["ann"]
    end

    test "requires an existing team and a valid name", %{game: game} do
      assert {:error, :no_such_team} = Game.join(game, "green", "ann", "t", player())
      assert {:error, :invalid_name} = Game.join(game, "red", "", "t", player())
      assert {:error, :invalid_name} = Game.join(game, "red", nil, "t", player())
    end

    test "names are unique across teams", %{game: game} do
      join!(game, "red", "ann")
      assert {:error, :name_taken} = Game.join(game, "blue", "ann", "other", player())
      assert {:error, :name_taken} = Game.join(game, "blue", "ann", nil, player())
    end

    test "a process can only be one player", %{game: game} do
      pid = join!(game, "red", "ann")
      assert {:error, :already_joined} = Game.join(game, "red", "bob", "t", pid)
    end

    test "the same token takes over the player from a stale connection", %{game: game} do
      old = join!(game, "red", "ann", "secret")
      new = player()

      assert {:ok, state} = Game.join(game, "blue", "ann", "secret", new)
      assert state.teams["red"].players == []
      assert state.teams["blue"].players == ["ann"]

      # The old connection dying later must not remove the player
      send(old, :stop)
      assert {:ok, _} = Game.open(game)
      assert {:ok, %{answering: %{name: "ann"}}} = Game.buzz(game, new)
      assert {:error, :not_joined} = Game.buzz(game, old)
    end

    test "the same process can rejoin as itself", %{game: game} do
      pid = join!(game, "red", "ann", "secret")
      assert {:ok, state} = Game.join(game, "red", "ann", "secret", pid)
      assert state.teams["red"].players == ["ann"]
    end
  end

  describe "leaving" do
    test "leave/2 removes the player", %{game: game} do
      pid = join!(game, "red", "ann")
      assert {:ok, %{teams: %{"red" => %{players: []}}}} = Game.leave(game, pid)
      assert {:error, :not_joined} = Game.leave(game, pid)
    end

    test "players are removed when their process exits", %{game: game} do
      pid = join!(game, "red", "ann")
      assert_receive {:game_state, %{teams: %{"red" => %{players: ["ann"]}}}}

      send(pid, :stop)

      assert_receive {:game_state, %{teams: %{"red" => %{players: []}}}}
      assert {:ok, _} = Game.join(game, "red", "ann", "new", player())
    end

    test "players are removed even when their process is killed", %{game: game} do
      pid = join!(game, "red", "ann")
      Process.exit(pid, :kill)

      assert_receive {:game_state, %{teams: %{"red" => %{players: []}}}}
    end

    test "kick/2 removes a player by name", %{game: game} do
      pid = join!(game, "red", "ann")

      assert {:ok, %{teams: %{"red" => %{players: []}}}} = Game.kick(game, "ann")
      assert {:error, :not_joined} = Game.buzz(game, pid)
      assert {:error, :no_such_player} = Game.kick(game, "ann")
    end

    test "a kicked player's process exiting is ignored", %{game: game} do
      pid = join!(game, "red", "ann")
      {:ok, %{version: version}} = Game.kick(game, "ann")

      send(pid, :stop)
      # The game is still responsive and nothing else changed
      assert %{version: ^version} = Game.state(game)
    end
  end

  describe "change_score/3" do
    test "adjusts the score", %{game: game} do
      {:ok, _} = Game.change_score(game, "red", 1)
      assert {:ok, %{teams: %{"red" => %{score: -1}}}} = Game.change_score(game, "red", -2)
    end

    test "rejects unknown teams", %{game: game} do
      assert {:error, :no_such_team} = Game.change_score(game, "green", 1)
    end
  end

  describe "buzzing" do
    test "is closed until opened", %{game: game} do
      ann = join!(game, "red", "ann")
      assert {:error, :not_open} = Game.buzz(game, ann)

      assert {:ok, %{status: "open"}} = Game.open(game)

      assert {:ok, state} = Game.buzz(game, ann)
      assert state.status == "answering"
      assert state.answering == %{team: "red", name: "ann"}
      assert state.teams["red"].buzzed
    end

    test "requires a joined player", %{game: game} do
      Game.open(game)
      assert {:error, :not_joined} = Game.buzz(game, player())
    end

    test "closes once someone buzzed", %{game: game} do
      ann = join!(game, "red", "ann")
      bob = join!(game, "blue", "bob")
      Game.open(game)

      assert {:ok, _} = Game.buzz(game, ann)
      assert {:error, :not_open} = Game.buzz(game, bob)
    end

    test "a team can only buzz once per question", %{game: game} do
      ann = join!(game, "red", "ann")
      cat = join!(game, "red", "cat")
      bob = join!(game, "blue", "bob")
      Game.open(game)
      {:ok, _} = Game.buzz(game, ann)

      # Reopening lets the other team buzz, but not the team that answered
      Game.open(game)
      assert {:error, :already_buzzed} = Game.buzz(game, cat)
      assert {:ok, %{answering: %{name: "bob"}}} = Game.buzz(game, bob)
    end

    test "exactly one of many simultaneous buzzes wins", %{game: game} do
      teams = for i <- 1..20, do: "team#{i}"
      Enum.each(teams, &Game.add_team(game, &1))

      players =
        for team <- teams, i <- 1..5 do
          join!(game, team, "#{team}-#{i}")
        end

      Game.open(game)

      results =
        players
        |> Task.async_stream(&Game.buzz(game, &1), max_concurrency: length(players))
        |> Enum.map(fn {:ok, result} -> result end)

      assert [{:ok, winner}] = Enum.filter(results, &match?({:ok, _}, &1))
      assert Enum.count(results, &(&1 == {:error, :not_open})) == length(players) - 1

      state = Game.state(game)
      assert state.answering == winner.answering
      assert [_] = state.teams |> Map.values() |> Enum.filter(& &1.buzzed)
    end

    test "concurrent joins never hand out the same name twice", %{game: game} do
      results =
        1..50
        |> Task.async_stream(fn i ->
          Game.join(game, Enum.random(["red", "blue"]), "ann", "token#{i}", player())
        end)
        |> Enum.map(fn {:ok, result} -> result end)

      assert Enum.count(results, &match?({:ok, _}, &1)) == 1
      assert Enum.count(results, &(&1 == {:error, :name_taken})) == 49

      players =
        game |> Game.state() |> Map.fetch!(:teams) |> Enum.flat_map(fn {_, t} -> t.players end)

      assert players == ["ann"]
    end
  end

  describe "resetting" do
    setup %{game: game} do
      ann = join!(game, "red", "ann")
      Game.change_score(game, "red", 3)
      Game.open(game)
      {:ok, _} = Game.buzz(game, ann)
      {:ok, ann: ann}
    end

    test "reset_question/1 closes buzzing and clears who buzzed", %{game: game, ann: ann} do
      assert {:ok, state} = Game.reset_question(game)
      assert state.status == "closed"
      assert state.answering == nil
      refute state.teams["red"].buzzed
      assert state.teams["red"].score == 3

      Game.open(game)
      assert {:ok, _} = Game.buzz(game, ann)
    end

    test "reset_game/1 also clears scores but keeps players", %{game: game} do
      assert {:ok, state} = Game.reset_game(game)
      assert state.status == "closed"
      assert state.teams["red"] == %{name: "red", players: ["ann"], score: 0, buzzed: false}
    end
  end
end
