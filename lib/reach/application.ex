defmodule Reach.Application do
  @moduledoc false

  use Application

  # See https://hexdocs.pm/elixir/Application.html
  # for more information on OTP Applications
  @impl true
  def start(_type, _args) do
    children = [
      {Phoenix.PubSub, name: Reach.PubSub},
      {Reach.Game, pubsub: Reach.PubSub},
      # Start the endpoint last so the game exists before clients connect
      ReachWeb.Endpoint
    ]

    # See https://hexdocs.pm/elixir/Supervisor.html
    # for other strategies and supported options
    opts = [strategy: :one_for_one, name: Reach.Supervisor]
    Supervisor.start_link(children, opts)
  end

  # Tell Phoenix to update the endpoint configuration
  # whenever the application is updated.
  @impl true
  def config_change(changed, _new, removed) do
    ReachWeb.Endpoint.config_change(changed, removed)
    :ok
  end
end
