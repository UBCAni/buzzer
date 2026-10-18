defmodule Reach.Game do
  @moduledoc """
  The state of a buzzer game.

  All requests go through this process, so they are handled one at a time.
  The game rules are checked here.

  Each player is tied to the process that joined them, usually a channel. The
  game monitors that process and removes the player when it exits. This also
  works when the channel is killed and never runs `terminate/2`.

  After each successful change, the new state is broadcast as
  `{:game_state, view}` on the configured PubSub topic. Each view has a
  `version` that goes up with every change. Clients use it to discard stale
  snapshots. Each view also has an `id`. It changes when the game restarts,
  because versions start over from zero.
  """

  use GenServer

  alias Reach.Team

  @default_teams ["shiani", "tano"]
  @max_name_length 32

  @type phase :: :closed | :open | {:answering, String.t(), String.t()}
  @type view :: %{
          id: String.t(),
          version: non_neg_integer,
          status: String.t(),
          answering: nil | %{team: String.t(), name: String.t()},
          teams: %{optional(String.t()) => map}
        }
  @type error ::
          :invalid_name
          | :team_exists
          | :no_such_team
          | :no_such_player
          | :name_taken
          | :already_joined
          | :not_joined
          | :not_open
          | :already_buzzed

  defstruct id: nil,
            teams: %{},
            phase: :closed,
            version: 0,
            players: %{},
            pids: %{},
            pubsub: nil,
            topic: nil

  ## Client API

  @doc """
  Starts a game.

  ## Options

    * `:name` - registered name, defaults to `#{inspect(__MODULE__)}`
    * `:teams` - names of the teams to start with
    * `:pubsub` - PubSub server to broadcast state changes on, or `nil`
    * `:topic` - topic to broadcast on, defaults to `topic/0`
  """
  def start_link(opts \\ []) do
    {name, opts} = Keyword.pop(opts, :name, __MODULE__)
    GenServer.start_link(__MODULE__, opts, name: name)
  end

  @doc """
  The default topic that state changes are broadcast on.
  """
  @spec topic() :: String.t()
  def topic, do: "reach:game"

  @doc """
  Gets the current game state.
  """
  @spec state(GenServer.server()) :: view
  def state(server \\ __MODULE__), do: GenServer.call(server, :state)

  @doc """
  Adds a new team to the game.
  """
  @spec add_team(GenServer.server(), String.t()) :: {:ok, view} | {:error, error}
  def add_team(server \\ __MODULE__, name), do: GenServer.call(server, {:add_team, name})

  @doc """
  Removes a team, and its players, from the game.
  """
  @spec remove_team(GenServer.server(), String.t()) :: {:ok, view} | {:error, error}
  def remove_team(server \\ __MODULE__, name), do: GenServer.call(server, {:remove_team, name})

  @doc """
  Joins `pid` to a team as the player `name`.

  Names are unique across the game. A taken name can only be joined with the
  `token` it was first joined with. The player then moves to `pid`. This lets
  a client reconnect before the server notices that its old connection died.
  """
  @spec join(GenServer.server(), String.t(), String.t(), String.t(), pid) ::
          {:ok, view} | {:error, error}
  def join(server \\ __MODULE__, team, name, token, pid \\ self()) do
    GenServer.call(server, {:join, team, name, token, pid})
  end

  @doc """
  Removes the player joined by `pid`, if any.
  """
  @spec leave(GenServer.server(), pid) :: {:ok, view} | {:error, error}
  def leave(server \\ __MODULE__, pid \\ self()), do: GenServer.call(server, {:leave, pid})

  @doc """
  Removes a player from the game.
  """
  @spec kick(GenServer.server(), String.t()) :: {:ok, view} | {:error, error}
  def kick(server \\ __MODULE__, name), do: GenServer.call(server, {:kick, name})

  @doc """
  Adjusts the score of a team by `delta`.
  """
  @spec change_score(GenServer.server(), String.t(), integer) :: {:ok, view} | {:error, error}
  def change_score(server \\ __MODULE__, team, delta) when is_integer(delta) do
    GenServer.call(server, {:change_score, team, delta})
  end

  @doc """
  Opens buzzing to every team that has not yet buzzed on this question.
  """
  @spec open(GenServer.server()) :: {:ok, view}
  def open(server \\ __MODULE__), do: GenServer.call(server, :open)

  @doc """
  Buzzes in for the player joined by `pid`.

  Only works while buzzing is open. The first player to buzz closes it until
  `open/1` is called again.
  """
  @spec buzz(GenServer.server(), pid) :: {:ok, view} | {:error, error}
  def buzz(server \\ __MODULE__, pid \\ self()), do: GenServer.call(server, {:buzz, pid})

  @doc """
  Closes buzzing and allows every team to buzz on the next question.
  """
  @spec reset_question(GenServer.server()) :: {:ok, view}
  def reset_question(server \\ __MODULE__), do: GenServer.call(server, :reset_question)

  @doc """
  Resets every score and the current question.
  """
  @spec reset_game(GenServer.server()) :: {:ok, view}
  def reset_game(server \\ __MODULE__), do: GenServer.call(server, :reset_game)

  ## Server callbacks

  @impl true
  def init(opts) do
    teams = Map.new(Keyword.get(opts, :teams, @default_teams), &{&1, Team.new(&1)})

    {:ok,
     %__MODULE__{
       id: 9 |> :crypto.strong_rand_bytes() |> Base.url_encode64(),
       teams: teams,
       pubsub: Keyword.get(opts, :pubsub),
       topic: Keyword.get(opts, :topic, topic())
     }}
  end

  @impl true
  def handle_call(:state, _from, game), do: {:reply, view(game), game}

  def handle_call({:add_team, name}, _from, game) do
    with {:ok, name} <- validate_name(name),
         :ok <- ensure_absent(game.teams, name, :team_exists) do
      game
      |> put_in([Access.key!(:teams), name], Team.new(name))
      |> commit()
    else
      error -> {:reply, error, game}
    end
  end

  def handle_call({:remove_team, name}, _from, game) do
    with {:ok, _team} <- fetch_team(game, name) do
      game =
        game.players
        |> Enum.filter(fn {_, player} -> player.team == name end)
        |> Enum.reduce(game, fn {player, _}, game -> drop_player(game, player) end)

      phase =
        case game.phase do
          {:answering, ^name, _} -> :closed
          phase -> phase
        end

      commit(%{game | teams: Map.delete(game.teams, name), phase: phase})
    else
      error -> {:reply, error, game}
    end
  end

  def handle_call({:join, team, name, token, pid}, _from, game) do
    with {:ok, name} <- validate_name(name),
         {:ok, _team} <- fetch_team(game, team),
         :ok <- ensure_not_joined(game, pid, name),
         {:ok, game} <- claim_name(game, name, token) do
      ref = Process.monitor(pid)

      game
      |> put_in([Access.key!(:players), name], %{team: team, pid: pid, ref: ref, token: token})
      |> put_in([Access.key!(:pids), pid], name)
      |> update_in([Access.key!(:teams), team], &Team.add(&1, name))
      |> commit()
    else
      error -> {:reply, error, game}
    end
  end

  def handle_call({:leave, pid}, _from, game) do
    case Map.fetch(game.pids, pid) do
      {:ok, name} -> game |> drop_player(name) |> commit()
      :error -> {:reply, {:error, :not_joined}, game}
    end
  end

  def handle_call({:kick, name}, _from, game) do
    if Map.has_key?(game.players, name) do
      game |> drop_player(name) |> commit()
    else
      {:reply, {:error, :no_such_player}, game}
    end
  end

  def handle_call({:change_score, team, delta}, _from, game) do
    with {:ok, _team} <- fetch_team(game, team) do
      game
      |> update_in([Access.key!(:teams), team], &Team.modify_score(&1, delta))
      |> commit()
    else
      error -> {:reply, error, game}
    end
  end

  def handle_call(:open, _from, game), do: commit(%{game | phase: :open})

  def handle_call({:buzz, pid}, _from, game) do
    with {:ok, name} <- fetch_pid(game, pid),
         :ok <- ensure_open(game),
         %{team: team} = game.players[name],
         :ok <- ensure_not_buzzed(game.teams[team]) do
      game
      |> put_in([Access.key!(:teams), team, Access.key!(:buzzed)], true)
      |> Map.put(:phase, {:answering, team, name})
      |> commit()
    else
      error -> {:reply, error, game}
    end
  end

  def handle_call(:reset_question, _from, game) do
    game |> reset_question_state() |> commit()
  end

  def handle_call(:reset_game, _from, game) do
    teams = Map.new(game.teams, fn {name, team} -> {name, %{team | score: 0}} end)

    %{game | teams: teams}
    |> reset_question_state()
    |> commit()
  end

  @impl true
  def handle_info({:DOWN, _ref, :process, pid, _reason}, game) do
    case Map.fetch(game.pids, pid) do
      {:ok, name} ->
        {_view, game} = game |> drop_player(name) |> publish()
        {:noreply, game}

      :error ->
        {:noreply, game}
    end
  end

  ## Helpers

  # Publishes a change and replies to the caller with the new state.
  defp commit(game) do
    {view, game} = publish(game)
    {:reply, {:ok, view}, game}
  end

  defp publish(game) do
    game = %{game | version: game.version + 1}
    view = view(game)

    if game.pubsub do
      Phoenix.PubSub.broadcast(game.pubsub, game.topic, {:game_state, view})
    end

    {view, game}
  end

  defp view(game) do
    {status, answering} =
      case game.phase do
        :closed -> {"closed", nil}
        :open -> {"open", nil}
        {:answering, team, name} -> {"answering", %{team: team, name: name}}
      end

    %{
      id: game.id,
      version: game.version,
      status: status,
      answering: answering,
      teams: Map.new(game.teams, fn {name, team} -> {name, Team.view(team)} end)
    }
  end

  defp reset_question_state(game) do
    teams = Map.new(game.teams, fn {name, team} -> {name, %{team | buzzed: false}} end)
    %{game | teams: teams, phase: :closed}
  end

  defp drop_player(game, name) do
    {%{team: team, pid: pid, ref: ref}, players} = Map.pop!(game.players, name)
    Process.demonitor(ref, [:flush])

    teams =
      case game.teams do
        %{^team => _} -> Map.update!(game.teams, team, &Team.remove(&1, name))
        teams -> teams
      end

    %{game | players: players, pids: Map.delete(game.pids, pid), teams: teams}
  end

  defp claim_name(game, name, token) do
    case game.players do
      %{^name => %{token: ^token}} when is_binary(token) -> {:ok, drop_player(game, name)}
      %{^name => _} -> {:error, :name_taken}
      _ -> {:ok, game}
    end
  end

  defp validate_name(name) when is_binary(name) do
    name = String.trim(name)

    if name != "" and String.length(name) <= @max_name_length do
      {:ok, name}
    else
      {:error, :invalid_name}
    end
  end

  defp validate_name(_), do: {:error, :invalid_name}

  defp fetch_team(game, name) do
    case Map.fetch(game.teams, name) do
      {:ok, team} -> {:ok, team}
      :error -> {:error, :no_such_team}
    end
  end

  defp fetch_pid(game, pid) do
    case Map.fetch(game.pids, pid) do
      {:ok, name} -> {:ok, name}
      :error -> {:error, :not_joined}
    end
  end

  defp ensure_absent(map, key, error) do
    if Map.has_key?(map, key), do: {:error, error}, else: :ok
  end

  # A process may only hold one player, unless it is re-claiming that same player.
  defp ensure_not_joined(game, pid, name) do
    case Map.fetch(game.pids, pid) do
      {:ok, ^name} -> :ok
      {:ok, _other} -> {:error, :already_joined}
      :error -> :ok
    end
  end

  defp ensure_open(%{phase: :open}), do: :ok
  defp ensure_open(_game), do: {:error, :not_open}

  defp ensure_not_buzzed(%Team{buzzed: false}), do: :ok
  defp ensure_not_buzzed(_team), do: {:error, :already_buzzed}
end
