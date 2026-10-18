defmodule ReachWeb.PageControllerTest do
  # Not async: the test builds a fake frontend in priv/static
  use ReachWeb.ConnCase, async: false

  @index Application.app_dir(:reach, "priv/static/index.html")

  setup do
    original = File.read(@index)

    on_exit(fn ->
      case original do
        {:ok, contents} -> File.write!(@index, contents)
        {:error, _} -> File.rm(@index)
      end
    end)
  end

  test "GET / serves the built frontend", %{conn: conn} do
    File.mkdir_p!(Path.dirname(@index))
    File.write!(@index, "<div id=\"app\"></div>")

    conn = get(conn, "/")

    assert response(conn, 200) == "<div id=\"app\"></div>"
    assert response_content_type(conn, :html)
  end

  test "GET / explains when the frontend is missing", %{conn: conn} do
    File.rm(@index)

    assert get(conn, "/") |> response(503) =~ "mix assets.build"
  end

  test "unknown routes return a JSON 404", %{conn: conn} do
    conn = conn |> put_req_header("accept", "application/json") |> get("/nope")

    assert json_response(conn, 404) == %{"errors" => %{"detail" => "Not Found"}}
  end
end
