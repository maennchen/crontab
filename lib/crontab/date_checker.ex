# SPDX-FileCopyrightText: 2016 JOSHMARTIN GmbH
# SPDX-FileCopyrightText: 2016 Jonatan Männchen
# SPDX-FileCopyrightText: 2016 SK & T AG
# SPDX-FileCopyrightText: 2021 Kian Meng Ang
# SPDX-FileCopyrightText: 2024 shaolang
# SPDX-FileCopyrightText: 2025 Sergei Maximov
# SPDX-FileCopyrightText: 2026 Gary Rennie
# SPDX-FileCopyrightText: 2026 Jonáš Trantina
# SPDX-FileCopyrightText: 2026 bardrop
#
# SPDX-License-Identifier: MIT

defmodule Crontab.DateChecker do
  @moduledoc """
  This module is used to check a `Crontab.CronExpression` against a given date.
  """

  alias Crontab.CronExpression
  alias Crontab.CronExpression.Compiled

  @type date :: NaiveDateTime.t() | DateTime.t()

  @doc """
  Check a cron expression against a given date.

  A `DateTime` with a wall-clock time that occurs twice matches as set by the
  `on_ambiguity` option of the expression.

  ## Examples

      iex> Crontab.DateChecker.matches_date?(
      ...>   %Crontab.CronExpression{minute: [{:/, :*, 8}]},
      ...>   ~N[2004-04-16 04:08:08]
      ...> )
      true

      iex> Crontab.DateChecker.matches_date?(
      ...>   %Crontab.CronExpression{minute: [{:/, :*, 9}]},
      ...>   ~N[2004-04-16 04:07:08]
      ...> )
      false

      iex> Crontab.DateChecker.matches_date?(
      ...>   %Crontab.CronExpression{reboot: true},
      ...>   ~N[2004-04-16 04:07:08]
      ...> )
      ** (RuntimeError) Special identifier @reboot is not supported.

  """
  @spec matches_date?(CronExpression.t(), date) :: boolean
  def matches_date?(%CronExpression{reboot: true}, _date),
    do: raise("Special identifier @reboot is not supported.")

  def matches_date?(%CronExpression{} = cron_expression, %NaiveDateTime{} = date),
    do: Compiled.matches?(Compiled.compile(cron_expression), date)

  def matches_date?(%CronExpression{} = cron_expression, %DateTime{} = date) do
    Compiled.matches?(Compiled.compile(cron_expression), date) and
      unambiguous_or_allowed?(date, cron_expression.on_ambiguity)
  end

  @spec unambiguous_or_allowed?(DateTime.t(), [CronExpression.ambiguity_opt()]) :: boolean
  defp unambiguous_or_allowed?(date, ambiguity_opts) do
    case DateTime.from_naive(DateTime.to_naive(date), date.time_zone) do
      {:ok, _date} -> true
      {:ambiguous, ^date, _later} -> :prior in ambiguity_opts
      {:ambiguous, _earlier, ^date} -> :subsequent in ambiguity_opts
    end
  end
end
