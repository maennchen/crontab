# SPDX-FileCopyrightText: 2026 Jonatan Männchen
#
# SPDX-License-Identifier: MIT

defmodule Crontab.PropertyTest do
  use ExUnit.Case, async: true
  use ExUnitProperties

  alias Crontab.CronExpression
  alias Crontab.CronExpression.Composer
  alias Crontab.CronExpression.Describer
  alias Crontab.CronExpression.ParseError
  alias Crontab.CronExpression.Parser
  alias Crontab.DateChecker
  alias Crontab.Scheduler
  alias Crontab.Scheduler.NotFoundError

  @bounds %{
    second: 0..59,
    minute: 0..59,
    hour: 0..23,
    day: 1..31,
    month: 1..12,
    weekday: 0..7,
    year: 2000..2100
  }

  @locales if Code.ensure_loaded?(Localize),
             do: [:en, "en-GB", :da, :de, :es, :fr, :it, :nb, :nl, :pt, :sv],
             else: [:en]

  property "composing and parsing an expression gives the same expression" do
    check all expression <- cron_expression(), max_runs: 500 do
      assert Parser.parse(Composer.compose(expression), expression.extended) == {:ok, expression}
    end
  end

  property "parsing never raises" do
    check all string <- cron_string(), extended <- boolean(), max_runs: 2_000 do
      case Parser.parse(string, extended) do
        {:ok, expression} ->
          assert is_binary(Composer.compose(expression))
          assert is_binary(Describer.describe(expression, locale: :en))
          next = Scheduler.get_next_run_date(expression, ~N[2027-03-01 00:00:00])
          assert match?({:ok, %NaiveDateTime{}}, next) or match?({:error, %NotFoundError{}}, next)

          previous = Scheduler.get_previous_run_date(expression, ~N[2027-03-01 00:00:00])
          assert match?({:ok, %NaiveDateTime{}}, previous) or match?({:error, %NotFoundError{}}, previous)

        {:error, %ParseError{message: message}} ->
          assert is_binary(message)
      end
    end
  end

  property "every expression has a description" do
    check all expression <- cron_expression(),
              locale <- member_of(@locales),
              verbose <- boolean(),
              max_runs: 1_000 do
      description = Describer.describe(expression, locale: locale, verbose: verbose)

      assert is_binary(description)
      assert description != ""
    end
  end

  property "a parse error marks the part of the expression that caused it" do
    check all string <- one_of([cron_string(), string(:printable), binary()]),
              extended <- boolean(),
              max_runs: 2_000 do
      case Parser.parse(string, extended) do
        {:ok, %CronExpression{}} ->
          :ok

        {:error, %ParseError{message: "The expression is longer than 4096 bytes.", anno: anno}} ->
          assert byte_size(string) > 4096
          assert {:erl_anno.location(anno), :erl_anno.text(anno)} == {{1, 1}, []}

        {:error, %ParseError{expression: ^string, anno: anno}} ->
          {1, first} = :erl_anno.location(anno)
          text = :erl_anno.text(anno)

          case :unicode.characters_to_list(string) do
            chars when is_list(chars) ->
              assert first in 1..(length(chars) + 1)
              assert text == Enum.slice(chars, first - 1, length(text))

            {:error, valid, _rest} ->
              assert {first, text} == {length(valid) + 1, []}

            {:incomplete, valid, _rest} ->
              assert {first, text} == {length(valid) + 1, []}
          end
      end
    end
  end

  property "the next run date matches and no earlier date after the start matches" do
    check all expression <- cron_expression(false), date <- minute_date(), max_runs: 300 do
      case Scheduler.get_next_run_date(expression, date) do
        {:ok, next} ->
          assert NaiveDateTime.compare(next, date) != :lt
          assert DateChecker.matches_date?(expression, next)

          if NaiveDateTime.after?(next, date) do
            case Scheduler.get_previous_run_date(expression, NaiveDateTime.add(next, -60)) do
              {:ok, previous} -> assert NaiveDateTime.before?(previous, date)
              {:error, %NotFoundError{}} -> :ok
            end
          end

        {:error, %NotFoundError{}} ->
          :ok
      end
    end
  end

  property "the previous run date matches and no later date before the start matches" do
    check all expression <- cron_expression(false), date <- minute_date(), max_runs: 300 do
      case Scheduler.get_previous_run_date(expression, date) do
        {:ok, previous} ->
          assert NaiveDateTime.compare(previous, date) != :gt
          assert DateChecker.matches_date?(expression, previous)

          if NaiveDateTime.before?(previous, date) do
            case Scheduler.get_next_run_date(expression, NaiveDateTime.add(previous, 60)) do
              {:ok, next} -> assert NaiveDateTime.after?(next, date)
              {:error, %NotFoundError{}} -> :ok
            end
          end

        {:error, %NotFoundError{}} ->
          :ok
      end
    end
  end

  setup_all do
    transitions =
      for zone <- ~w(Europe/Zurich America/New_York Australia/Lord_Howe),
          year <- 2015..2026,
          day <- 0..364,
          date = Date.add(Date.new!(year, 1, 1), day),
          offset(date, zone) != offset(Date.add(date, -1), zone),
          do: {zone, date}

    %{transitions: transitions}
  end

  property "in a time zone, the next run date matches and no earlier date after the start matches",
           %{transitions: transitions} do
    check all expression <- zoned_expression(),
              start <- zoned_date(transitions),
              max_runs: 300 do
      case Scheduler.get_next_run_date(expression, start) do
        {:ok, next} ->
          assert DateTime.compare(next, start) != :lt
          assert DateChecker.matches_date?(expression, next)

          if DateTime.after?(next, start) do
            case Scheduler.get_previous_run_date(expression, DateTime.add(next, -60)) do
              {:ok, previous} -> assert DateTime.before?(previous, start)
              {:error, %NotFoundError{}} -> :ok
            end
          end

        {:error, %NotFoundError{}} ->
          :ok
      end
    end
  end

  property "in a time zone, the previous run date matches and no later date before the start matches",
           %{transitions: transitions} do
    check all expression <- zoned_expression(),
              start <- zoned_date(transitions),
              max_runs: 300 do
      start = %{start | second: 0, microsecond: {0, 0}}

      case Scheduler.get_previous_run_date(expression, start) do
        {:ok, previous} ->
          assert DateTime.compare(previous, start) != :gt
          assert DateChecker.matches_date?(expression, previous)

          if DateTime.before?(previous, start) do
            case Scheduler.get_next_run_date(expression, DateTime.add(previous, 60)) do
              {:ok, next} -> assert DateTime.after?(next, start)
              {:error, %NotFoundError{}} -> :ok
            end
          end

        {:error, %NotFoundError{}} ->
          :ok
      end
    end
  end

  property "a matching date is its own next and previous run date" do
    check all expression <- cron_expression(false), date <- minute_date(), max_runs: 300 do
      if DateChecker.matches_date?(expression, date) do
        assert Scheduler.get_next_run_date(expression, date) == {:ok, date}
        assert Scheduler.get_previous_run_date(expression, date) == {:ok, date}
      end
    end
  end

  property "*/n matches the same dates as the full range with step n" do
    check all interval <- member_of([:second, :minute, :hour, :day, :month]),
              divider <- integer(1..Enum.max(@bounds[interval])),
              date <- naive_date_time() do
      first..last//_ = @bounds[interval]

      star = Map.put(%CronExpression{extended: true}, interval, [{:/, :*, divider}])
      range = Map.put(%CronExpression{extended: true}, interval, [{:/, {:-, first, last}, divider}])

      assert DateChecker.matches_date?(star, date) == DateChecker.matches_date?(range, date)
    end
  end

  defp cron_expression(extended \\ nil) do
    gen all extended <- if(is_nil(extended), do: boolean(), else: constant(extended)),
            second <- if(extended, do: conditions(:second), else: constant([:*])),
            minute <- conditions(:minute),
            hour <- conditions(:hour),
            day <- conditions(:day),
            month <- conditions(:month),
            weekday <- conditions(:weekday),
            year <- conditions(:year) do
      %CronExpression{
        extended: extended,
        second: second,
        minute: minute,
        hour: hour,
        day: day,
        month: month,
        weekday: weekday,
        year: year
      }
    end
  end

  defp conditions(interval), do: list_of(condition(interval), min_length: 1, max_length: 3)

  defp condition(interval) do
    one_of([constant(:*), number(interval), range(interval), step(interval) | special(interval)])
  end

  defp number(interval), do: integer(@bounds[interval])

  defp range(interval) do
    gen(all from <- number(interval), to <- number(interval), do: {:-, from, to})
  end

  defp step(interval) do
    gen all base <- one_of([constant(:*), range(interval)]),
            divider <- integer(1..Enum.max(@bounds[interval])) do
      {:/, base, divider}
    end
  end

  defp special(:day) do
    [
      constant(:L),
      constant({:W, :L}),
      map(number(:day), &{:W, &1}),
      map(integer(1..30), &{:offset, &1})
    ]
  end

  defp special(:weekday) do
    [
      map(number(:weekday), &{:L, &1}),
      bind(number(:weekday), fn weekday -> map(integer(1..5), &{:"#", weekday, &1}) end)
    ]
  end

  defp special(_interval), do: []

  defp cron_string do
    token =
      one_of([
        map(integer(0..99), &Integer.to_string/1),
        member_of(~w(* L W LW # - / , ? MON SUN JAN DEC))
      ])

    field = token |> list_of(min_length: 1, max_length: 6) |> map(&Enum.join/1)

    gen(all fields <- list_of(field, min_length: 1, max_length: 8), do: Enum.join(fields, " "))
  end

  defp naive_date_time do
    gen all year <- integer(2000..2099),
            month <- integer(1..12),
            day <- integer(1..:calendar.last_day_of_the_month(year, month)),
            hour <- integer(0..23),
            minute <- integer(0..59),
            second <- integer(0..59) do
      NaiveDateTime.new!(year, month, day, hour, minute, second)
    end
  end

  defp minute_date, do: map(naive_date_time(), &%{&1 | second: 0})

  defp offset(date, zone) do
    utc = DateTime.new!(date, ~T[12:00:00], "Etc/UTC")
    zoned = DateTime.shift_zone!(utc, zone)
    zoned.utc_offset + zoned.std_offset
  end

  # Hours and minutes near the times when clocks change, so that many
  # matches fall into a gap or a repeated hour.
  defp zoned_expression do
    gen all expression <- cron_expression(false),
            hour <- member_of([expression.hour, [:*], [0], [2], [{:-, 1, 3}]]),
            minute <- member_of([expression.minute, [:*], [0], [30], [{:/, :*, 15}]]),
            on_ambiguity <- member_of([[], [:prior], [:subsequent], [:prior, :subsequent]]) do
      %{expression | hour: hour, minute: minute, year: [:*], on_ambiguity: on_ambiguity}
    end
  end

  defp zoned_date(transitions) do
    gen all {zone, date} <- member_of(transitions),
            seconds <- integer((-36 * 3600)..(36 * 3600)) do
      date
      |> DateTime.new!(~T[12:00:00], "Etc/UTC")
      |> DateTime.add(seconds)
      |> DateTime.shift_zone!(zone)
    end
  end
end
