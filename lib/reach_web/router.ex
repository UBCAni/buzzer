defmodule ReachWeb.Router do
  use ReachWeb, :router

  pipeline :browser do
    plug :accepts, ["html"]
    plug :put_secure_browser_headers
  end

  scope "/", ReachWeb do
    pipe_through :browser

    get "/", PageController, :index
  end
end
