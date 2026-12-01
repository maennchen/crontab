# SPDX-FileCopyrightText: 2017 Brady Holt
# SPDX-FileCopyrightText: 2026 Jonatan Männchen
#
# SPDX-License-Identifier: MIT

defmodule Crontab.CronExpression.Describer.English do
  @moduledoc false

  # The English texts of cRonstrue as MessageFormat 2 templates. They are the
  # message IDs of the translations in `priv/gettext`. English does not need
  # localize: `format/2` evaluates the part of MessageFormat 2 that these
  # templates use.

  import Crontab.CronExpression.Describer.Translatable

  @days ~w(Sunday Monday Tuesday Wednesday Thursday Friday Saturday)
  @months ~w(January February March April May June July August September October November December)

  @spec messages :: %{atom => String.t()}
  def messages do
    Map.new([
      translatable(:at_reboot, "{{Run once, at startup}}"),
      translatable(:every_second, "{{every second}}"),
      translatable(:every_minute, "{{every minute}}"),
      translatable(:every_hour, "{{every hour}}"),
      translatable(:at_time_x0, "{{At {$x0}}}"),
      translatable(:space_and, "{{ and}}"),
      translatable(:every_minute_between_x0_and_x1, "{{Every minute between {$x0} and {$x1}}}"),
      translatable(:every_x0_seconds, """
      .input {$n :number}
      .match $n
      one {{every {$x0} second}}
      * {{every {$x0} seconds}}
      """),
      translatable(
        :seconds_x0_through_x1_past_the_minute,
        "{{seconds {$x0} through {$x1} past the minute}}"
      ),
      translatable(:at_x0_seconds_past_the_minute, """
      .input {$x0 :string}
      .match $x0
      1 {{at {$x0} second past the minute}}
      * {{at {$x0} seconds past the minute}}
      """),
      translatable(:every_x0_minutes, """
      .input {$n :number}
      .match $n
      one {{every {$x0} minute}}
      * {{every {$x0} minutes}}
      """),
      translatable(
        :minutes_x0_through_x1_past_the_hour,
        "{{minutes {$x0} through {$x1} past the hour}}"
      ),
      translatable(:at_x0_minutes_past_the_hour, """
      .input {$x0 :string}
      .match $x0
      1 {{at {$x0} minute past the hour}}
      * {{at {$x0} minutes past the hour}}
      """),
      translatable(:every_x0_hours, """
      .input {$n :number}
      .match $n
      one {{every {$x0} hour}}
      * {{every {$x0} hours}}
      """),
      translatable(:between_x0_and_x1, "{{between {$x0} and {$x1}}}"),
      translatable(:at_x0, "{{at {$x0}}}"),
      translatable(:on_the_hour, "{{on the hour}}"),
      translatable(:comma_every_day, "{{, every day}}"),
      translatable(:comma_every_x0_days_of_the_week, "{{, every {$x0} days of the week}}"),
      translatable(:comma_x0_through_x1, "{{, {$x0} through {$x1}}}"),
      translatable(:x0_through_x1, "{{{$x0} through {$x1}}}"),
      translatable(:comma_year_x0_through_x1, "{{, {$x0} through {$x1}}}"),
      translatable(:ordinal_x0, """
      .input {$n :number select=exact}
      .match $n
      1 {{first}}
      2 {{second}}
      3 {{third}}
      4 {{fourth}}
      * {{fifth}}
      """),
      translatable(:comma_on_the_x0_of_the_month, "{{, on the {$x0} of the month}}"),
      translatable(:comma_on_the_last_x0_of_the_month, "{{, on the last {$x0} of the month}}"),
      translatable(:comma_only_on_x0, "{{, only on {$x0}}}"),
      translatable(:comma_every_x0_months, "{{, every {$x0} months}}"),
      translatable(:comma_only_in_x0, "{{, only in {$x0}}}"),
      translatable(:comma_only_in_year_x0, "{{, only in {$x0}}}"),
      translatable(:comma_on_the_last_day_of_the_month, "{{, on the last day of the month}}"),
      translatable(
        :comma_on_the_last_weekday_of_the_month,
        "{{, on the last weekday of the month}}"
      ),
      translatable(
        :comma_on_the_first_weekday_of_the_month,
        "{{, on the first weekday of the month}}"
      ),
      translatable(
        :comma_on_the_weekday_nearest_day_x0_of_the_month,
        "{{, on the weekday nearest day {$x0} of the month}}"
      ),
      translatable(:comma_days_before_the_last_day_of_the_month, """
      .input {$n :number}
      .match $n
      one {{, {$x0} day before the last day of the month}}
      * {{, {$x0} days before the last day of the month}}
      """),
      translatable(:comma_every_x0_days, "{{, every {$x0} days in a month}}"),
      translatable(
        :comma_between_day_x0_and_x1_of_the_month,
        "{{, between day {$x0} and {$x1} of the month}}"
      ),
      translatable(:comma_on_day_x0_of_the_month, "{{, on day {$x0} of the month}}"),
      translatable(:comma_every_x0_years, """
      .input {$n :number}
      .match $n
      one {{, every {$x0} year}}
      * {{, every {$x0} years}}
      """),
      translatable(:comma_starting_x0, "{{, starting {$x0}}}"),
      translatable(:last_day, "{{the last day}}")
    ])
  end

  @spec locale(boolean) :: map
  def locale(use_24_hour_time_format) do
    %{
      text: &format(Map.fetch!(messages(), &1), &2),
      day: &Enum.at(@days, &1),
      month: &Enum.at(@months, &1 - 1),
      time: &format_time(&1, &2, &3, use_24_hour_time_format),
      separators: {" and ", ", ", ", and "}
    }
  end

  @doc false
  @spec bindings([String.t()]) :: %{String.t() => String.t()}
  def bindings(values) do
    bindings = values |> Enum.with_index(fn value, index -> {"x#{index}", value} end) |> Map.new()

    case values do
      [first | _rest] -> if first =~ ~r/^\d+$/, do: Map.put(bindings, "n", first), else: bindings
      [] -> bindings
    end
  end

  # A template is a quoted pattern, or a `.match` on one variable with exact
  # keys, the English plural category `one` and `*`.
  @doc false
  @spec format(String.t(), [String.t()]) :: String.t()
  def format(template, values) do
    bindings = bindings(values)

    template
    |> pattern(bindings)
    |> String.replace(~r/\{\$(\w+)\}/, fn placeholder ->
      Map.fetch!(bindings, String.slice(placeholder, 2..-2//1))
    end)
  end

  defp pattern("{{" <> _rest = template, _bindings), do: unquote_pattern(template)

  defp pattern(template, bindings) do
    lines = String.split(template, "\n", trim: true)
    [_line, variable, function] = Regex.run(~r/^\.input \{\$(\w+) :(\w+)/, hd(lines))
    value = Map.fetch!(bindings, variable)

    variants =
      for line <- lines, not String.starts_with?(line, "."), into: %{} do
        [key, pattern] = String.split(line, " ", parts: 2)
        {key, pattern}
      end

    plural = if function == "number" and value == "1", do: "one", else: "*"
    unquote_pattern(variants[value] || variants[plural] || variants["*"])
  end

  defp unquote_pattern(pattern), do: pattern |> String.trim() |> String.slice(2..-3//1)

  defp format_time(hour, minute, second, use_24_hour_time_format) do
    {hour, period} =
      cond do
        use_24_hour_time_format -> {hour, ""}
        hour == 0 -> {12, " AM"}
        hour < 12 -> {hour, " AM"}
        hour == 12 -> {12, " PM"}
        true -> {hour - 12, " PM"}
      end

    second = if second == "", do: "", else: ":" <> pad(second)

    pad(Integer.to_string(hour)) <> ":" <> pad(Integer.to_string(minute)) <> second <> period
  end

  defp pad(value), do: String.pad_leading(value, 2, "0")
end
