# SPDX-FileCopyrightText: 2026 Jonatan Männchen
#
# SPDX-License-Identifier: MIT

defmodule Crontab.CronExpression.DescriberTest do
  @moduledoc false

  use ExUnit.Case, async: true

  import Crontab.CronExpression

  alias Crontab.CronExpression.Describer

  doctest Describer

  test "a date must match the day of the month and the day of the week" do
    assert Describer.describe(~e[0 * 31 * 2]) == "Every hour, on day 31 of the month, only on Tuesday"

    assert Describer.describe(~e[0 0 1,15 * MON-FRI]) ==
             "At 12:00 AM, on day 1 and 15 of the month, Monday through Friday"
  end

  test "a step over a single weekday runs through Sunday" do
    assert Describer.describe(~e[* * * * 2/1]) == "Every minute, Tuesday through Sunday"
  end

  test "L in the weekday field is Sunday" do
    assert Describer.describe(~e[* * * * L]) == "Every minute, only on Sunday"
    assert Describer.describe(~e[0 0 * * 7]) == "At 12:00 AM, only on Sunday"
  end

  test "nearest weekdays and offsets in a list of days" do
    assert Describer.describe(~e[0 0 1W,15 * *]) ==
             "At 12:00 AM, on day 15 of the month and on the first weekday of the month"

    assert Describer.describe(~e[0 0 15,LW * *]) ==
             "At 12:00 AM, on day 15 of the month and on the last weekday of the month"

    assert Describer.describe(~e[0 0 L-3,1 * *]) ==
             "At 12:00 AM, on day 1 of the month and 3 days before the last day of the month"
  end

  test "a step over a single year runs through 3000" do
    assert Describer.describe(~e[0 0 1 1 * 2020/4]) ==
             "At 12:00 AM, on day 1 of the month, only in January, every 4 years, 2020 through 3000"
  end

  test "a list with an item that matches every value matches every value" do
    assert Describer.describe(~e[* * * * L,*/1,4]) == "Every minute"
    assert Describer.describe(~e[0 0-23/1,5 * * *]) == "Every hour"
  end

  test "the numbers of a list come in ascending order" do
    assert Describer.describe(~e[0 */12,8,4 * * *]) == "On the hour, every 12 hours, at 04:00 AM, and at 08:00 AM"
  end

  test "special expressions" do
    assert Describer.describe(~e[@daily]) == "At 12:00 AM"
    assert Describer.describe(~e[@weekly]) == "At 12:00 AM, only on Sunday"
    assert Describer.describe(~e[@reboot]) == "Run once, at startup"
  end
end
