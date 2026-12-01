# SPDX-FileCopyrightText: 2017 JOSHMARTIN GmbH
# SPDX-FileCopyrightText: 2017 Jonatan Männchen
# SPDX-FileCopyrightText: 2017 SK & T AG
# SPDX-FileCopyrightText: 2021 Kian Meng Ang
# SPDX-FileCopyrightText: 2023 Thomas Timmer
# SPDX-FileCopyrightText: 2025 Sergei Maximov
# SPDX-FileCopyrightText: 2025 shaolang
# SPDX-FileCopyrightText: 2026 Jonáš Trantina
#
# SPDX-License-Identifier: MIT

defmodule Crontab.CronExpression.Composer do
  @moduledoc """
  Generate from `%CronExpression{}` to `* * * * * *`.
  """

  alias Crontab.CronExpression

  @type opts :: [
          skip_year: boolean
        ]

  @doc """
  Generate from `%Crontab.CronExpression{}` to `* * * * * *`.

  Available options:

    - skip_year: boolean
      If set to `true`, do not add the year to the expression.
      This means that `%Crontab.CronExpression{}` will return `* * * * *`.

  ## Examples

      iex> Crontab.CronExpression.Composer.compose(%Crontab.CronExpression{})
      "* * * * * *"

      iex> Crontab.CronExpression.Composer.compose(%Crontab.CronExpression{
      ...>   minute: [9, {:-, 4, 6}, {:/, :*, 9}]
      ...> })
      "9,4-6,*/9 * * * * *"

      iex> Crontab.CronExpression.Composer.compose(%Crontab.CronExpression{reboot: true})
      "@reboot"

      iex> Crontab.CronExpression.Composer.compose(%Crontab.CronExpression{}, skip_year: true)
      "* * * * *"

      iex> Crontab.CronExpression.Composer.compose(
      ...>   %Crontab.CronExpression{minute: [9, {:-, 4, 6}, {:/, :*, 9}]},
      ...>   skip_year: true
      ...> )
      "9,4-6,*/9 * * * *"
  """
  @spec compose(CronExpression.t()) :: binary
  @spec compose(CronExpression.t(), opts) :: binary
  def compose(cron_expression, opts \\ [])

  def compose(%CronExpression{reboot: true}, _) do
    "@reboot"
  end

  def compose(%CronExpression{} = cron_expression, opts) do
    seconds = if cron_expression.extended, do: [cron_expression.second], else: []
    years = if Map.get(Map.new(opts), :skip_year, false), do: [], else: [cron_expression.year]

    Enum.map_join(
      seconds ++
        [
          cron_expression.minute,
          cron_expression.hour,
          cron_expression.day,
          cron_expression.month,
          cron_expression.weekday
        ] ++ years,
      " ",
      fn conditions -> Enum.map_join(conditions, ",", &compose_condition/1) end
    )
  end

  @spec compose_condition(CronExpression.value()) :: binary
  defp compose_condition(:*), do: "*"
  defp compose_condition(:L), do: "L"
  defp compose_condition(:W), do: "W"
  defp compose_condition({:W, base}), do: compose_condition(base) <> "W"
  defp compose_condition({:L, base}), do: compose_condition(base) <> "L"

  defp compose_condition({:"#", weekday, n}),
    do: compose_condition(weekday) <> "#" <> compose_condition(n)

  defp compose_condition({:/, base, divider}),
    do: compose_condition(base) <> "/" <> Integer.to_string(divider)

  defp compose_condition({:-, min, max}),
    do: Integer.to_string(min) <> "-" <> Integer.to_string(max)

  defp compose_condition({:offset, value}), do: "L-" <> Integer.to_string(value)

  defp compose_condition(number) when is_number(number), do: Integer.to_string(number)
end
