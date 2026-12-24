# SPDX-FileCopyrightText: 2016 JOSHMARTIN GmbH
# SPDX-FileCopyrightText: 2016 Jonatan Männchen
# SPDX-FileCopyrightText: 2016 SK & T AG
# SPDX-FileCopyrightText: 2019 Alex Marandon
# SPDX-FileCopyrightText: 2019 techgaun
# SPDX-FileCopyrightText: 2020 pnezis
# SPDX-FileCopyrightText: 2024 shaolang
# SPDX-FileCopyrightText: 2026 Jonáš Trantina
#
# SPDX-License-Identifier: MIT

defmodule Crontab.CronExpression.ParserTest do
  @moduledoc false

  use ExUnit.Case, async: true

  import Crontab.CronExpression
  import Crontab.CronExpression.Parser

  alias Crontab.CronExpression.ParseError

  doctest Crontab.CronExpression.Parser

  test ~s(parse "@reboot" gives reboot") do
    assert parse("@reboot") ==
             {:ok,
              %Crontab.CronExpression{
                reboot: true,
                extended: false,
                minute: [:*],
                hour: [:*],
                day: [:*],
                month: [:*],
                weekday: [:*],
                year: [:*]
              }}
  end

  test ~s(parse "@REBOOT" gives reboot) do
    assert parse("@REBOOT") ==
             {:ok,
              %Crontab.CronExpression{
                reboot: true,
                extended: false,
                minute: [:*],
                hour: [:*],
                day: [:*],
                month: [:*],
                weekday: [:*],
                year: [:*]
              }}
  end

  test ~s(parse "@unknown" gives error) do
    assert_parse_error("@unknown", "^^^^^^^^", "@unknown is not a known special expression.")
  end

  test ~s("parse "@yearly" gives yearly) do
    assert parse("@yearly") ==
             {:ok,
              %Crontab.CronExpression{
                minute: [0],
                hour: [0],
                day: [1],
                month: [1],
                weekday: [:*],
                year: [:*]
              }}
  end

  test ~s("parse "@annually" gives yearly) do
    assert parse("@annually") ==
             {:ok,
              %Crontab.CronExpression{
                minute: [0],
                hour: [0],
                day: [1],
                month: [1],
                weekday: [:*],
                year: [:*]
              }}
  end

  test ~s("parse "@monthly" gives monthly) do
    assert parse("@monthly") ==
             {:ok,
              %Crontab.CronExpression{
                minute: [0],
                hour: [0],
                day: [1],
                month: [:*],
                weekday: [:*],
                year: [:*]
              }}
  end

  test ~s(parse "@weekly" gives weekly) do
    assert parse("@weekly") ==
             {:ok,
              %Crontab.CronExpression{
                minute: [0],
                hour: [0],
                day: [:*],
                month: [:*],
                weekday: [0],
                year: [:*]
              }}
  end

  test ~s(parse "@daily" gives daily) do
    assert parse("@daily") ==
             {:ok,
              %Crontab.CronExpression{
                minute: [0],
                hour: [0],
                day: [:*],
                month: [:*],
                weekday: [:*],
                year: [:*]
              }}
  end

  test ~s(parse "@midnight" gives daily) do
    assert parse("@midnight") ==
             {:ok,
              %Crontab.CronExpression{
                minute: [0],
                hour: [0],
                day: [:*],
                month: [:*],
                weekday: [:*],
                year: [:*]
              }}
  end

  test ~s(parse "@hourly" gives hourly) do
    assert parse("@hourly") ==
             {:ok,
              %Crontab.CronExpression{
                minute: [0],
                hour: [:*],
                day: [:*],
                month: [:*],
                weekday: [:*],
                year: [:*]
              }}
  end

  test ~s(parse "@minutely" gives hourly) do
    assert parse("@minutely") ==
             {:ok,
              %Crontab.CronExpression{
                minute: [:*],
                hour: [:*],
                day: [:*],
                month: [:*],
                weekday: [:*],
                year: [:*]
              }}
  end

  test ~s("parse "@secondly" gives hourly) do
    assert parse("@secondly") ==
             {:ok,
              %Crontab.CronExpression{
                extended: true,
                second: [:*],
                minute: [:*],
                hour: [:*],
                day: [:*],
                month: [:*],
                weekday: [:*],
                year: [:*]
              }}
  end

  test "special expressions keep the ambiguity options" do
    for name <- ~w(@reboot @yearly @annually @monthly @weekly @daily @midnight @hourly @minutely @secondly) do
      {:ok, special} = parse(name)

      assert parse(name, false, [:prior, :subsequent]) ==
               {:ok, %{special | on_ambiguity: [:prior, :subsequent]}}
    end
  end

  test ~s(parse \"1 2 3 4 5 6 7\" gives error) do
    assert_parse_error("1 2 3 4 5 6 7", "            ^", "Too many fields. The expression can have at most 6 fields.")
  end

  test ~s(parse "*" gives minutely) do
    assert parse("*") ==
             {:ok,
              %Crontab.CronExpression{
                minute: [:*],
                hour: [:*],
                day: [:*],
                month: [:*],
                weekday: [:*],
                year: [:*]
              }}
  end

  test ~s(parse "*/4,9,1-10" gives [{:"/", :*, 4}, 9, {:"-", 1, 10}]) do
    assert parse("*/4,9,1-10") ==
             {:ok,
              %Crontab.CronExpression{
                minute: [{:/, :*, 4}, 9, {:-, 1, 10}],
                hour: [:*],
                day: [:*],
                month: [:*],
                weekday: [:*],
                year: [:*]
              }}
  end

  test ~s(parse "*/4,9,JAN-DEC" gives error") do
    assert_parse_error("*/4,9,JAN-DEC", "      ^^^", "JAN is not valid in a range in the minute field.")
  end

  test ~s(parse "* * * JAN-DEC" gives [{:-, 1, 12}]) do
    assert parse("* * * JAN-DEC") ==
             {:ok,
              %Crontab.CronExpression{
                day: [:*],
                hour: [:*],
                minute: [:*],
                month: [{:-, 1, 12}],
                weekday: [:*],
                year: [:*]
              }}
  end

  test ~s(parse "* * * MON-TUE" gives [{:-, 1, 2}]) do
    assert parse("* * * * MON-TUE") ==
             {:ok,
              %Crontab.CronExpression{
                day: [:*],
                hour: [:*],
                minute: [:*],
                month: [:*],
                weekday: [{:-, 1, 2}],
                year: [:*]
              }}
  end

  test ~s(parse "* * L-1 * *" gives [{:offset, 1}]) do
    assert parse("* * L-1 * *") ==
             {:ok,
              %Crontab.CronExpression{
                day: [{:offset, 1}],
                hour: [:*],
                minute: [:*],
                month: [:*],
                weekday: [:*],
                year: [:*]
              }}

    assert parse("* * L-30 * *") ==
             {:ok,
              %Crontab.CronExpression{
                day: [{:offset, 30}],
                hour: [:*],
                minute: [:*],
                month: [:*],
                weekday: [:*],
                year: [:*]
              }}
  end

  test "parse second followed by string gives error" do
    assert_parse_error("42invalid * * * *", "  ^^^^^^^", "Unexpected \"invalid\".", true)
  end

  test "parse negative second gives error" do
    assert_parse_error("-1", "^", "Unexpected \"-\".", true)
  end

  test "parse out of range second gives error" do
    assert_parse_error("60", "^^", "60 is out of range for the second field (0-59).", true)
  end

  test "valid seconds do not give error" do
    assert parse("10", true) == {:ok, ~e[10 * * * * * *]e}
    assert parse("*/10", true) == {:ok, ~e[*/10 * * * * * *]e}
  end

  test "parse minute followed by string gives error" do
    assert_parse_error("42invalid * * * *", "  ^^^^^^^", "Unexpected \"invalid\".")
  end

  test "parse negative minute gives error" do
    assert_parse_error("-1 * * * *", "^", "Unexpected \"-\".")
  end

  test "parse out of range minute gives error" do
    assert_parse_error("60 * * * *", "^^", "60 is out of range for the minute field (0-59).")
  end

  test "parse negative hour gives error" do
    assert_parse_error("* -1 * * *", "  ^", "Unexpected \"-\".")
  end

  test "parse out of range hour gives error" do
    assert_parse_error("* 24 * * *", "  ^^", "24 is out of range for the hour field (0-23).")
  end

  test "parse day of month below allowed range gives error" do
    assert_parse_error("* * 0 * *", "    ^", "0 is out of range for the day field (1-31).")
  end

  test "parse day of month with trailing string gives error" do
    assert_parse_error("* * 1invalid * *", "     ^^^^^^^", "Unexpected \"invalid\".")
  end

  test "parse day of month above allowed range gives error" do
    assert_parse_error("* * 32 * *", "    ^^", "32 is out of range for the day field (1-31).")
  end

  test "parse weekday nearest day of month below allowed range gives error" do
    assert_parse_error("* * 0W * *", "    ^", "0 is out of range for the day field (1-31).")
  end

  test "parse weekday nearest day of month above allowed range gives error" do
    assert_parse_error("* * 32W * *", "    ^^", "32 is out of range for the day field (1-31).")
  end

  test "parse invalid month gives error" do
    assert_parse_error("* * * invalid *", "      ^^^^^^^", "invalid is not valid in the month field.")
  end

  test "parse month with trailing string gives error" do
    assert_parse_error("* * * 2invalid *", "       ^^^^^^^", "Unexpected \"invalid\".")
  end

  test "parse month below allowed range gives error" do
    assert_parse_error("* * * 0 *", "      ^", "0 is out of range for the month field (1-12).")
  end

  test "parse month above allowed range gives error" do
    assert_parse_error("* * * 13 *", "      ^^", "13 is out of range for the month field (1-12).")
  end

  test "parse day of week below allowed range gives error" do
    assert_parse_error("* * * * -1", "        ^", "Unexpected \"-\".")
  end

  test "parse day of week above allowed range gives error" do
    assert_parse_error("* * * * 8", "        ^", "8 is out of range for the weekday field (0-7).")
  end

  test "parse invalid day of week gives error" do
    assert_parse_error("* * * * invalid", "        ^^^^^^^", "invalid is not valid in the weekday field.")
  end

  test "parse invalid last day of week gives error" do
    assert_parse_error("* * * * invalidL", "        ^^^^^^^^", "invalidL is not valid in the weekday field.")
  end

  test "parse last day of week below allowed range gives error" do
    assert_parse_error("* * * * -1L", "        ^", "Unexpected \"-\".")
  end

  test "parse last day of week above allowed range gives error" do
    assert_parse_error("* * * * 8L", "        ^", "8 is out of range for the weekday field (0-7).")
  end

  test "parse invalid second day of week in a month gives error" do
    assert_parse_error("* * * * invalid#2", "        ^^^^^^^", "invalid is not valid in the weekday field.")
  end

  test "parse second day of week in a month below allowed range gives error" do
    assert_parse_error("* * * * -1#2", "        ^", "Unexpected \"-\".")
  end

  test "parse second day of week in a month above allowed range gives error" do
    assert_parse_error("* * * * 8#2", "        ^", "8 is out of range for the weekday field (0-7).")
  end

  test "parse day of week followed by string gives error" do
    assert_parse_error("* * * * 5invalid", "         ^^^^^^^", "Unexpected \"invalid\".")
  end

  test "parse valid range increment" do
    assert parse("* 0-12/2 * * *") == {:ok, ~e[* 0-12/2 * * * *]}
  end

  test "parse invalid month range start gives error" do
    assert_parse_error("* * * 0-10 *", "      ^", "0 is out of range for the month field (1-12).")
  end

  test "parse invalid month range end gives error" do
    assert_parse_error("* * * 1-13 *", "        ^^", "13 is out of range for the month field (1-12).")
  end

  test "parse valid star range increment" do
    assert parse("* */8 * * *") == {:ok, ~e[* */8 * * * *]}
  end

  test "parse invalid range increment gives error" do
    assert_parse_error("* 1-10/2invalid * * *", "        ^^^^^^^", "Unexpected \"invalid\".")
  end

  test "parse invalid star increment gives error" do
    assert_parse_error("* */8invalid * * *", "     ^^^^^^^", "Unexpected \"invalid\".")
  end

  test "parse valid list" do
    assert parse("* 2,4,6 * * *") == {:ok, ~e[* 2,4,6 * * * *]}
  end

  test "parse out of range list element gives error" do
    assert_parse_error("* 2,4,24 * * *", "      ^^", "24 is out of range for the hour field (0-23).")
  end

  test "parse invalid list element gives error" do
    assert_parse_error("* 2,4,invalid * * *", "      ^^^^^^^", "invalid is not valid in the hour field.")
  end

  test "parse zero divider gives error" do
    assert_parse_error("*/0", "  ^", "Step 0 is not valid. Use a step of 1 or more.")
  end

  test "parse invalid year expression gives error" do
    assert_parse_error("* * * * * 1x", "           ^", "Unexpected \"x\".")
  end

  test "offset is not supported in non-day fields" do
    assert_parse_error("L-3 * * * *", "^^^", "L-3 is not valid in the minute field.")
    assert_parse_error("* L-3 * * *", "  ^^^", "L-3 is not valid in the hour field.")
    assert_parse_error("* * * L-3 *", "      ^^^", "L-3 is not valid in the month field.")
    assert_parse_error("* * * * L-3", "        ^^^", "L-3 is not valid in the weekday field.")
    assert_parse_error("* * * * * L-3", "          ^^^", "L-3 is not valid in the year field.")
  end

  test "incorrect offset value gives error" do
    assert_parse_error("* * L-31 * *", "      ^^", "31 is out of range for the offset from the last day (1-30).")
    assert_parse_error("* * L-0 * *", "      ^", "0 is out of range for the offset from the last day (1-30).")
  end

  test "range with a non-numeric bound gives error" do
    assert_parse_error("* * 1-L * *", "      ^", "L is not valid in a range in the day field.")
    assert_parse_error("* * L-3W * *", "    ^^^^", "L-3W is not valid in the day field.")
    assert_parse_error("* * LW-5 * *", "    ^^", "LW is not valid in a range in the day field.")
    assert_parse_error("* * * * 1-5L", "          ^^", "5L is not valid in a range in the weekday field.")
  end

  test "step with a non-numeric start gives error" do
    assert_parse_error("* * L/2 * *", "    ^", "L is not valid in a step in the day field.")
    assert_parse_error("* * L-3/2 * *", "    ^", "L is not valid in a step in the day field.")
    assert_parse_error("* * 3W/2 * *", "    ^^", "3W is not valid in a step in the day field.")
    assert_parse_error("* * * * 5L/2", "        ^^", "5L is not valid in a step in the weekday field.")
    assert_parse_error("* * * * 5#2/2", "        ^^^", "5#2 is not valid in a step in the weekday field.")
  end

  test "step with more than one divider gives error" do
    assert_parse_error("* * */2/3 * *", "       ^", "Unexpected \"/\".")
    assert_parse_error("// * * * *", "^", "Unexpected \"/\".")
  end

  test "step with an empty or negative increment gives error" do
    assert_parse_error("*/ * * * *", "  ^", "Unexpected whitespace.")
    assert_parse_error("1-5/ * * * *", "    ^", "Unexpected whitespace.")
    assert_parse_error("*/-3 * * * *", "  ^", "Unexpected \"-\".")
  end

  test "nearest weekday with a non-numeric day gives error" do
    assert_parse_error("* * 0*W * *", "     ^", "Unexpected \"*\".")
    assert_parse_error("* * 0LW * *", "      ^", "Unexpected \"W\".")
  end

  test "fields can be separated by tabs and repeated whitespace" do
    assert parse("  1\t2   3 4 5 ") == parse("1 2 3 4 5")
  end

  test "letters are case-insensitive" do
    assert parse("* * lw * fril") == {:ok, ~e[* * LW * 5L *]}
    assert parse("* * 15w * fri#2") == {:ok, ~e[* * 15W * 5#2 *]}
    assert parse("@Daily") == parse("@daily")
  end

  test "L before a range in the month and weekday fields gives error" do
    assert_parse_error("* * * L-JAN *", "      ^^^^^", "L-JAN is not valid in the month field.")
    assert_parse_error("* * * * L-FRI", "        ^^^^^", "L-FRI is not valid in the weekday field.")
  end

  test "weekday occurrence out of range gives error" do
    assert_parse_error("* * * * 5#0", "          ^", "0 is out of range for the weekday occurrence (1-5).")
    assert_parse_error("* * * * 5#6", "          ^", "6 is out of range for the weekday occurrence (1-5).")
  end

  test "too many fields marks every extra field" do
    assert_parse_error(
      "* * * * * * 1 2",
      "            ^^^",
      "Too many fields. The expression can have at most 6 fields."
    )
  end

  test "unexpected end of expression marks the end" do
    assert_parse_error("", "^", "Unexpected end of expression.")
    assert_parse_error("   ", "^", "Unexpected end of expression.")
    assert_parse_error("*/  ", "  ^", "Unexpected end of expression.")
    assert_parse_error("* 1-", "    ^", "Unexpected end of expression.")
    assert_parse_error("* 1,", "    ^", "Unexpected end of expression.")
  end

  test "illegal character gives error" do
    assert_parse_error("* % * * *", "  ^", ~s(Unexpected "%".))
    assert_parse_error("* ä * * *", "  ^", ~s(Unexpected "ä".))
    assert_parse_error("* @1 * * *", "  ^^", ~s(Unexpected "@1".))

    assert {:error, %ParseError{message: ~s(Unexpected "\\n".), anno: anno}} = parse("*\n*")
    assert :erl_anno.location(anno) == {1, 2}
    assert :erl_anno.text(anno) == ~c"\n"
  end

  test "a tab counts as one column" do
    assert_parse_error("0,1,2,3\t24 * * *", "        ^^", "24 is out of range for the hour field (0-23).")
    assert_parse_error("*\t\t%", "   ^", ~s(Unexpected "%".))
  end

  test "invalid UTF-8 gives error" do
    assert {:error, %ParseError{message: "The expression is not valid UTF-8.", anno: anno}} =
             parse(<<"* ", 0xFF, " * * *">>)

    assert :erl_anno.location(anno) == {1, 3}
    assert :erl_anno.end_location(anno) == {1, 3}
  end

  test "expression longer than 4096 bytes gives error" do
    at_limit = "* * * * * " <> String.duplicate("0", 4086)
    assert byte_size(at_limit) == 4096
    assert {:ok, %{year: [0]}} = parse(at_limit)

    too_long = at_limit <> "0"

    assert {:error, %ParseError{message: "The expression is longer than 4096 bytes.", anno: anno}} =
             parse(too_long)

    assert :erl_anno.location(anno) == {1, 1}
    assert :erl_anno.text(anno) == []
  end

  test "parse! raises the parse error" do
    assert_raise ParseError, "1:3: 24 is out of range for the hour field (0-23).", fn ->
      parse!("* 24 * * *")
    end
  end

  test "L in month and weekday ranges and steps stays numeric" do
    assert {:ok, %{month: [{:-, 1, 12}]}} = parse("* * * 1-L *")
    assert {:ok, %{month: [{:/, {:-, 12, 12}, 2}]}} = parse("* * * L/2 *")
    assert {:ok, %{weekday: [{:-, 1, 7}]}} = parse("* * * * 1-L")
  end

  describe "parse/2 non-range step value" do
    setup do: %{now: ~N[2024-01-01 00:00:01]}

    test "for second", %{now: now} do
      {:ok, expr} = parse("0/2 * * * * * *", true)
      expected = [~N[2024-01-01 00:00:02], ~N[2024-01-01 00:00:04]]

      assert expr |> Crontab.Scheduler.get_next_run_dates(now) |> Enum.take(2) == expected
    end

    test "for minute", %{now: now} do
      {:ok, expr} = parse("0/2 * * * * *")
      expected = [~N[2024-01-01 00:02:00], ~N[2024-01-01 00:04:00]]

      assert expr |> Crontab.Scheduler.get_next_run_dates(now) |> Enum.take(2) == expected
    end

    test "for hour", %{now: now} do
      {:ok, expr} = parse("0 0/2 * * * *")
      expected = [~N[2024-01-01 02:00:00], ~N[2024-01-01 04:00:00]]

      assert expr |> Crontab.Scheduler.get_next_run_dates(now) |> Enum.take(2) == expected
    end

    test "for day", %{now: now} do
      {:ok, expr} = parse("0 0 1/2 * * *")
      expected = [~N[2024-01-03 00:00:00], ~N[2024-01-05 00:00:00]]

      assert expr |> Crontab.Scheduler.get_next_run_dates(now) |> Enum.take(2) == expected
    end

    test "for month", %{now: now} do
      {:ok, expr} = parse("0 0 1 1/2 * *")
      expected = [~N[2024-03-01 00:00:00], ~N[2024-05-01 00:00:00]]

      assert expr |> Crontab.Scheduler.get_next_run_dates(now) |> Enum.take(2) == expected
    end

    test "for weekday", %{now: now} do
      {:ok, expr} = parse("0 0 * * 2/2 *")
      expected = [~N[2024-01-02 00:00:00], ~N[2024-01-04 00:00:00]]

      assert expr |> Crontab.Scheduler.get_next_run_dates(now) |> Enum.take(2) == expected
    end

    test "for year", %{now: now} do
      {:ok, expr} = parse("0 0 1 1 * 2024/2")
      expected = [~N[2026-01-01 00:00:00], ~N[2028-01-01 00:00:00]]

      assert expr |> Crontab.Scheduler.get_next_run_dates(now) |> Enum.take(2) == expected
    end

    test "parse non-range step value gives error when given a negative integer" do
      assert_parse_error("-8/2 * * * *", "^", "Unexpected \"-\".")
    end
  end

  defp assert_parse_error(expression, marker, message, extended \\ false) do
    assert {:error, %ParseError{message: ^message, expression: ^expression, anno: anno}} =
             parse(expression, extended)

    {1, first} = :erl_anno.location(anno)
    {1, last} = :erl_anno.end_location(anno)
    assert String.duplicate(" ", first - 1) <> String.duplicate("^", max(last - first, 1)) == marker
  end
end
