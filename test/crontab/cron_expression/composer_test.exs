# SPDX-FileCopyrightText: 2017 JOSHMARTIN GmbH
# SPDX-FileCopyrightText: 2017 Jonatan Männchen
# SPDX-FileCopyrightText: 2017 SK & T AG
# SPDX-FileCopyrightText: 2023 Thomas Timmer
# SPDX-FileCopyrightText: 2026 Jonáš Trantina
#
# SPDX-License-Identifier: MIT

defmodule Crontab.CronExpression.ComposerTest do
  @moduledoc false
  use ExUnit.Case, async: true

  alias Crontab.CronExpression.Composer
  alias Crontab.CronExpression.Parser

  doctest Composer

  test "works" do
    specific_cron = "*/15 9-17 5-19 2-8 SUN 2012-2015"
    cron_expression = Parser.parse!(specific_cron)
    assert "*/15 9-17 5-19 2-8 7 2012-2015" == Composer.compose(cron_expression)
  end

  test "works with skip year flag" do
    specific_cron = "*/15 9-17 5-19 2-8 SUN 2012-2015"
    cron_expression = Parser.parse!(specific_cron)
    assert "*/15 9-17 5-19 2-8 7" == Composer.compose(cron_expression, %{skip_year: true})
  end

  test "works with offset" do
    specific_cron = "* * L-10 * *"
    cron_expression = Parser.parse!(specific_cron)
    assert "* * L-10 * *" == Composer.compose(cron_expression, %{skip_year: true})
  end
end
