# SPDX-FileCopyrightText: 2016 JOSHMARTIN GmbH
# SPDX-FileCopyrightText: 2016 Jonatan Männchen
# SPDX-FileCopyrightText: 2016 SK & T AG
# SPDX-FileCopyrightText: 2019 Alex Marandon
# SPDX-FileCopyrightText: 2019 techgaun
# SPDX-FileCopyrightText: 2020 pnezis
# SPDX-FileCopyrightText: 2021 Kian Meng Ang
# SPDX-FileCopyrightText: 2022 Thomas Timmer
# SPDX-FileCopyrightText: 2024 shaolang
# SPDX-FileCopyrightText: 2025 Sergei Maximov
# SPDX-FileCopyrightText: 2026 Jonáš Trantina
#
# SPDX-License-Identifier: MIT

defmodule Crontab.CronExpression.Parser do
  @moduledoc """
  Parse string like `* * * * * *` to a `%Crontab.CronExpression{}`.

  An expression can be at most 4096 bytes long. The limit keeps the time
  to parse an expression from untrusted input small. To change the limit,
  set `:max_expression_length` in the configuration of the `:crontab`
  application. The configuration applies at compile time:

      config :crontab, max_expression_length: 8192
  """

  alias Crontab.CronExpression
  alias Crontab.CronExpression.ParseError

  @type result :: {:ok, CronExpression.t()} | {:error, ParseError.t()}

  @max_expression_length Application.compile_env(:crontab, :max_expression_length, 4096)

  @typep span :: {:erl_anno.anno(), :erl_anno.anno()}
  @typep error :: {:error, span, String.t()}

  @specials %{
    "reboot" => %CronExpression{reboot: true},
    "yearly" => %CronExpression{minute: [0], hour: [0], day: [1], month: [1]},
    "annually" => %CronExpression{minute: [0], hour: [0], day: [1], month: [1]},
    "monthly" => %CronExpression{minute: [0], hour: [0], day: [1]},
    "weekly" => %CronExpression{minute: [0], hour: [0], weekday: [0]},
    "daily" => %CronExpression{minute: [0], hour: [0]},
    "midnight" => %CronExpression{minute: [0], hour: [0]},
    "hourly" => %CronExpression{minute: [0]},
    "minutely" => %CronExpression{},
    "secondly" => %CronExpression{extended: true}
  }

  @intervals [:minute, :hour, :day, :month, :weekday, :year]
  @extended_intervals [:second | @intervals]

  @bounds %{
    second: 0..59,
    minute: 0..59,
    hour: 0..23,
    day: 1..31,
    month: 1..12,
    weekday: 0..7
  }

  @year_step_end 3000
  @day_offset_values 1..30
  @nth_weekday_values 1..5

  @weekday_names %{
    "MON" => 1,
    "TUE" => 2,
    "WED" => 3,
    "THU" => 4,
    "FRI" => 5,
    "SAT" => 6,
    "SUN" => 7
  }

  @month_names %{
    "JAN" => 1,
    "FEB" => 2,
    "MAR" => 3,
    "APR" => 4,
    "MAY" => 5,
    "JUN" => 6,
    "JUL" => 7,
    "AUG" => 8,
    "SEP" => 9,
    "OCT" => 10,
    "NOV" => 11,
    "DEC" => 12
  }

  @value_nodes [:word, :last, :last_weekday, :nearest_weekday, :last_of, :nth]

  @doc """
  Parse string like `* * * * * *` to a `%CronExpression{}`.

  ## Examples

      iex> Crontab.CronExpression.Parser.parse("* * * * *")
      {:ok,
       %Crontab.CronExpression{
         day: [:*],
         hour: [:*],
         minute: [:*],
         month: [:*],
         weekday: [:*],
         year: [:*],
         on_ambiguity: []
       }}

      iex> Crontab.CronExpression.Parser.parse("* * * * *", true)
      {:ok,
       %Crontab.CronExpression{
         extended: true,
         day: [:*],
         hour: [:*],
         minute: [:*],
         month: [:*],
         weekday: [:*],
         year: [:*],
         second: [:*],
         on_ambiguity: []
       }}

      iex> {:error, error} = Crontab.CronExpression.Parser.parse("* 24 * * *")
      ...> error.message
      "24 is out of range for the hour field (0-23)."
      iex> :erl_anno.column(error.anno)
      3

  """
  @spec parse(binary, boolean, [CronExpression.ambiguity_opt()]) :: result
  def parse(cron_expression, extended \\ false, ambiguity_opts \\ []) do
    base = %CronExpression{extended: extended, on_ambiguity: ambiguity_opts}

    with_result =
      with :ok <- check_length(cron_expression),
           {:ok, chars} <- to_chars(cron_expression),
           {:ok, tokens} <- tokenize(chars),
           {:ok, tree} <- parse_tokens(tokens) do
        build(tree, chars, base)
      end

    case with_result do
      {:ok, %CronExpression{} = result} ->
        {:ok, result}

      {:error, {anno, end_anno}, message} ->
        {:error,
         ParseError.exception(
           message: message,
           expression: cron_expression,
           location: :erl_anno.location(anno),
           end_location: :erl_anno.location(end_anno)
         )}
    end
  end

  @doc """
  Parse string like `* * * * * *` to a `%CronExpression{}`.

  ## Examples

      iex> Crontab.CronExpression.Parser.parse!("* * * * *")
      %Crontab.CronExpression{
        day: [:*],
        hour: [:*],
        minute: [:*],
        month: [:*],
        weekday: [:*],
        year: [:*],
        on_ambiguity: []
      }

      iex> Crontab.CronExpression.Parser.parse!("* * * * *", true)
      %Crontab.CronExpression{
        extended: true,
        day: [:*],
        hour: [:*],
        minute: [:*],
        month: [:*],
        weekday: [:*],
        year: [:*],
        second: [:*],
        on_ambiguity: []
      }

      iex> Crontab.CronExpression.Parser.parse!("fooo")
      ** (Crontab.CronExpression.ParseError) 1:1: fooo is not valid in the minute field.

  """
  @spec parse!(binary, boolean, [CronExpression.ambiguity_opt()]) :: CronExpression.t()
  def parse!(cron_expression, extended \\ false, ambiguity_opts \\ []) do
    case parse(cron_expression, extended, ambiguity_opts) do
      {:ok, result} -> result
      {:error, %ParseError{} = error} -> raise error
    end
  end

  @spec check_length(binary) :: :ok | error
  defp check_length(cron_expression) when byte_size(cron_expression) <= @max_expression_length,
    do: :ok

  defp check_length(_cron_expression) do
    start = :erl_anno.new({1, 1})

    {:error, {start, start}, "The expression is longer than #{@max_expression_length} bytes."}
  end

  @spec to_chars(binary) :: {:ok, charlist} | error
  defp to_chars(cron_expression) do
    case :unicode.characters_to_list(cron_expression) do
      chars when is_list(chars) ->
        {:ok, chars}

      {:error, valid, _rest} ->
        invalid_encoding(valid)

      {:incomplete, valid, _rest} ->
        invalid_encoding(valid)
    end
  end

  @spec invalid_encoding(charlist) :: error
  defp invalid_encoding(valid) do
    column = length(valid) + 1
    location = :erl_anno.new({1, column})
    {:error, {location, location}, "The expression is not valid UTF-8."}
  end

  @spec tokenize(charlist) :: {:ok, [tuple]} | error
  defp tokenize(chars) do
    case chars |> Enum.map(&tab_to_space/1) |> :crontab_lexer.string({1, 1}) do
      {:ok, raw_tokens, _end_location} ->
        {:ok, raw_tokens |> Enum.flat_map(&split_word/1) |> trim_separators()}

      {:error, {location, :crontab_lexer, {:illegal, illegal}}, _end_location} ->
        {:error, span(illegal, location), "Unexpected #{inspect(List.to_string(illegal))}."}
    end
  end

  # Leex moves a tab to the next tab stop and misses the stop by one column
  # in some positions. A space is always one column.
  @spec tab_to_space(char) :: char
  defp tab_to_space(?\t), do: ?\s
  defp tab_to_space(char), do: char

  @spec trim_separators([tuple]) :: [tuple]
  defp trim_separators(tokens) do
    tokens
    |> Enum.drop_while(&match?({:sep, _}, &1))
    |> Enum.reverse()
    |> Enum.drop_while(&match?({:sep, _}, &1))
    |> Enum.reverse()
  end

  # Letters lex as one word because leex has no case-insensitive rules.
  # `LW` and a weekday name followed by `L` (such as `FRIL`) hold more than one
  # token.
  @spec split_word(tuple) :: [tuple]
  defp split_word({:word, anno, chars}) do
    {line, column} = location = :erl_anno.location(anno)

    case {chars, String.upcase(List.to_string(chars))} do
      {[_l], "L"} ->
        [{:L, anno}]

      {[_w], "W"} ->
        [{:W, anno}]

      {[l, w], "LW"} ->
        [{:L, anno([l], location)}, {:W, anno([w], {line, column + 1})}]

      {[a, b, c, l], <<name::binary-size(3), "L">>} when is_map_key(@weekday_names, name) ->
        [{:word, anno([a, b, c], location), name}, {:L, anno([l], {line, column + 3})}]

      {_chars, word} ->
        [{:word, anno, word}]
    end
  end

  defp split_word(token), do: [token]

  # Without tokens, yecc has no location for the end of the expression.
  @spec parse_tokens([tuple]) :: {:ok, tuple} | error
  defp parse_tokens([]), do: end_of_expression({1, 1})

  defp parse_tokens(tokens) do
    case :crontab_parser.parse(tokens) do
      {:ok, tree} ->
        {:ok, tree}

      {:error, {location, :crontab_parser, _message}} ->
        case Enum.find(tokens, &(:erl_anno.location(elem(&1, 1)) == location)) do
          nil -> end_of_expression(location)
          token -> unexpected_token(token)
        end
    end
  end

  @spec end_of_expression(:erl_anno.location()) :: error
  defp end_of_expression(location) do
    anno = :erl_anno.new(location)
    {:error, {anno, anno}, "Unexpected end of expression."}
  end

  @spec unexpected_token(tuple) :: error

  defp unexpected_token({:sep, anno}) do
    {:error, {anno, end_anno(anno)}, "Unexpected whitespace."}
  end

  defp unexpected_token(token) do
    anno = elem(token, 1)
    text = :erl_anno.text(anno)
    {:error, {anno, end_anno(anno)}, "Unexpected #{inspect(List.to_string(text))}."}
  end

  @spec build(tuple, charlist, CronExpression.t()) :: {:ok, CronExpression.t()} | error
  defp build({:special, span, name}, chars, base) do
    case Map.fetch(@specials, name) do
      {:ok, cron_expression} -> {:ok, %{cron_expression | on_ambiguity: base.on_ambiguity}}
      :error -> {:error, span, "#{text(chars, span)} is not a known special expression."}
    end
  end

  defp build({:fields, fields}, chars, base) do
    intervals = if base.extended, do: @extended_intervals, else: @intervals
    max_fields = length(intervals)

    if length(fields) > max_fields do
      {:field, {extra_start, _}, _} = Enum.at(fields, max_fields)
      {:field, {_, extra_end}, _} = List.last(fields)

      {:error, {extra_start, extra_end},
       "Too many fields. The expression can have at most #{max_fields} fields."}
    else
      intervals |> Enum.zip(fields) |> fields(chars, base)
    end
  end

  @spec fields([{CronExpression.interval(), tuple}], charlist, CronExpression.t()) ::
          {:ok, CronExpression.t()} | error
  defp fields([], _chars, cron_expression), do: {:ok, cron_expression}

  defp fields([{interval, {:field, _span, items}} | rest], chars, cron_expression) do
    with {:ok, values} <- items(interval, items, chars) do
      fields(rest, chars, Map.put(cron_expression, interval, values))
    end
  end

  @spec items(CronExpression.interval(), [tuple], charlist) ::
          {:ok, [CronExpression.value()]} | error
  defp items(_interval, [], _chars), do: {:ok, []}

  defp items(interval, [item | rest], chars) do
    with {:ok, value} <- item(interval, item, chars),
         {:ok, values} <- items(interval, rest, chars) do
      {:ok, [value | values]}
    end
  end

  @spec item(CronExpression.interval(), tuple, charlist) :: {:ok, CronExpression.value()} | error
  defp item(_interval, {:all, _span}, _chars), do: {:ok, :*}

  defp item(:day, {:range, _span, {:last, _}, {:int, offset_span, offset}}, _chars) do
    if offset in @day_offset_values do
      {:ok, {:offset, offset}}
    else
      {:error, offset_span,
       "#{offset} is out of range for the offset from the last day (#{range_text(@day_offset_values)})."}
    end
  end

  defp item(interval, {:range, span, {:last, _}, _to}, chars) do
    {:error, span, "#{text(chars, span)} is not valid in the #{interval} field."}
  end

  defp item(interval, {:range, _span, from, to}, chars) do
    with {:ok, from} <- scalar(interval, from, :range, chars),
         {:ok, to} <- scalar(interval, to, :range, chars) do
      {:ok, {:-, from, to}}
    end
  end

  defp item(_interval, {:step, _span, _base, {:int, divider_span, 0}}, _chars) do
    {:error, divider_span, "Step 0 is not valid. Use a step of 1 or more."}
  end

  defp item(interval, {:step, _span, base, {:int, _divider_span, divider}}, chars) do
    with {:ok, base} <- step_base(interval, base, chars) do
      {:ok, {:/, base, divider}}
    end
  end

  defp item(interval, value, chars), do: value(interval, value, chars)

  @spec step_base(CronExpression.interval(), tuple, charlist) ::
          {:ok, CronExpression.value()} | error
  defp step_base(_interval, {:all, _span}, _chars), do: {:ok, :*}

  defp step_base(interval, {:range, _span, from, to}, chars) do
    with {:ok, from} <- scalar(interval, from, :step, chars),
         {:ok, to} <- scalar(interval, to, :step, chars) do
      {:ok, {:-, from, to}}
    end
  end

  defp step_base(interval, value, chars) do
    with {:ok, from} <- scalar(interval, value, :step, chars) do
      {:ok, {:-, from, step_end(interval)}}
    end
  end

  @spec value(CronExpression.interval(), tuple, charlist) :: {:ok, CronExpression.value()} | error
  defp value(:day, {:last, _span}, _chars), do: {:ok, :L}
  defp value(:day, {:last_weekday, _span}, _chars), do: {:ok, {:W, :L}}

  defp value(:day, {:nearest_weekday, _span, day}, chars) do
    with {:ok, day} <- scalar(:day, day, :value, chars), do: {:ok, {:W, day}}
  end

  defp value(:weekday, {:last_of, _span, weekday}, chars) do
    with {:ok, weekday} <- scalar(:weekday, weekday, :value, chars), do: {:ok, {:L, weekday}}
  end

  defp value(:weekday, {:nth, _span, weekday, {:int, n_span, n}}, chars) do
    with {:ok, weekday} <- scalar(:weekday, weekday, :value, chars) do
      if n in @nth_weekday_values do
        {:ok, {:"#", weekday, n}}
      else
        {:error, n_span,
         "#{n} is out of range for the weekday occurrence (#{range_text(@nth_weekday_values)})."}
      end
    end
  end

  defp value(interval, value, chars), do: scalar(interval, value, :value, chars)

  @spec scalar(CronExpression.interval(), tuple, :value | :range | :step, charlist) ::
          {:ok, integer} | error
  defp scalar(:year, {:int, _span, number}, _context, _chars), do: {:ok, number}

  defp scalar(interval, {:int, span, number}, _context, _chars) do
    bounds = Map.fetch!(@bounds, interval)

    if number in bounds do
      {:ok, number}
    else
      {:error, span,
       "#{number} is out of range for the #{interval} field (#{range_text(bounds)})."}
    end
  end

  defp scalar(:month, {:word, _span, name}, _context, _chars) when is_map_key(@month_names, name),
    do: {:ok, Map.fetch!(@month_names, name)}

  defp scalar(:weekday, {:word, _span, name}, _context, _chars)
       when is_map_key(@weekday_names, name),
       do: {:ok, Map.fetch!(@weekday_names, name)}

  defp scalar(:month, {:last, _span}, _context, _chars), do: {:ok, 12}
  defp scalar(:weekday, {:last, _span}, _context, _chars), do: {:ok, 7}

  defp scalar(interval, node, context, chars) when elem(node, 0) in @value_nodes do
    span = elem(node, 1)

    {:error, span,
     "#{text(chars, span)} is not valid#{context_text(context)} in the #{interval} field."}
  end

  @spec context_text(:value | :range | :step) :: String.t()
  defp context_text(:value), do: ""
  defp context_text(:range), do: " in a range"
  defp context_text(:step), do: " in a step"

  @spec step_end(CronExpression.interval()) :: integer
  defp step_end(:year), do: @year_step_end
  defp step_end(interval), do: @bounds |> Map.fetch!(interval) |> Enum.max()

  @spec range_text(Range.t()) :: String.t()
  defp range_text(first..last//1), do: "#{first}-#{last}"

  @spec text(charlist, span) :: String.t()
  defp text(chars, {anno, end_anno}) do
    first = :erl_anno.column(anno)
    last = :erl_anno.column(end_anno)

    chars
    |> Enum.slice(first - 1, max(last - first, 0))
    |> List.to_string()
  end

  @spec anno(charlist, :erl_anno.location()) :: :erl_anno.anno()
  defp anno(chars, location), do: :erl_anno.set_text(chars, :erl_anno.new(location))

  @spec span(charlist, :erl_anno.location()) :: span
  defp span(chars, location) do
    anno = anno(chars, location)
    {anno, end_anno(anno)}
  end

  @spec end_anno(:erl_anno.anno()) :: :erl_anno.anno()
  defp end_anno(anno), do: :erl_anno.new(:erl_anno.end_location(anno))
end
