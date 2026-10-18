defmodule ReachWeb.UserSocketTest do
  use ReachWeb.ChannelCase, async: true

  test "anyone can connect anonymously" do
    assert {:ok, socket} = connect(ReachWeb.UserSocket, %{})
    assert ReachWeb.UserSocket.id(socket) == nil
  end
end
