# SPDX-FileCopyrightText: 2016 JOSHMARTIN GmbH
# SPDX-FileCopyrightText: 2016 Jonatan Männchen
# SPDX-FileCopyrightText: 2016 SK & T AG
# SPDX-FileCopyrightText: 2025 Sergei Maximov
# SPDX-FileCopyrightText: 2025 shaolang
# SPDX-FileCopyrightText: 2026 Jonáš Trantina
# SPDX-FileCopyrightText: 2026 bardrop
#
# SPDX-License-Identifier: MIT

defmodule Crontab.DateCheckerTest do
  @moduledoc false

  use ExUnit.Case, async: true

  import Crontab.CronExpression
  import Crontab.DateChecker

  doctest Crontab.DateChecker

  test "2002-01-13 23:00:07 matches * * * * *" do
    base_date = ~N[2002-01-13 23:00:07]
    assert field?(:minute, [:*], base_date) == true
    assert field?(:hour, [:*], base_date) == true
    assert field?(:day, [:*], base_date) == true
    assert field?(:month, [:*], base_date) == true
    assert field?(:weekday, [:*], base_date) == true
    assert field?(:year, [:*], base_date) == true
  end

  test "2002-01-13 23:00:07Z matches * * * * *" do
    base_date = ~U[2002-01-13 23:00:07Z]
    assert field?(:minute, [:*], base_date) == true
    assert field?(:hour, [:*], base_date) == true
    assert field?(:day, [:*], base_date) == true
    assert field?(:month, [:*], base_date) == true
    assert field?(:weekday, [:*], base_date) == true
    assert field?(:year, [:*], base_date) == true
  end

  test "2004-04-16 04:04:08 matches */4 */4 */4 */5 */3 */5 */4" do
    base_date = ~N[2004-04-16 04:04:08]
    assert field?(:second, [{:/, :*, 4}], base_date) == true
    assert field?(:minute, [{:/, :*, 4}], base_date) == true
    assert field?(:hour, [{:/, :*, 4}], base_date) == true
    assert field?(:day, [{:/, :*, 5}], base_date) == true
    assert field?(:month, [{:/, :*, 3}], base_date) == true
    assert field?(:weekday, [{:/, :*, 5}], base_date) == true
    assert field?(:year, [{:/, :*, 4}], base_date) == true
  end

  test "2003-04-17 04:04:08 doesn't match */3 */3 */3 */2 */3" do
    base_date = ~N[2003-04-17 04:04:08]
    assert field?(:minute, [{:/, :*, 3}], base_date) == false
    assert field?(:hour, [{:/, :*, 3}], base_date) == false
    assert field?(:day, [{:/, :*, 3}], base_date) == false
    assert field?(:month, [{:/, :*, 2}], base_date) == false
    assert field?(:weekday, [{:/, :*, 3}], base_date) == false
    assert field?(:year, [{:/, :*, 3}], base_date) == false
  end

  test "2003-04-17 04:04:08 doesn't match */3 */3 */3 */3 */2 */3 */3" do
    base_date = ~N[2003-04-17 04:04:08]
    assert field?(:second, [{:/, :*, 3}], base_date) == false
    assert field?(:minute, [{:/, :*, 3}], base_date) == false
    assert field?(:hour, [{:/, :*, 3}], base_date) == false
    assert field?(:day, [{:/, :*, 3}], base_date) == false
    assert field?(:month, [{:/, :*, 2}], base_date) == false
    assert field?(:weekday, [{:/, :*, 3}], base_date) == false
    assert field?(:year, [{:/, :*, 3}], base_date) == false
  end

  test "2003-04-17 04:04:08Z doesn't match */3 */3 */3 */3 */2 */3 */3" do
    base_date = ~U[2003-04-17 04:04:08Z]
    assert field?(:second, [{:/, :*, 3}], base_date) == false
    assert field?(:minute, [{:/, :*, 3}], base_date) == false
    assert field?(:hour, [{:/, :*, 3}], base_date) == false
    assert field?(:day, [{:/, :*, 3}], base_date) == false
    assert field?(:month, [{:/, :*, 2}], base_date) == false
    assert field?(:weekday, [{:/, :*, 3}], base_date) == false
    assert field?(:year, [{:/, :*, 3}], base_date) == false
  end

  test "day offsets work for different months" do
    assert field?(:day, [{:offset, 5}], ~U[2003-04-25 12:00:00Z]) == true
    assert field?(:day, [{:offset, 5}], ~U[2003-04-26 12:00:00Z]) == false

    assert field?(:day, [{:offset, 10}], ~U[2003-03-21 12:00:00Z]) == true
    assert field?(:day, [{:offset, 10}], ~U[2003-03-20 12:00:00Z]) == false

    assert field?(:day, [{:offset, 1}], ~U[2003-02-27 12:00:00Z]) == true
    assert field?(:day, [{:offset, 1}], ~U[2003-02-28 12:00:00Z]) == false
  end

  test "weekday matches dates before year 0" do
    sunday = NaiveDateTime.new!(-99, 12, 1, 0, 0, 0)

    assert field?(:weekday, [0], sunday) == true
    assert field?(:weekday, [1], sunday) == false
  end

  test "values outside the range of a field never match" do
    date = ~N[2024-03-04 05:06:07]

    refute field?(:hour, [{:-, 30, 40}], date)
    refute field?(:hour, [99], date)
    refute field?(:day, [{:W, 40}], date)
    refute field?(:weekday, [{:L, 9}], date)
    refute field?(:weekday, [{:"#", 1, 6}], date)
    refute field?(:year, [10_000], date)
  end

  test "fail on @reboot" do
    base_date = ~N[2003-04-17 04:04:08]

    assert_raise RuntimeError, "Special identifier @reboot is not supported.", fn ->
      matches_date?(%Crontab.CronExpression{reboot: true}, base_date)
    end
  end

  test "DST ambiguity checks correct" do
    normal_date = DateTime.from_naive!(~N[2024-11-28 00:00:00], "Europe/Zurich")

    {:ambiguous, date_earlier, date_later} =
      DateTime.from_naive(~N[2024-10-27 02:30:00], "Europe/Zurich")

    assert matches_date?(~e[* * * * * *]p, date_earlier)
    refute matches_date?(~e[* * * * * *]p, date_later)
    assert matches_date?(~e[* * * * * *]p, normal_date)

    refute matches_date?(~e[* * * * * *]s, date_earlier)
    assert matches_date?(~e[* * * * * *]s, date_later)
    assert matches_date?(~e[* * * * * *]s, normal_date)

    assert matches_date?(~e[* * * * * *]ps, date_earlier)
    assert matches_date?(~e[* * * * * *]ps, date_later)
    assert matches_date?(~e[* * * * * *]ps, normal_date)

    refute matches_date?(~e[* * * * * *], date_earlier)
    refute matches_date?(~e[* * * * * *], date_later)
    assert matches_date?(~e[* * * * * *], normal_date)
  end

  defp field?(field, conditions, date),
    do: matches_date?(Map.put(%Crontab.CronExpression{extended: true}, field, conditions), date)
end
