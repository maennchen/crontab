# SPDX-FileCopyrightText: 2026 Jonatan Männchen
#
# SPDX-License-Identifier: MIT

defmodule Crontab.CronExpression.ParseError do
  @moduledoc """
  Error for a cron expression that `Crontab.CronExpression.Parser` can't parse.

  `anno` is a `t::erl_anno.anno/0` that marks the part of `expression` that
  caused the error:

  * `:erl_anno.location/1` gives the location of the first character.
  * `:erl_anno.end_location/1` gives the location after the last character.
  * `:erl_anno.text/1` gives the characters in between.

  Columns start at 1 and count Unicode code points. An error at the end of
  the expression has empty text.

  `message` holds the error message without the location.
  `Exception.message/1` adds the location in front. `Exception.blame/3` adds
  a `snippet` that shows the expression and marks the failing part.
  """

  @type t :: %__MODULE__{
          message: String.t(),
          expression: String.t(),
          anno: :erl_anno.anno(),
          snippet: String.t() | nil
        }

  defexception [:message, :expression, :anno, snippet: nil]

  @doc """
  Creates the error from these options:

  * `:message` - the error message.
  * `:expression` - the expression that failed to parse.
  * `:location` - the `{line, column}` of the first character of the
    failing part.
  * `:end_location` - the `{line, column}` after the last character of the
    failing part. Defaults to `:location`.

  The text of the failing part comes from `:expression`.

  ## Examples

      iex> error =
      ...>   Crontab.CronExpression.ParseError.exception(
      ...>     message: "24 is out of range for the hour field (0-23).",
      ...>     expression: "* 24 * * *",
      ...>     location: {1, 3},
      ...>     end_location: {1, 5}
      ...>   )
      ...>
      ...> :erl_anno.text(error.anno)
      ~c"24"
      iex> :erl_anno.end_location(error.anno)
      {1, 5}

  """
  @impl Exception
  def exception(opts) do
    message = Keyword.fetch!(opts, :message)
    expression = Keyword.fetch!(opts, :expression)
    location = Keyword.fetch!(opts, :location)
    end_location = Keyword.get(opts, :end_location, location)

    text =
      case :unicode.characters_to_list(expression) do
        chars when is_list(chars) -> slice(chars, {1, 1}, location, end_location)
        {:error, _valid, _rest} -> []
        {:incomplete, _valid, _rest} -> []
      end

    %__MODULE__{
      message: message,
      expression: expression,
      anno: :erl_anno.set_text(text, :erl_anno.new(location))
    }
  end

  @doc """
  Returns the message with the location in front, and the snippet if
  `blame/2` added one.

  ## Examples

      iex> error =
      ...>   Crontab.CronExpression.ParseError.exception(
      ...>     message: "24 is out of range for the hour field (0-23).",
      ...>     expression: "* 24 * * *",
      ...>     location: {1, 3},
      ...>     end_location: {1, 5}
      ...>   )
      ...>
      ...> Exception.message(error)
      "1:3: 24 is out of range for the hour field (0-23)."

  """
  @impl Exception
  def message(%__MODULE__{message: message, anno: anno, snippet: snippet}) do
    {line, column} = :erl_anno.location(anno)

    case snippet do
      nil -> "#{line}:#{column}: #{message}"
      snippet -> "#{line}:#{column}: #{message}\n#{snippet}"
    end
  end

  @doc ~S'''
  Adds a snippet that shows the line of the expression with the error and
  marks the failing part with `^`.

  An expression that is not valid UTF-8 gets no snippet.

  ## Examples

      iex> error =
      ...>   Crontab.CronExpression.ParseError.exception(
      ...>     message: "24 is out of range for the hour field (0-23).",
      ...>     expression: "* 24 * * *",
      ...>     location: {1, 3},
      ...>     end_location: {1, 5}
      ...>   )
      ...>
      ...> {error, []} = Exception.blame(:error, error, [])
      ...> Exception.message(error)
      """
      1:3: 24 is out of range for the hour field (0-23).
          * 24 * * *
            ^^\
      """

  '''
  @impl Exception
  def blame(%__MODULE__{expression: expression, anno: anno} = error, stacktrace) do
    if String.valid?(expression) do
      {%{error | snippet: snippet(expression, anno)}, stacktrace}
    else
      {error, stacktrace}
    end
  end

  @spec snippet(String.t(), :erl_anno.anno()) :: String.t()
  defp snippet(expression, anno) do
    {line, column} = :erl_anno.location(anno)
    {end_line, end_column} = :erl_anno.end_location(anno)

    source_line =
      expression
      |> String.split("\n")
      |> Enum.at(line - 1)
      |> String.to_charlist()

    width =
      if end_line == line do
        max(end_column - column, 1)
      else
        max(length(source_line) - column + 1, 1)
      end

    indent =
      source_line
      |> Enum.take(column - 1)
      |> Enum.map(&indent_char/1)

    "    #{source_line}\n    #{indent}#{String.duplicate("^", width)}"
  end

  @spec indent_char(char) :: char
  defp indent_char(?\t), do: ?\t
  defp indent_char(_char), do: ?\s

  @spec slice(charlist, :erl_anno.location(), :erl_anno.location(), :erl_anno.location()) ::
          charlist
  defp slice([], _current, _location, _end_location), do: []
  defp slice(_chars, current, _location, end_location) when current >= end_location, do: []

  defp slice([char | rest], current, location, end_location) when current < location,
    do: slice(rest, advance(char, current), location, end_location)

  defp slice([char | rest], current, location, end_location),
    do: [char | slice(rest, advance(char, current), location, end_location)]

  @spec advance(char, :erl_anno.location()) :: :erl_anno.location()
  defp advance(?\n, {line, _column}), do: {line + 1, 1}
  defp advance(_char, {line, column}), do: {line, column + 1}
end
