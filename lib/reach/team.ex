defmodule Reach.Team do
  @moduledoc """
  A team taking part in a game.
  """

  @type t :: %__MODULE__{
          players: MapSet.t(String.t()),
          name: String.t(),
          score: integer,
          buzzed: boolean
        }

  @enforce_keys [:players, :name, :score, :buzzed]
  defstruct [:players, :name, :score, :buzzed]

  @doc """
  Instantiates a new Team with default values.
  """
  @spec new(String.t()) :: t
  def new(name) do
    %__MODULE__{players: MapSet.new(), name: name, score: 0, buzzed: false}
  end

  @doc """
  Adds a new player to a team.
  """
  @spec add(t, String.t()) :: t
  def add(team, player) do
    %{team | players: MapSet.put(team.players, player)}
  end

  @doc """
  Removes a player from a team.
  """
  @spec remove(t, String.t()) :: t
  def remove(team, player) do
    %{team | players: MapSet.delete(team.players, player)}
  end

  @doc """
  Returns whether the player is on the team.
  """
  @spec member?(t, String.t()) :: boolean
  def member?(team, player) do
    MapSet.member?(team.players, player)
  end

  @doc """
  Changes the score of the team by delta.
  """
  @spec modify_score(t, integer) :: t
  def modify_score(team, delta) do
    %{team | score: team.score + delta}
  end

  @doc """
  Returns a JSON-friendly representation of the team.
  """
  @spec view(t) :: map
  def view(team) do
    %{
      name: team.name,
      players: team.players |> MapSet.to_list() |> Enum.sort(),
      score: team.score,
      buzzed: team.buzzed
    }
  end
end
