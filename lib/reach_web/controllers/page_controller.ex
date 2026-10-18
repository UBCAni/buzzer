defmodule ReachWeb.PageController do
  use ReachWeb, :controller

  @doc """
  Serves the single page app built into priv/static.
  """
  def index(conn, _params) do
    path = Application.app_dir(:reach, "priv/static/index.html")

    if File.exists?(path) do
      conn
      |> put_resp_content_type("text/html")
      |> send_file(200, path)
    else
      send_resp(conn, 503, "The frontend has not been built. Run `mix assets.build`.")
    end
  end
end
