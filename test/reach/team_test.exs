defmodule Reach.TeamTest do
  use ExUnit.Case, async: true

  alias Reach.Team

  test "new/1 starts with no players, no score and not buzzed" do
    assert %Team{name: "red", score: 0, buzzed: false} = team = Team.new("red")
    assert MapSet.size(team.players) == 0
  end

  test "add/2 and remove/2 manage players" do
    team = "red" |> Team.new() |> Team.add("ann") |> Team.add("bob") |> Team.add("ann")

    assert Team.member?(team, "ann")
    assert MapSet.size(team.players) == 2

    team = Team.remove(team, "ann")
    refute Team.member?(team, "ann")
    assert Team.member?(team, "bob")

    assert Team.remove(team, "nobody") == team
  end

  test "modify_score/2 adds the delta, which may be negative" do
    team = "red" |> Team.new() |> Team.modify_score(3) |> Team.modify_score(-5)
    assert team.score == -2
  end

  test "view/1 lists players in a stable order" do
    team = "red" |> Team.new() |> Team.add("cat") |> Team.add("ann") |> Team.add("bob")

    assert Team.view(team) == %{
             name: "red",
             players: ["ann", "bob", "cat"],
             score: 0,
             buzzed: false
           }
  end
end
