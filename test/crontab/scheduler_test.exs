# SPDX-FileCopyrightText: 2016 JOSHMARTIN GmbH
# SPDX-FileCopyrightText: 2016 Jonatan Männchen
# SPDX-FileCopyrightText: 2016 SK & T AG
# SPDX-FileCopyrightText: 2018 Kabie
# SPDX-FileCopyrightText: 2024 Maarten Jacobs
# SPDX-FileCopyrightText: 2026 bardrop
#
# SPDX-License-Identifier: MIT

defmodule Crontab.SchedulerTest do
  @moduledoc false

  use ExUnit.Case, async: true

  import Crontab.Scheduler

  alias Crontab.CronExpression.Parser
  alias Crontab.Scheduler.NotFoundError

  doctest Crontab.Scheduler
  doctest NotFoundError

  test "check cron expression for year" do
    assert get_next_run_date(
             %Crontab.CronExpression{year: [{:/, :*, 9}]},
             ~N[2002-01-13 23:00:07]
           ) == {:ok, ~N[2007-01-01 00:00:00]}
  end

  test "check cron expression for weekday" do
    assert get_next_run_date(
             %Crontab.CronExpression{weekday: [{:/, :*, 3}]},
             ~N[2002-01-13 23:00:07]
           ) == {:ok, ~N[2002-01-16 00:00:00]}
  end

  test "check cron expression for month" do
    assert get_next_run_date(
             %Crontab.CronExpression{month: [{:/, :*, 9}]},
             ~N[2002-02-13 23:00:07]
           ) == {:ok, ~N[2002-10-01 00:00:00]}
  end

  test "check cron expression for day" do
    assert get_next_run_date(
             %Crontab.CronExpression{day: [{:/, :*, 16}]},
             ~N[2002-01-13 23:00:07]
           ) == {:ok, ~N[2002-01-17 00:00:00]}
  end

  test "*/n in the day and month fields steps from the first day and month" do
    {:ok, every_other_day} = Parser.parse("0 0 */2 * *")

    assert every_other_day |> get_next_run_dates(~N[2027-03-01 00:00:00]) |> Enum.take(3) ==
             [~N[2027-03-01 00:00:00], ~N[2027-03-03 00:00:00], ~N[2027-03-05 00:00:00]]

    {:ok, range} = Parser.parse("0 0 1-31/2 * *")

    assert range |> get_next_run_dates(~N[2027-03-01 00:00:00]) |> Enum.take(3) ==
             every_other_day |> get_next_run_dates(~N[2027-03-01 00:00:00]) |> Enum.take(3)

    {:ok, every_fifth_month} = Parser.parse("0 0 1 */5 *")

    assert every_fifth_month |> get_next_run_dates(~N[2027-03-01 00:00:00]) |> Enum.take(3) ==
             [~N[2027-06-01 00:00:00], ~N[2027-11-01 00:00:00], ~N[2028-01-01 00:00:00]]
  end

  test "check cron expression for hour" do
    assert get_next_run_date(%Crontab.CronExpression{hour: [16]}, ~N[2002-01-13 23:00:07]) ==
             {:ok, ~N[2002-01-14 16:00:00]}
  end

  test "check cron expression for minute" do
    assert get_next_run_date(%Crontab.CronExpression{minute: [16]}, ~N[2002-01-13 23:00:07]) ==
             {:ok, ~N[2002-01-13 23:16:00]}
  end

  test "check cron expression for second" do
    assert get_next_run_date(
             %Crontab.CronExpression{extended: true, second: [{:/, :*, 3}]},
             ~N[2002-01-13 23:00:06]
           ) == {:ok, ~N[2002-01-13 23:00:06]}
  end

  test "check cron expression given microseconds" do
    assert get_next_run_date(
             %Crontab.CronExpression{extended: true, second: [{:/, :*, 3}]},
             ~N[2002-01-13 23:00:06.00]
           ) == {:ok, ~N[2002-01-13 23:00:06]}
  end

  test "check combined" do
    assert get_next_run_date(
             %Crontab.CronExpression{minute: [3], hour: [7], day: [27], month: [2]},
             ~N[2002-01-13 23:00:07]
           ) == {:ok, ~N[2002-02-27 07:03:00]}
  end

  test "check run limits" do
    assert get_next_run_date(
             %Crontab.CronExpression{
               extended: true,
               second: [59],
               minute: [59],
               hour: [23],
               day: [31],
               month: [12],
               year: [9999]
             },
             ~N[1234-05-06 07:08:09]
           ) == {:ok, ~N[9999-12-31 23:59:59]}
  end

  test "check day occurrences in month" do
    assert get_next_run_date(
             %Crontab.CronExpression{minute: [0], hour: [9], weekday: [{:"#", 1, 1}]},
             ~N[2024-10-22 12:00:07]
           ) == {:ok, ~N[2024-11-04 09:00:00]}
  end

  test "check day occurrences in month for 5th time" do
    assert get_next_run_date(
             %Crontab.CronExpression{minute: [0], hour: [9], weekday: [{:"#", 1, 5}]},
             ~N[2024-10-22 12:00:07]
           ) == {:ok, ~N[2024-12-30 09:00:00]}
  end

  test "check for 5th occurrence of weekday backwards as well" do
    assert get_previous_run_date(
             %Crontab.CronExpression{minute: [0], hour: [9], weekday: [{:"#", 1, 5}]},
             ~N[2024-10-22 12:00:07]
           ) == {:ok, ~N[2024-09-30 09:00:00]}
  end

  describe "search limits" do
    test "an expression that never matches gives an error" do
      cron_expression = Parser.parse!("0 0 30 2 *")

      assert {:error, %NotFoundError{} = error} =
               get_next_run_date(cron_expression, ~N[2027-03-10 14:23:00])

      assert error == %NotFoundError{
               cron_expression: cron_expression,
               date: ~N[2027-03-10 14:23:00],
               direction: :next
             }

      assert {:error, %NotFoundError{direction: :previous}} =
               get_previous_run_date(cron_expression, ~N[2027-03-10 14:23:00])

      assert_raise NotFoundError,
                   ~s(The cron expression "0 0 30 2 * *" matches no date before 2027-03-10 14:23:00.),
                   fn -> get_previous_run_date!(cron_expression, ~N[2027-03-10 14:23:00]) end
    end

    test "a year more than 400 years away is found" do
      assert get_next_run_date(Parser.parse!("0 0 1 1 * 2800"), ~N[2027-03-10 14:23:00]) ==
               {:ok, ~N[2800-01-01 00:00:00]}

      assert get_next_run_date(Parser.parse!("0 0 29 2 * */2000"), ~N[2027-03-10 14:23:00]) ==
               {:ok, ~N[4000-02-29 00:00:00]}
    end

    @tag timeout: 5_000
    test "crafted expressions finish quickly" do
      start = ~N[2027-03-10 14:23:00]
      zurich = DateTime.from_naive!(start, "Europe/Zurich")
      far_future = DateTime.from_naive!(~N[9000-06-01 00:00:00], "Europe/Zurich")
      february_30 = %Crontab.CronExpression{minute: [0], hour: [0], day: [30], month: [2]}

      # Structs skip the length limit of the parser.
      for {cron_expression, date} <- [
            {%{february_30 | year: Enum.to_list(0..9999)}, start},
            {%{february_30 | year: Enum.map(0..9999, &{:/, {:-, &1, 9999}, 1})}, start},
            {Parser.parse!("* * * 30 2 * 0-9999", true), start},
            {Parser.parse!("0 0 1 1 * */99999999999999999999999999"), start},
            {Parser.parse!("30 2 25-31 3 SUN"), zurich},
            {Parser.parse!("* * 2 25-31 10 SUN *", true), zurich},
            {Parser.parse!("* * 2 25-31 10 SUN *", true), far_future}
          ] do
        assert {_result, _value} = get_next_run_date(cron_expression, date)
        assert {_result, _value} = get_previous_run_date(cron_expression, date)
      end
    end
  end

  test "a search backwards stops at year 0" do
    assert {:error, %NotFoundError{}} =
             get_previous_run_date(Parser.parse!("0 0 2 1 *"), ~N[0000-01-01 12:00:00])
  end

  test "an unknown time zone raises" do
    start = %{DateTime.from_naive!(~N[2024-03-04 05:06:00], "Etc/UTC") | time_zone: "Mars/Olympus_Mons"}

    assert_raise ArgumentError, ~r/Can't resolve a date in time zone Mars\/Olympus_Mons/, fn ->
      get_next_run_date(Parser.parse!("0 0 * * *"), start)
    end
  end

  describe "repeated hour" do
    setup do
      {:ambiguous, first, second} = DateTime.from_naive(~N[2014-10-26 02:58:30], "Europe/Zurich")
      cron_expression = Parser.parse!("*/20 * 2 * * * *", true, [:prior, :subsequent])
      %{first: first, second: second, cron_expression: cron_expression}
    end

    test "forwards from the first run finishes the first run, then runs the second", context do
      assert context.cron_expression
             |> get_next_run_dates(context.first)
             |> Enum.take(5)
             |> Enum.map(&DateTime.to_iso8601/1) == [
               "2014-10-26T02:58:40+02:00",
               "2014-10-26T02:59:00+02:00",
               "2014-10-26T02:59:20+02:00",
               "2014-10-26T02:59:40+02:00",
               "2014-10-26T02:00:00+01:00"
             ]
    end

    test "forwards from the second run leaves the repeated hour", context do
      assert context.cron_expression
             |> get_next_run_dates(context.second)
             |> Enum.take(5)
             |> Enum.map(&DateTime.to_iso8601/1) == [
               "2014-10-26T02:58:40+01:00",
               "2014-10-26T02:59:00+01:00",
               "2014-10-26T02:59:20+01:00",
               "2014-10-26T02:59:40+01:00",
               "2014-10-27T02:00:00+01:00"
             ]
    end

    test "backwards from the second run finishes the second run, then runs the first", context do
      {:ambiguous, _first, second} = DateTime.from_naive(~N[2014-10-26 02:00:30], "Europe/Zurich")

      assert context.cron_expression
             |> get_previous_run_dates(second)
             |> Enum.take(3)
             |> Enum.map(&DateTime.to_iso8601/1) == [
               "2014-10-26T02:00:20+01:00",
               "2014-10-26T02:00:00+01:00",
               "2014-10-26T02:59:40+02:00"
             ]
    end

    test "no match after a start in the repeated hour gives an error", context do
      cron_expression = Parser.parse!("0 0 1 1 * 2000", false, [:prior, :subsequent])

      assert {:error, %NotFoundError{}} = get_next_run_date(cron_expression, context.first)
    end

    test "backwards from the first run leaves the repeated hour", context do
      {:ambiguous, first, _second} = DateTime.from_naive(~N[2014-10-26 02:00:30], "Europe/Zurich")

      assert context.cron_expression
             |> get_previous_run_dates(first)
             |> Enum.take(3)
             |> Enum.map(&DateTime.to_iso8601/1) == [
               "2014-10-26T02:00:20+02:00",
               "2014-10-26T02:00:00+02:00",
               "2014-10-25T02:59:40+02:00"
             ]
    end
  end

  describe "time zone changes" do
    # {expression, on_ambiguity, start, time zone, direction, expected dates}
    cases = [
      {"30 2 * * *", [:subsequent], "2022-10-01T04:40:11+10:30", "Australia/Lord_Howe", :next,
       ["2022-10-02T02:30:00+11:00", "2022-10-03T02:30:00+11:00"]},
      {"30 2 * * *", [:prior, :subsequent], "2025-10-04T20:23:25+10:30", "Australia/Lord_Howe", :next,
       ["2025-10-05T02:30:00+11:00"]},
      {"* * 6/6 * *", [:subsequent], "2024-10-05T07:05:09+10:30", "Australia/Lord_Howe", :next,
       ["2024-10-06T00:00:00+10:30", "2024-10-06T00:01:00+10:30", "2024-10-06T00:02:00+10:30"]},
      {"0 0 * * *", [:prior], "2025-04-04T13:44:28+11:00", "Australia/Lord_Howe", :next,
       ["2025-04-05T00:00:00+11:00", "2025-04-06T00:00:00+11:00", "2025-04-07T00:00:00+10:30"]},
      {"*/15 1-3 * * *", [:prior], "2010-03-13T16:36:24-03:30", "America/St_Johns", :next,
       ["2010-03-14T01:15:00-02:30", "2010-03-14T01:30:00-02:30", "2010-03-14T01:45:00-02:30"]},
      {"0 0 * * *", [:subsequent], "2018-11-04T14:56:02-03:30", "America/St_Johns", :previous,
       ["2018-11-04T00:00:00-02:30", "2018-11-03T00:00:00-02:30", "2018-11-02T00:00:00-02:30"]},
      {"*/8 * */3 * *", [:prior, :subsequent], "2014-09-06T05:30:01-04:00", "America/Santiago", :next,
       ["2014-09-07T01:00:00-03:00", "2014-09-07T01:08:00-03:00", "2014-09-07T01:16:00-03:00"]},
      {"0 0 * * *", [:prior, :subsequent], "2025-04-06T13:58:55-04:00", "America/Santiago", :previous,
       ["2025-04-06T00:00:00-04:00", "2025-04-05T00:00:00-03:00", "2025-04-04T00:00:00-03:00"]},
      {"0 * * * *", [:prior, :subsequent], "2013-11-03T01:26:51-04:00", "America/New_York", :previous,
       ["2013-11-03T01:00:00-04:00", "2013-11-03T00:00:00-04:00", "2013-11-02T23:00:00-04:00"]},
      {"@hourly", [:prior, :subsequent], "2026-10-25T01:30:00+02:00", "Europe/Zurich", :next,
       ["2026-10-25T02:00:00+02:00", "2026-10-25T02:00:00+01:00", "2026-10-25T03:00:00+01:00"]},
      {"59 23 * * *", [], "2013-10-27T05:45:55+01:00", "Europe/Zurich", :previous,
       ["2013-10-26T23:59:00+02:00", "2013-10-25T23:59:00+02:00"]},
      {"*/20 * 2 * * * *", [], "2021-11-01T00:45:56+01:00", "Europe/Zurich", :previous,
       ["2021-10-30T02:59:40+02:00", "2021-10-30T02:59:20+02:00"]},
      {"*/20 * 2 * * * *", [], "2014-04-07T00:20:59+13:00", "Pacific/Apia", :previous,
       ["2014-04-06T02:59:40+14:00", "2014-04-06T02:59:20+14:00"]}
    ]

    for {expression, on_ambiguity, start, zone, direction, expected} <- cases do
      @expression expression
      @on_ambiguity on_ambiguity
      @start start
      @zone zone
      @direction direction
      @expected expected

      test "#{@direction} #{@expression} #{inspect(@on_ambiguity)} from #{@start} in #{@zone}" do
        extended = length(String.split(@expression)) > 6
        cron_expression = Parser.parse!(@expression, extended, @on_ambiguity)
        {:ok, utc, _offset} = DateTime.from_iso8601(@start)
        start = DateTime.shift_zone!(utc, @zone)

        dates =
          case @direction do
            :next -> get_next_run_dates(cron_expression, start)
            :previous -> get_previous_run_dates(cron_expression, start)
          end

        assert dates |> Enum.take(length(@expected)) |> Enum.map(&DateTime.to_iso8601/1) ==
                 @expected
      end
    end
  end
end
