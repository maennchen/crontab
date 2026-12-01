# SPDX-FileCopyrightText: 2026 Jonatan Männchen
#
# SPDX-License-Identifier: MIT

defmodule Crontab.CronExpression.ParseErrorTest do
  use ExUnit.Case, async: true

  alias Crontab.CronExpression.ParseError

  doctest ParseError

  test "end location defaults to the location" do
    error = ParseError.exception(message: "Unexpected end of expression.", expression: "*/", location: {1, 3})

    assert :erl_anno.text(error.anno) == []
    assert :erl_anno.end_location(error.anno) == {1, 3}
  end

  test "text can span a newline" do
    error =
      ParseError.exception(
        message: ~s(Unexpected character "\\n".),
        expression: "*\n*",
        location: {1, 2},
        end_location: {2, 1}
      )

    assert :erl_anno.text(error.anno) == ~c"\n"
    assert :erl_anno.end_location(error.anno) == {2, 1}
  end

  test "text is empty for an expression that is not valid UTF-8" do
    error =
      ParseError.exception(
        message: "The expression is not valid UTF-8.",
        expression: <<"* ", 0xFF>>,
        location: {1, 3}
      )

    assert :erl_anno.text(error.anno) == []
  end

  test "can be raised with options" do
    assert_raise ParseError, ~s(1:1: Unexpected "/".), fn ->
      raise ParseError, message: ~s(Unexpected "/".), expression: "//", location: {1, 1}, end_location: {1, 2}
    end
  end

  describe "blame/2" do
    test "keeps tabs so the marker lines up" do
      error = blamed("*\t24 * * *", {1, 3}, {1, 5})
      assert error.snippet == "    *\t24 * * *\n     \t^^"
    end

    test "marks one character at the end of the expression" do
      error = blamed("*/", {1, 3}, {1, 3})
      assert error.snippet == "    */\n      ^"
    end

    test "marks to the end of the line when the failing part spans a newline" do
      error = blamed("*\n*", {1, 2}, {2, 1})
      assert error.snippet == "    *\n     ^"
    end

    test "adds no snippet for an expression that is not valid UTF-8" do
      error = blamed(<<"* ", 0xFF>>, {1, 3}, {1, 3})
      assert error.snippet == nil
      assert Exception.message(error) == "1:3: Error."
    end
  end

  defp blamed(expression, location, end_location) do
    error =
      ParseError.exception(
        message: "Error.",
        expression: expression,
        location: location,
        end_location: end_location
      )

    {error, []} = Exception.blame(:error, error, [])
    error
  end
end
