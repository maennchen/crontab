# SPDX-FileCopyrightText: 2017 Brady Holt
# SPDX-FileCopyrightText: 2026 Jonatan Männchen
#
# SPDX-License-Identifier: MIT

defmodule Crontab.CronExpression.Describer do
  @moduledoc """
  Describe a `%Crontab.CronExpression{}` in words.

  The descriptions follow [cRonstrue](https://github.com/bradymholt/cRonstrue)
  by Brady Holt, from which this module is ported. They describe the
  behavior of `Crontab.Scheduler`: a date must match both the day of the
  month and the day of the week.


  English is always available, with times like `06:00 PM`. Other languages
  and the time formats of a locale, such as `18:00` in `en-GB`, need the
  optional dependency [`localize`](https://hex.pm/packages/localize). It
  supplies the names of days and months, the time formats and the plural
  rules.

  These languages are available:

  * Danish (`da`)
  * Dutch (`nl`)
  * English (`en`)
  * French (`fr`)
  * German (`de`)
  * Italian (`it`)
  * Norwegian Bokmål (`nb`)
  * Portuguese (`pt`)
  * Spanish (`es`)
  * Swedish (`sv`)

  `localize` must have the data of the locales you use. See
  `:supported_locales` in its documentation. A locale in a language
  without a translation gets an English description.

  Contributions of other languages are welcome. To add a language, run
  `mix gettext.merge priv/gettext --locale LANGUAGE`, translate the messages
  in `priv/gettext/LANGUAGE/LC_MESSAGES/describer.po` and add tests. The
  messages are [MessageFormat 2](https://unicode.org/reports/tr35/tr35-messageFormat.html)
  templates, not gettext messages. Their context names the message.
  """

  alias Crontab.CronExpression

  @type opts :: [locale: atom | String.t() | struct, verbose: boolean]

  @typep locale :: %{
           text: (atom, [String.t()] -> String.t()),
           day: (non_neg_integer -> String.t()),
           month: (non_neg_integer -> String.t()),
           time: (non_neg_integer, non_neg_integer, String.t() -> String.t()),
           separators: {String.t(), String.t(), String.t()}
         }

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

  @doc """
  Describe a cron expression in words.


  * `:locale` - the language of the description and the format of its
    times. Any locale other than English needs `localize`. The default is
    the current locale of `localize`, or English without it.
  * `:verbose` - also describe the fields that match every value. The
    default is `false`.


      iex> Crontab.CronExpression.Describer.describe(~e[0 18 * * 0], locale: :en)
      "At 06:00 PM, only on Sunday"

      iex> Crontab.CronExpression.Describer.describe(~e[*/15 9-17 * * 1-5], locale: :en)
      "Every 15 minutes, between 09:00 AM and 05:59 PM, Monday through Friday"

      iex> Crontab.CronExpression.Describer.describe(~e[@reboot], locale: :en)
      "Run once, at startup"

  """
  @spec describe(CronExpression.t(), opts) :: String.t()
  def describe(%CronExpression{} = cron_expression, opts \\ []) do
    locale = locale(Keyword.get(opts, :locale))

    options = %{locale: locale, verbose: Keyword.get(opts, :verbose, false)}

    if cron_expression.reboot do
      t(options, :at_reboot)
    else
      describe_fields(parts(cron_expression), options)
    end
  end

  defp describe_fields(parts, options) do
    (time_of_day(parts, options) <>
       day_of_month(parts.day, parts, options) <>
       day_of_week(parts.weekday, parts, options) <>
       month(parts, options) <> year(parts, options))
    |> transform_verbosity(options)
    |> capitalize()
  end

  @spec locale(term) :: locale
  if Code.ensure_loaded?(Localize) do
    defp locale(nil), do: locale(Localize.get_locale())

    defp locale(locale) do
      alias Crontab.CronExpression.Describer.Localized

      case Localize.validate_locale(locale) do
        {:ok, language_tag} -> Localized.locale(language_tag)
        {:error, error} -> raise error
      end
    end
  else
    defp locale(nil), do: english()

    defp locale(locale) do
      if english?(locale) do
        english()
      else
        raise ArgumentError,
              "Can't describe in the locale #{inspect(locale)}. " <>
                "Languages other than English need the optional dependency :localize."
      end
    end

    defp english do
      alias Crontab.CronExpression.Describer.English

      English.locale(false)
    end

    defp english?(locale) when is_atom(locale), do: english?(Atom.to_string(locale))

    defp english?(locale) when is_binary(locale),
      do: locale == "en" or String.starts_with?(locale, ["en-", "en_"])

    defp english?(_locale), do: false
  end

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

  # A list with an item that matches every value matches every value. A step
  # of 1 in a list would otherwise describe as an empty item.
  defp every_value?(field, condition) do
    {first, last} = Map.fetch!(@bounds, field)
    condition in [:*, {:/, :*, 1}, {:/, {:-, first, last}, 1}]
  end

  # The numbers of a list come in ascending order. Other items, such as a
  # step, keep their place ("*/12,8,4" is described as "*/12,4,8").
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

  defp time_of_day(%{second: second, minute: minute, hour: hour} = parts, options) do
    cond do
      specific_time?(parts) ->
        render(:at_time_x0, [format_time(hour, minute, second, options), hour], options)

      minute_range_in_one_hour?(parts) ->
        [from, to] = String.split(minute, "-", parts: 2)

        render(
          :every_minute_between_x0_and_x1,
          [
            format_time(hour, from, "", options),
            format_time(hour, to, "", options),
            hour,
            hour
          ],
          options
        )

      hours_at_one_minute?(parts) ->
        hours = String.split(hour, ",")
        times = join_times(Enum.map(hours, &format_time(&1, minute, "", options)), options)
        render(:at_time_x0, [times, hour], options)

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

  defp join_times(times, options) do
    {init, [last]} = Enum.split(times, -1)
    Enum.join(init, ", ") <> t(options, :space_and) <> " " <> last
  end

  defp seconds_description(parts, options) do
    segment(
      parts.second,
      %{
        all: t(options, :every_second),
        single: fn value, _form -> value end,
        increment: fn _divider -> :every_x0_seconds end,
        range: fn _range -> :seconds_x0_through_x1_past_the_minute end,
        format: fn _value -> :at_x0_seconds_past_the_minute end,
        bounds: {0, 59}
      },
      options
    )
  end

  defp minutes_description(parts, options) do
    segment(
      parts.minute,
      %{
        all: t(options, :every_minute),
        single: fn value, _form -> value end,
        increment: fn _divider -> :every_x0_minutes end,
        range: fn _range -> :minutes_x0_through_x1_past_the_hour end,
        format: fn
          "0" ->
            if String.contains?(parts.hour, "/") or parts.second != "",
              do: :on_the_hour,
              else: :every_hour

          _value ->
            :at_x0_minutes_past_the_hour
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
          all: t(options, :every_hour),
          single: fn value, _form ->
            index = Process.get(counter)
            Process.put(counter, index + 1)

            if {value, index} in range_ends and parts.minute != "0",
              do: format_time(value, "59", "", options),
              else: format_time(value, "0", "", options)
          end,
          increment: fn _divider -> :every_x0_hours end,
          range: fn _range -> :between_x0_and_x1 end,
          format: fn _value -> :at_x0 end,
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
        {description, 0} ->
          description

        {description, _index} ->
          t(options, :space_and) <> " " <> remove_leading_comma(description)
      end)
    else
      single_day_of_month(Enum.join(plain ++ special, ","), parts, options)
    end
  end

  # cRonstrue only accepts L-n items in a list. A nearest weekday is
  # described on its own in the same way.
  defp special_day?(item), do: item =~ ~r/^L-\d{1,2}$/ or item =~ ~r/W$/

  defp single_day_of_month("L", _parts, options),
    do: t(options, :comma_on_the_last_day_of_the_month)

  defp single_day_of_month("LW", _parts, options),
    do: t(options, :comma_on_the_last_weekday_of_the_month)

  defp single_day_of_month(expression, parts, options) do
    cond do
      expression == "1W" ->
        t(options, :comma_on_the_first_weekday_of_the_month)

      match = Regex.run(~r/^(\d{1,2})W$/, expression, capture: :all_but_first) ->
        render(:comma_on_the_weekday_nearest_day_x0_of_the_month, match, options)

      match = Regex.run(~r/L-(\d{1,2})/, expression, capture: :all_but_first) ->
        render(:comma_days_before_the_last_day_of_the_month, match, options)

      expression == "*" and parts.weekday != "*" ->
        ""

      true ->
        segment(
          expression,
          %{
            all: t(options, :comma_every_day),
            single: fn
              "L", _form -> t(options, :last_day)
              value, _form -> value
            end,
            increment: fn
              "1" -> :comma_every_day
              _divider -> :comma_every_x0_days
            end,
            range: fn _range -> :comma_between_day_x0_and_x1_of_the_month end,
            format: fn
              "L" -> :comma_on_the_last_day_of_the_month
              _value -> :comma_on_day_x0_of_the_month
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
        segment(expression, weekday_describers(options), options)
    end
  end

  defp weekday_describers(options) do
    %{
      all: t(options, :comma_every_day),
      single: fn value, _form -> weekday_name(value, options) end,
      increment: fn divider ->
        if String.to_integer(divider) == 1, do: "", else: :comma_every_x0_days_of_the_week
      end,
      range: fn _range -> :comma_x0_through_x1 end,
      format: &weekday_format/1,
      bounds: nil
    }
  end

  defp weekday_format(value) do
    cond do
      String.contains?(value, "#") -> :comma_on_the_x0_of_the_month
      String.contains?(value, "L") -> :comma_on_the_last_x0_of_the_month
      true -> :comma_only_on_x0
    end
  end

  defp describe_separately(items, other_items, parts, options) do
    day_of_week(Enum.join(items, ","), parts, options) <>
      t(options, :space_and) <>
      " " <> remove_leading_comma(day_of_week(Enum.join(other_items, ","), parts, options))
  end

  defp weekday_name(value, options) do
    case String.split(value, "#") do
      [weekday, n] ->
        render(:ordinal_x0, [n, weekday], options) <> " " <> day_name(weekday, options)

      [weekday] ->
        weekday |> String.replace("L", "") |> day_name(options)
    end
  end

  defp day_name(weekday, options), do: options.locale.day.(String.to_integer(weekday))

  defp month(parts, options) do
    segment(
      parts.month,
      %{
        all: "",
        single: fn value, _form -> options.locale.month.(String.to_integer(value)) end,
        increment: fn
          "1" -> ""
          _divider -> :comma_every_x0_months
        end,
        range: fn _range -> :comma_x0_through_x1 end,
        format: fn _value -> :comma_only_in_x0 end,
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
        increment: fn _divider -> :comma_every_x0_years end,
        range: fn _range -> :comma_year_x0_through_x1 end,
        format: fn _value -> :comma_only_in_year_x0 end,
        bounds: nil
      },
      options
    )
  end

  defp segment("", _describers, _options), do: ""
  defp segment("*", describers, _options), do: describers.all

  defp segment(expression, describers, options) do
    cond do
      String.contains?(expression, ",") ->
        list_segment(expression, describers, options)

      String.contains?(expression, "/") ->
        step_segment(expression, describers, options)

      String.contains?(expression, "-") ->
        range_segment(expression, describers, options)

      true ->
        render(
          describers.format.(expression),
          [describers.single.(expression, nil), expression],
          options
        )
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
        list_separator(index, count, options.locale.separators) <>
          list_item(item, index, step?, describers, item_describers, options)
      end)

    if step?,
      do: content,
      else: render(describers.format.(expression), [content, expression], options)
  end

  defp list_separator(0, _count, _separators), do: ""
  defp list_separator(1, 2, {two, _middle, _last}), do: two
  defp list_separator(index, count, {_two, _middle, last}) when index == count - 1, do: last
  defp list_separator(_index, _count, {_two, middle, _last}), do: middle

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
        do: %{item_describers | range: fn _range -> :x0_through_x1 end},
        else: item_describers

    description = segment(item, item_describers, options)
    if bare_range? or index > 0, do: remove_leading_comma(description), else: description
  end

  defp step_segment(expression, describers, options) do
    [start, divider] = String.split(expression, "/", parts: 2)
    description = render(describers.increment.(divider), [divider], options)

    description =
      cond do
        String.contains?(start, "-") ->
          range = range_segment(start, describers, options)

          if String.starts_with?(range, ","),
            do: description <> range,
            else: description <> ", " <> range

        not String.contains?(start, "*") ->
          value =
            start
            |> describers.format.()
            |> render([describers.single.(start, nil), start], options)
            |> remove_leading_comma()

          description <> render(:comma_starting_x0, [value], options)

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

  defp range_segment(expression, describers, options) do
    [from, to] = String.split(expression, "-", parts: 2)

    render(
      describers.range.(expression),
      [describers.single.(from, 1), describers.single.(to, 2), from, to],
      options
    )
  end

  defp t(options, key), do: options.locale.text.(key, [])

  defp render("", _values, _options), do: ""
  defp render(key, values, options) when is_atom(key), do: options.locale.text.(key, values)

  defp format_time(hour, minute, second, options) do
    options.locale.time.(String.to_integer(hour), String.to_integer(minute), second)
  end

  defp remove_leading_comma(", " <> description), do: description
  defp remove_leading_comma(description), do: description

  defp transform_verbosity(description, %{verbose: true}), do: description

  defp transform_verbosity(description, options) do
    [
      ", " <> t(options, :every_minute),
      ", " <> t(options, :every_hour),
      t(options, :comma_every_day)
    ]
    |> Enum.reduce(description, fn text, description ->
      String.replace(description, ~r/#{Regex.escape(text)}(?!\s*[\p{L}\p{N}])/u, "")
    end)
    |> String.replace(~r/, ?$/, "")
  end

  defp capitalize(description) do
    {first, rest} = String.split_at(description, 1)
    String.upcase(first) <> rest
  end
end
