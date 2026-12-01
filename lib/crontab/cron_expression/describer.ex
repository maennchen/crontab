# SPDX-FileCopyrightText: 2017 Brady Holt
# SPDX-FileCopyrightText: 2026 Jonatan Männchen
#
# SPDX-License-Identifier: MIT

defmodule Crontab.CronExpression.Describer do
  @moduledoc """
  Describe a `%Crontab.CronExpression{}` in English.

  The descriptions follow [cRonstrue](https://github.com/bradymholt/cRonstrue)
  by Brady Holt, from which this module is ported. They describe the
  behavior of `Crontab.Scheduler`: a date must match both the day of the
  month and the day of the week.
  """

  alias Crontab.CronExpression

  @type opts :: [verbose: boolean, use_24_hour_time_format: boolean]

  @fields [:second, :minute, :hour, :day, :month, :weekday, :year]

  # The first and last value of a field, as the parser uses them for a step
  # over a single value ("5/15" is "5-59/15").
  @bounds %{
    second: {0, 59},
    minute: {0, 59},
    hour: {0, 23},
    day: {1, 31},
    month: {1, 12},
    weekday: {0, 7},
    year: {0, 3000}
  }

  @special_characters ["/", "-", ",", "*"]
  @ordinals ["first", "second", "third", "fourth", "fifth"]
  @days ~w(Sunday Monday Tuesday Wednesday Thursday Friday Saturday)
  @months ~w(January February March April May June July August September October November December)

  @doc """
  Describe a cron expression in English.

  ## Options

  * `:verbose` - also describe the fields that match every value. The
    default is `false`.
  * `:use_24_hour_time_format` - show times as `14:00` instead of
    `02:00 PM`. The default is `false`.

  ## Examples

      iex> Crontab.CronExpression.Describer.describe(~e[0 18 * * 0])
      "At 06:00 PM, only on Sunday"

      iex> Crontab.CronExpression.Describer.describe(~e[*/15 9-17 * * 1-5])
      "Every 15 minutes, between 09:00 AM and 05:59 PM, Monday through Friday"

      iex> Crontab.CronExpression.Describer.describe(~e[0 18 * * 0], use_24_hour_time_format: true)
      "At 18:00, only on Sunday"

      iex> Crontab.CronExpression.Describer.describe(~e[@reboot])
      "Run once, at startup"

  """
  @spec describe(CronExpression.t(), opts) :: String.t()
  def describe(cron_expression, opts \\ [])

  def describe(%CronExpression{reboot: true}, _opts), do: "Run once, at startup"

  def describe(%CronExpression{} = cron_expression, opts) do
    options = %{
      verbose: Keyword.get(opts, :verbose, false),
      use_24_hour_time_format: Keyword.get(opts, :use_24_hour_time_format, false)
    }

    parts = parts(cron_expression)

    (time_of_day(parts, options) <>
       day_of_month(parts.day, parts, options) <>
       day_of_week(parts.weekday, parts, options) <>
       month(parts, options) <> year(parts, options))
    |> transform_verbosity(options.verbose)
    |> capitalize()
  end

  ## Rendering of the fields

  @spec parts(CronExpression.t()) :: %{atom => String.t()}
  defp parts(%CronExpression{} = cron_expression) do
    parts =
      Map.new(@fields, fn field ->
        conditions = Map.fetch!(cron_expression, field)
        {field, render(field, conditions)}
      end)

    parts = if cron_expression.extended, do: parts, else: %{parts | second: ""}

    parts
    |> normalize_weekday()
    |> normalize_second()
    |> normalize_hour()
    |> Map.new(fn {field, part} -> {field, normalize_step(field, part)} end)
  end

  defp render(field, conditions) do
    if Enum.any?(conditions, &every_value?(field, &1)) do
      "*"
    else
      conditions
      |> sort()
      |> Enum.map_join(",", &render_item(field, &1))
    end
  end

  # The numbers of a list come in ascending order. Other items, such as a
  # step, keep their place ("*/12,8,4" is described as "*/12,4,8").
  # A list with an item that matches every value matches every value. A step
  # of 1 in a list would otherwise describe as an empty item.
  defp every_value?(field, condition) do
    {first, last} = Map.fetch!(@bounds, field)
    condition in [:*, {:/, :*, 1}, {:/, {:-, first, last}, 1}]
  end

  defp sort(conditions) do
    numbers = conditions |> Enum.filter(&is_integer/1) |> Enum.sort()

    {sorted, []} =
      Enum.map_reduce(conditions, numbers, fn
        number, [next | rest] when is_integer(number) -> {next, rest}
        other, rest -> {other, rest}
      end)

    sorted
  end

  defp render_item(_field, number) when is_integer(number), do: Integer.to_string(number)
  defp render_item(_field, {:-, from, to}), do: "#{from}-#{to}"
  defp render_item(_field, {:/, :*, divider}), do: "*/#{divider}"

  defp render_item(field, {:/, {:-, from, to}, divider}) do
    case {Map.fetch!(@bounds, field), field} do
      {{^from, ^to}, _field} ->
        "*/#{divider}"

      {{_first, ^to}, field} when field in [:second, :minute, :hour, :day, :month] ->
        "#{from}/#{divider}"

      {_bounds, _field} ->
        "#{from}-#{to}/#{divider}"
    end
  end

  defp render_item(:day, :L), do: "L"
  defp render_item(:day, {:W, :L}), do: "LW"
  defp render_item(:day, {:W, day}), do: "#{day}W"
  defp render_item(:day, {:offset, offset}), do: "L-#{offset}"
  defp render_item(:weekday, {:L, weekday}), do: "#{weekday}L"
  defp render_item(:weekday, {:"#", weekday, n}), do: "#{weekday}##{n}"

  # Sunday is 0 in the descriptions. "0-7" covers every day, so it becomes
  # "0-6" before 7 becomes 0.
  defp normalize_weekday(%{weekday: weekday} = parts) do
    weekday =
      weekday
      |> String.split(",")
      |> Enum.map_join(",", &String.replace(&1, ~r/^0-7(?=\/|$)/, "0-6"))
      |> String.replace(~r/(^\d+)|([^#\/\s\d]\d+)/, fn token ->
        digits = String.replace(token, ~r/\D/, "", global: false)
        if digits == "7", do: String.replace(token, digits, "0", global: false), else: token
      end)
      |> String.split(",")
      |> Enum.uniq()
      |> Enum.join(",")

    %{parts | weekday: weekday}
  end

  defp normalize_second(%{second: "0"} = parts), do: %{parts | second: ""}
  defp normalize_second(parts), do: parts

  # A single hour with a step or every value in the minutes or seconds
  # becomes a range of that hour ("*/5 3" runs between 03:00 and 03:59).
  defp normalize_hour(%{hour: hour, minute: minute, second: second} = parts) do
    if not String.contains?(hour, @special_characters) and
         (String.contains?(minute, ["*", "/"]) or String.contains?(second, ["*", "/"])),
       do: %{parts | hour: "#{hour}-#{hour}"},
       else: parts
  end

  defp normalize_step(field, part) when field in [:month, :weekday] do
    if String.contains?(part, "/") and not String.starts_with?(part, "*") and
         not String.contains?(part, ["-", ","]) do
      [from, divider] = String.split(part, "/", parts: 2)
      through = if field == :month, do: 12, else: 6
      "#{from}-#{through}/#{divider}"
    else
      part
    end
  end

  defp normalize_step(_field, part), do: part

  ## Time of day

  defp time_of_day(%{second: second, minute: minute, hour: hour} = parts, options) do
    cond do
      specific_time?(parts) ->
        "At " <> format_time(hour, minute, second, options)

      minute_range_in_one_hour?(parts) ->
        [from, to] = String.split(minute, "-", parts: 2)

        format("Every minute between %s and %s", [
          format_time(hour, from, "", options),
          format_time(hour, to, "", options)
        ])

      hours_at_one_minute?(parts) ->
        hours = String.split(hour, ",")
        "At " <> join_times(Enum.map(hours, &format_time(&1, minute, "", options)))

      true ->
        default_time_of_day(parts, options)
    end
  end

  defp specific_time?(%{second: second, minute: minute, hour: hour}),
    do: not Enum.any?([second, minute, hour], &String.contains?(&1, @special_characters))

  defp minute_range_in_one_hour?(%{second: second, minute: minute, hour: hour}) do
    second == "" and String.contains?(minute, "-") and not String.contains?(minute, [",", "/"]) and
      not String.contains?(hour, @special_characters)
  end

  defp hours_at_one_minute?(%{second: second, minute: minute, hour: hour}) do
    second == "" and String.contains?(hour, ",") and not String.contains?(hour, ["-", "/"]) and
      not String.contains?(minute, @special_characters)
  end

  defp default_time_of_day(parts, options) do
    seconds = seconds_description(parts, options)
    minutes = minutes_description(parts, options)
    hours = hours_description(parts, options)

    description = join_time(seconds, minutes)

    if minutes == hours, do: description, else: join_time(description, hours)
  end

  defp join_time("", right), do: right
  defp join_time(left, right), do: left <> ", " <> right

  defp join_times(times) do
    {init, [last]} = Enum.split(times, -1)
    Enum.join(init, ", ") <> " and " <> last
  end

  defp seconds_description(parts, options) do
    segment(
      parts.second,
      %{
        all: "every second",
        single: fn value, _form -> value end,
        increment: &plural(&1, "every %s second", "every %s seconds"),
        range: fn _range -> "seconds %s through %s past the minute" end,
        format: &plural(&1, "at %s second past the minute", "at %s seconds past the minute"),
        bounds: {0, 59}
      },
      options
    )
  end

  defp minutes_description(parts, options) do
    segment(
      parts.minute,
      %{
        all: "every minute",
        single: fn value, _form -> value end,
        increment: &plural(&1, "every %s minute", "every %s minutes"),
        range: fn _range -> "minutes %s through %s past the hour" end,
        format: fn
          "0" ->
            if String.contains?(parts.hour, "/") or parts.second != "",
              do: "on the hour",
              else: "every hour"

          value ->
            plural(value, "at %s minute past the hour", "at %s minutes past the hour")
        end,
        bounds: {0, 59}
      },
      options
    )
  end

  # The end of an hour range shows the last minute of that hour when the
  # minutes are not only 0 ("0-30 9-17" runs until 17:30, not 17:00). The
  # values of the field come in the order of the expression, so their
  # position tells the ends of the ranges apart from the other values.
  defp hours_description(parts, options) do
    range_ends = hour_range_ends(parts.hour)
    counter = make_ref()
    Process.put(counter, 0)

    description =
      segment(
        parts.hour,
        %{
          all: "every hour",
          single: fn value, _form ->
            index = Process.get(counter)
            Process.put(counter, index + 1)

            if {value, index} in range_ends and parts.minute != "0",
              do: format_time(value, "59", "", options),
              else: format_time(value, "0", "", options)
          end,
          increment: &plural(&1, "every %s hour", "every %s hours"),
          range: fn _range -> "between %s and %s" end,
          format: fn _value -> "at %s" end,
          bounds: {0, 23}
        },
        options
      )

    Process.delete(counter)
    description
  end

  defp hour_range_ends(hour) do
    hour
    |> String.split("/")
    |> hd()
    |> String.split(",")
    |> Enum.reduce({[], 0}, fn range, {ends, index} ->
      case String.split(range, "-") do
        [_from, to] -> {[{to, index + 1} | ends], index + 2}
        values -> {ends, index + length(values)}
      end
    end)
    |> elem(0)
  end

  ## Days

  defp day_of_month(expression, parts, options) do
    items = String.split(expression, ",")
    {special, plain} = Enum.split_with(items, &special_day?/1)

    plain = Enum.sort_by(plain, &String.contains?(&1, "L"))

    if length(items) > 1 and special != [] do
      plain = if plain == [], do: [], else: [Enum.join(plain, ",")]

      (plain ++ special)
      |> Enum.map(&day_of_month(&1, parts, options))
      |> Enum.reject(&(&1 == ""))
      |> Enum.with_index()
      |> Enum.map_join(fn
        {description, 0} -> description
        {description, _index} -> " and " <> remove_leading_comma(description)
      end)
    else
      single_day_of_month(Enum.join(plain ++ special, ","), parts, options)
    end
  end

  # cRonstrue only accepts L-n items in a list. A nearest weekday is
  # described on its own in the same way.
  defp special_day?(item), do: item =~ ~r/^L-\d{1,2}$/ or item =~ ~r/W$/

  defp single_day_of_month("L", _parts, _options), do: ", on the last day of the month"
  defp single_day_of_month("LW", _parts, _options), do: ", on the last weekday of the month"

  defp single_day_of_month(expression, parts, options) do
    cond do
      match = Regex.run(~r/^(\d{1,2})W$/, expression, capture: :all_but_first) ->
        [day] = match
        day = if day == "1", do: "first weekday", else: format("weekday nearest day %s", [day])
        format(", on the %s of the month", [day])

      match = Regex.run(~r/L-(\d{1,2})/, expression, capture: :all_but_first) ->
        [offset] = match

        format(
          plural(
            offset,
            ", %s day before the last day of the month",
            ", %s days before the last day of the month"
          ),
          [offset]
        )

      expression == "*" and parts.weekday != "*" ->
        ""

      true ->
        segment(
          expression,
          %{
            all: ", every day",
            single: fn
              "L", _form -> "the last day"
              value, _form -> value
            end,
            increment: fn
              "1" -> ", every day"
              _divider -> ", every %s days in a month"
            end,
            range: fn _range -> ", between day %s and %s of the month" end,
            format: fn
              "L" -> ", on the last day of the month"
              _value -> ", on day %s of the month"
            end,
            bounds: nil
          },
          options
        )
    end
  end

  defp day_of_week("*", _parts, _options), do: ""

  defp day_of_week(expression, parts, options) do
    items = String.split(expression, ",")
    {nth_or_last, plain} = Enum.split_with(items, &(&1 =~ ~r/[#L]/))
    {last, not_last} = Enum.split_with(items, &String.contains?(&1, "L"))

    cond do
      plain != [] and Enum.any?(nth_or_last, &String.contains?(&1, "#")) ->
        describe_separately(plain, nth_or_last, parts, options)

      last != [] and not_last != [] ->
        describe_separately(not_last, last, parts, options)

      true ->
        segment(expression, weekday_describers(), options)
    end
  end

  defp weekday_describers do
    %{
      all: ", every day",
      single: fn value, _form -> weekday_name(value) end,
      increment: fn divider ->
        if String.to_integer(divider) == 1, do: "", else: ", every %s days of the week"
      end,
      range: fn _range -> ", %s through %s" end,
      format: &weekday_format/1,
      bounds: nil
    }
  end

  defp weekday_format(value) do
    cond do
      String.contains?(value, "#") -> ", on the %s of the month"
      String.contains?(value, "L") -> ", on the last %s of the month"
      true -> ", only on %s"
    end
  end

  defp describe_separately(items, other_items, parts, options) do
    day_of_week(Enum.join(items, ","), parts, options) <>
      " and " <> remove_leading_comma(day_of_week(Enum.join(other_items, ","), parts, options))
  end

  defp weekday_name(value) do
    case String.split(value, "#") do
      [weekday, n] ->
        Enum.at(@ordinals, String.to_integer(n) - 1) <> " " <> day_name(weekday)

      [weekday] ->
        weekday |> String.replace("L", "") |> day_name()
    end
  end

  defp day_name(weekday), do: Enum.at(@days, String.to_integer(weekday))

  ## Month and year

  defp month(parts, options) do
    segment(
      parts.month,
      %{
        all: "",
        single: fn value, _form -> Enum.at(@months, String.to_integer(value) - 1) end,
        increment: fn
          "1" -> ""
          _divider -> ", every %s months"
        end,
        range: fn _range -> ", %s through %s" end,
        format: fn _value -> ", only in %s" end,
        bounds: nil
      },
      options
    )
  end

  defp year(parts, options) do
    segment(
      parts.year,
      %{
        all: "",
        single: fn value, _form -> value end,
        increment: &plural(&1, ", every %s year", ", every %s years"),
        range: fn _range -> ", %s through %s" end,
        format: fn _value -> ", only in %s" end,
        bounds: nil
      },
      options
    )
  end

  ## Segments

  defp segment("", _describers, _options), do: ""
  defp segment("*", describers, _options), do: describers.all

  defp segment(expression, describers, options) do
    cond do
      String.contains?(expression, ",") -> list_segment(expression, describers, options)
      String.contains?(expression, "/") -> step_segment(expression, describers, options)
      String.contains?(expression, "-") -> range_segment(expression, describers)
      true -> format(describers.format.(expression), [describers.single.(expression, nil)])
    end
  end

  defp list_segment(expression, describers, options) do
    item_describers = %{describers | bounds: nil}
    step? = String.contains?(expression, "/")
    items = String.split(expression, ",")
    count = length(items)

    content =
      items
      |> Enum.with_index()
      |> Enum.map_join(fn {item, index} ->
        list_separator(index, count) <>
          list_item(item, index, step?, describers, item_describers, options)
      end)

    if step?, do: content, else: format(describers.format.(expression), [content])
  end

  defp list_separator(0, _count), do: ""
  defp list_separator(index, 2) when index == 1, do: " and "
  defp list_separator(index, count) when index == count - 1, do: ", and "
  defp list_separator(_index, _count), do: ", "

  defp list_item(item, index, step?, describers, item_describers, options) do
    cond do
      String.contains?(item, ["/", "-"]) ->
        list_range_item(item, index, step?, item_describers, options)

      not step? ->
        describers.single.(item, nil)

      index > 0 ->
        remove_leading_comma(segment(item, item_describers, options))

      true ->
        segment(item, item_describers, options)
    end
  end

  # Without a step in the list, the whole list gets the format of the field,
  # so a range only gives its values.
  defp list_range_item(item, index, step?, item_describers, options) do
    bare_range? = not step? and not String.contains?(item, "/")

    item_describers =
      if bare_range?,
        do: %{item_describers | range: fn _range -> ", %s through %s" end},
        else: item_describers

    description = segment(item, item_describers, options)
    if bare_range? or index > 0, do: remove_leading_comma(description), else: description
  end

  defp step_segment(expression, describers, options) do
    [start, divider] = String.split(expression, "/", parts: 2)
    description = format(describers.increment.(divider), [divider])

    description =
      cond do
        String.contains?(start, "-") ->
          range = range_segment(start, describers)

          if String.starts_with?(range, ","),
            do: description <> range,
            else: description <> ", " <> range

        not String.contains?(start, "*") ->
          value =
            start
            |> describers.format.()
            |> format([describers.single.(start, nil)])
            |> remove_leading_comma()

          description <> format(", starting %s", [value])

        true ->
          description
      end

    description <> wrapping_step(start, divider, describers, options)
  end

  # A step that does not divide the field evenly ("*/50" matches 0 and 50)
  # has gaps of different lengths. A verbose description lists its values.
  defp wrapping_step(
         "*",
         divider,
         %{bounds: {first, last}} = describers,
         %{verbose: true} = options
       ) do
    step = String.to_integer(divider)
    values = Enum.to_list(first..last//step)

    if step > 1 and rem(last - first + 1, step) != 0 and length(values) >= 2,
      do: ", " <> segment(Enum.join(values, ","), %{describers | bounds: nil}, options),
      else: ""
  end

  defp wrapping_step(_start, _divider, _describers, _options), do: ""

  defp range_segment(expression, describers) do
    [from, to] = String.split(expression, "-", parts: 2)

    format(describers.range.(expression), [describers.single.(from, 1), describers.single.(to, 2)])
  end

  ## Formatting

  defp format_time(hour, minute, second, options) do
    hour = String.to_integer(hour)
    minute = String.to_integer(minute)

    {hour, period} =
      cond do
        options.use_24_hour_time_format -> {hour, ""}
        hour == 0 -> {12, " AM"}
        hour < 12 -> {hour, " AM"}
        hour == 12 -> {12, " PM"}
        true -> {hour - 12, " PM"}
      end

    second = if second == "", do: "", else: ":" <> pad(second)

    pad(Integer.to_string(hour)) <> ":" <> pad(Integer.to_string(minute)) <> second <> period
  end

  defp pad(value), do: String.pad_leading(value, 2, "0")

  defp plural(value, singular, plural) do
    if value == "1", do: singular, else: plural
  end

  defp format(template, values) do
    template
    |> String.split("%s")
    |> Enum.zip_with([""] ++ values, fn text, value -> value <> text end)
    |> Enum.join()
  end

  defp remove_leading_comma(", " <> description), do: description
  defp remove_leading_comma(description), do: description

  defp transform_verbosity(description, true), do: description

  defp transform_verbosity(description, false) do
    description
    |> String.replace(~r/, every minute(?!\s*[\p{L}\p{N}])/u, "")
    |> String.replace(~r/, every hour(?!\s*[\p{L}\p{N}])/u, "")
    |> String.replace(~r/, every day(?!\s*[\p{L}\p{N}])/u, "")
    |> String.replace(~r/, ?$/, "")
  end

  defp capitalize(description) do
    {first, rest} = String.split_at(description, 1)
    String.upcase(first) <> rest
  end
end
