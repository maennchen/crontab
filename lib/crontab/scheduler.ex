# SPDX-FileCopyrightText: 2016 JOSHMARTIN GmbH
# SPDX-FileCopyrightText: 2016 Jonatan Männchen
# SPDX-FileCopyrightText: 2016 SK & T AG
# SPDX-FileCopyrightText: 2018 Kabie
# SPDX-FileCopyrightText: 2018 Mat Trudel
# SPDX-FileCopyrightText: 2021 Kian Meng Ang
# SPDX-FileCopyrightText: 2023 Louis Matthijssen
# SPDX-FileCopyrightText: 2025 Sergei Maximov
# SPDX-FileCopyrightText: 2025 shaolang
#
# SPDX-License-Identifier: MIT

defmodule Crontab.Scheduler do
  @moduledoc """
  This module provides the functionality to retrieve the next run date or the
  previous run date from a `%CronExpression{}`.

  The search finds the earliest (or latest) date that matches the expression.
  It stops when no date can match: an expression that matches no date in a
  full 400-year cycle of the calendar never matches.

  For a `DateTime`, the search uses the wall-clock time in its time zone. A
  wall-clock time that a daylight saving change skips never matches. A
  wall-clock time that occurs twice matches as set by the `on_ambiguity`
  option of the expression.
  """

  alias Crontab.CronExpression
  alias Crontab.CronExpression.Compiled
  alias Crontab.Scheduler.NotFoundError

  @type date :: DateTime.t() | NaiveDateTime.t()
  @type result :: {:ok, date} | {:error, NotFoundError.t()}

  # The Gregorian calendar repeats every 400 years: 146_097 days are exactly
  # 20_871 weeks.
  @calendar_cycle 400
  @all_residues Bitwise.bsl(1, @calendar_cycle) - 1

  # Time zone databases list explicit changes only for the coming decades.
  # More than this many years after the current year, all daylight saving
  # rules are calendar rules, which repeat every 400 years.
  @stable_after_years 100

  @typep memo :: %{failed: non_neg_integer, rejected: non_neg_integer, stable_year: integer}

  @naive_memo %{failed: 0, rejected: 0, stable_year: 10_000}
  @reboot "Special identifier @reboot is not supported."

  @doc """
  This function provides the functionality to retrieve the next run date from a
  `%Crontab.CronExpression{}`.

  ## Examples

      iex> Crontab.Scheduler.get_next_run_date(%Crontab.CronExpression{}, ~N[2002-01-13 23:00:07])
      {:ok, ~N[2002-01-13 23:01:00]}

      iex> Crontab.Scheduler.get_next_run_date(
      ...>   %Crontab.CronExpression{year: [{:/, :*, 9}]},
      ...>   ~N[2002-01-13 23:00:07]
      ...> )
      {:ok, ~N[2007-01-01 00:00:00]}

      iex> Crontab.Scheduler.get_next_run_date(%Crontab.CronExpression{reboot: true})
      ** (RuntimeError) Special identifier @reboot is not supported.

  """
  @spec get_next_run_date(CronExpression.t(), date) :: result
  def get_next_run_date(cron_expression, date \\ NaiveDateTime.utc_now())

  def get_next_run_date(%CronExpression{reboot: true}, _date), do: raise(@reboot)

  def get_next_run_date(%CronExpression{} = cron_expression, date),
    do: find(cron_expression, date, :next)

  @doc """
  This function provides the functionality to retrieve the next run date from a
  `%Crontab.CronExpression{}`.

  ### Examples

      iex> Crontab.Scheduler.get_next_run_date!(%Crontab.CronExpression{}, ~N[2002-01-13 23:00:07])
      ~N[2002-01-13 23:01:00]

      iex> Crontab.Scheduler.get_next_run_date!(
      ...>   %Crontab.CronExpression{year: [1990]},
      ...>   ~N[2002-01-13 23:00:07]
      ...> )
      ** (Crontab.Scheduler.NotFoundError) The cron expression "* * * * * 1990" matches no date after 2002-01-13 23:00:07.

      iex> Crontab.Scheduler.get_next_run_date!(
      ...>   %Crontab.CronExpression{year: [{:/, :*, 9}]},
      ...>   ~N[2002-01-13 23:00:07]
      ...> )
      ~N[2007-01-01 00:00:00]

      iex> Crontab.Scheduler.get_next_run_date!(%Crontab.CronExpression{reboot: true})
      ** (RuntimeError) Special identifier @reboot is not supported.

  """
  @spec get_next_run_date!(CronExpression.t(), date) :: date
  def get_next_run_date!(cron_expression, date \\ NaiveDateTime.utc_now())

  def get_next_run_date!(%CronExpression{reboot: true}, _date), do: raise(@reboot)

  def get_next_run_date!(%CronExpression{} = cron_expression, date) do
    case get_next_run_date(cron_expression, date) do
      {:ok, result} -> result
      {:error, error} -> raise error
    end
  end

  @doc """
  Find the next execution dates relative to a given date from a `%CronExpression{}`.

  ## Examples

      iex> Enum.take(
      ...>   Crontab.Scheduler.get_next_run_dates(
      ...>     %Crontab.CronExpression{extended: true},
      ...>     ~N[2016-12-17 00:00:00]
      ...>   ),
      ...>   3
      ...> )
      [
        ~N[2016-12-17 00:00:00],
        ~N[2016-12-17 00:00:01],
        ~N[2016-12-17 00:00:02]
      ]

      iex> Enum.take(
      ...>   Crontab.Scheduler.get_next_run_dates(
      ...>     %Crontab.CronExpression{},
      ...>     ~N[2016-12-17 00:00:00]
      ...>   ),
      ...>   3
      ...> )
      [
        ~N[2016-12-17 00:00:00],
        ~N[2016-12-17 00:01:00],
        ~N[2016-12-17 00:02:00]
      ]

      iex> Enum.take(
      ...>   Crontab.Scheduler.get_next_run_dates(
      ...>     %Crontab.CronExpression{
      ...>       year: [2017],
      ...>       month: [1],
      ...>       day: [1],
      ...>       hour: [0],
      ...>       minute: [1]
      ...>     },
      ...>     ~N[2016-12-17 00:00:00]
      ...>   ),
      ...>   3
      ...> )
      [~N[2017-01-01 00:01:00]]

      iex> Enum.take(Crontab.Scheduler.get_next_run_dates(%Crontab.CronExpression{reboot: true}), 3)
      ** (RuntimeError) Special identifier @reboot is not supported.

  """
  @spec get_next_run_dates(CronExpression.t(), date) :: Enumerable.t()
  def get_next_run_dates(cron_expression, date \\ NaiveDateTime.utc_now()),
    do: run_dates(cron_expression, date, :next)

  @doc """
  This function provides the functionality to retrieve the previous run date
  from a `%Crontab.CronExpression{}`.

  ## Examples

      iex> Crontab.Scheduler.get_previous_run_date(
      ...>   %Crontab.CronExpression{},
      ...>   ~N[2002-01-13 23:00:07]
      ...> )
      {:ok, ~N[2002-01-13 23:00:00]}

      iex> Crontab.Scheduler.get_previous_run_date(
      ...>   %Crontab.CronExpression{
      ...>     year: [{:/, :*, 9}]
      ...>   },
      ...>   ~N[2002-01-13 23:00:07]
      ...> )
      {:ok, ~N[1998-12-31 23:59:00]}

      iex> Crontab.Scheduler.get_previous_run_date(%Crontab.CronExpression{reboot: true})
      ** (RuntimeError) Special identifier @reboot is not supported.

  """
  @spec get_previous_run_date(CronExpression.t(), date) :: result
  def get_previous_run_date(cron_expression, date \\ NaiveDateTime.utc_now())

  def get_previous_run_date(%CronExpression{reboot: true}, _date), do: raise(@reboot)

  def get_previous_run_date(%CronExpression{} = cron_expression, date),
    do: find(cron_expression, date, :previous)

  @doc """
  This function provides the functionality to retrieve the previous run date
  from a `%Crontab.CronExpression{}`.

  ## Examples

      iex> Crontab.Scheduler.get_previous_run_date!(
      ...>   %Crontab.CronExpression{},
      ...>   ~N[2002-01-13 23:00:07]
      ...> )
      ~N[2002-01-13 23:00:00]

      iex> Crontab.Scheduler.get_previous_run_date!(
      ...>   %Crontab.CronExpression{year: [2100]},
      ...>   ~N[2002-01-13 23:00:07]
      ...> )
      ** (Crontab.Scheduler.NotFoundError) The cron expression "* * * * * 2100" matches no date before 2002-01-13 23:00:07.

      iex> Crontab.Scheduler.get_previous_run_date!(
      ...>   %Crontab.CronExpression{
      ...>     year: [{:/, :*, 9}]
      ...>   },
      ...>   ~N[2002-01-13 23:00:07]
      ...> )
      ~N[1998-12-31 23:59:00]

      iex> Crontab.Scheduler.get_previous_run_date!(%Crontab.CronExpression{reboot: true})
      ** (RuntimeError) Special identifier @reboot is not supported.

  """
  @spec get_previous_run_date!(CronExpression.t(), date) :: date
  def get_previous_run_date!(cron_expression, date \\ NaiveDateTime.utc_now())

  def get_previous_run_date!(%CronExpression{reboot: true}, _date), do: raise(@reboot)

  def get_previous_run_date!(%CronExpression{} = cron_expression, date) do
    case get_previous_run_date(cron_expression, date) do
      {:ok, result} -> result
      {:error, error} -> raise error
    end
  end

  @doc """
  Find the previous n execution dates relative to a given date from a `%CronExpression{}`.

  ## Examples

      iex> Enum.take(
      ...>   Crontab.Scheduler.get_previous_run_dates(
      ...>     %Crontab.CronExpression{extended: true},
      ...>     ~N[2016-12-17 00:00:00]
      ...>   ),
      ...>   3
      ...> )
      [
        ~N[2016-12-17 00:00:00],
        ~N[2016-12-16 23:59:59],
        ~N[2016-12-16 23:59:58]
      ]

      iex> Enum.take(
      ...>   Crontab.Scheduler.get_previous_run_dates(
      ...>     %Crontab.CronExpression{},
      ...>     ~N[2016-12-17 00:00:00]
      ...>   ),
      ...>   3
      ...> )
      [
        ~N[2016-12-17 00:00:00],
        ~N[2016-12-16 23:59:00],
        ~N[2016-12-16 23:58:00]
      ]

      iex> Enum.take(
      ...>   Crontab.Scheduler.get_previous_run_dates(
      ...>     %Crontab.CronExpression{
      ...>       year: [2017],
      ...>       month: [1],
      ...>       day: [1],
      ...>       hour: [0],
      ...>       minute: [1]
      ...>     },
      ...>     ~N[2016-12-17 00:00:00]
      ...>   ),
      ...>   3
      ...> )
      []

      iex> Enum.take(
      ...>   Crontab.Scheduler.get_previous_run_dates(%Crontab.CronExpression{reboot: true}),
      ...>   3
      ...> )
      ** (RuntimeError) Special identifier @reboot is not supported.

  """
  @spec get_previous_run_dates(CronExpression.t(), date) :: Enumerable.t()
  def get_previous_run_dates(cron_expression, date \\ NaiveDateTime.utc_now()),
    do: run_dates(cron_expression, date, :previous)

  @spec run_dates(CronExpression.t(), date, :next | :previous) :: Enumerable.t()
  defp run_dates(%CronExpression{reboot: true}, _date, _direction), do: raise(@reboot)

  defp run_dates(%CronExpression{} = cron_expression, date, direction) do
    Stream.unfold(date, fn from ->
      case find(cron_expression, from, direction) do
        {:ok, found} -> {found, add(found, step(direction) * unit(cron_expression.extended))}
        {:error, _reason} -> nil
      end
    end)
  end

  @spec find(CronExpression.t(), date, :next | :previous) :: result
  defp find(%CronExpression{} = cron_expression, date, direction) do
    compiled = Compiled.compile(cron_expression)
    start = round(date, cron_expression.extended, direction)

    case search_from(compiled, start, cron_expression.on_ambiguity, direction) do
      nil ->
        {:error,
         NotFoundError.exception(
           cron_expression: cron_expression,
           date: date,
           direction: direction
         )}

      found ->
        {:ok, found}
    end
  end

  @spec search_from(Compiled.t(), date, [CronExpression.ambiguity_opt()], :next | :previous) ::
          date | nil
  defp search_from(compiled, %NaiveDateTime{} = start, _ambiguity_opts, direction) do
    {found, _memo} = search(compiled, start, direction, @naive_memo)
    found
  end

  defp search_from(compiled, %DateTime{} = start, ambiguity_opts, direction) do
    wall = DateTime.to_naive(start)

    case {DateTime.from_naive(wall, start.time_zone), direction} do
      {{:ambiguous, ^start, later}, :next} ->
        search_repeated(
          compiled,
          start,
          wall,
          offset(start) - offset(later),
          ambiguity_opts,
          :next
        )

      {{:ambiguous, earlier, ^start}, :previous} ->
        search_repeated(
          compiled,
          start,
          wall,
          offset(earlier) - offset(start),
          ambiguity_opts,
          :previous
        )

      {_resolution, _direction} ->
        search_zoned(compiled, start, wall, ambiguity_opts, direction, {new_memo(), wall.year})
    end
  end

  # A repeated hour runs twice: first with the earlier offset, then with the
  # later one. In wall-clock order the two runs mix, so a start inside the
  # repeated hour goes through the runs in their real order. Forwards from
  # the first run: the rest of the first run, the whole second run, then the
  # time after the repeated hour. Backwards from the second run: the same in
  # reverse.
  @spec search_repeated(
          Compiled.t(),
          DateTime.t(),
          NaiveDateTime.t(),
          pos_integer,
          [CronExpression.ambiguity_opt()],
          :next | :previous
        ) :: DateTime.t() | nil
  defp search_repeated(compiled, start, wall, length, ambiguity_opts, direction) do
    zone = start.time_zone
    signed_unit = step(direction) * unit(compiled.extended)
    near_edge = window_edge(zone, wall, length, -signed_unit)
    far_edge = window_edge(zone, wall, length, signed_unit)

    {current_run, other_run} =
      if direction == :next, do: {:prior, :subsequent}, else: {:subsequent, :prior}

    find_in_window(compiled, zone, wall, far_edge, current_run, ambiguity_opts, direction) ||
      find_in_window(compiled, zone, near_edge, far_edge, other_run, ambiguity_opts, direction) ||
      search_zoned(
        compiled,
        start,
        NaiveDateTime.add(far_edge, signed_unit),
        ambiguity_opts,
        direction,
        {new_memo(), wall.year}
      )
  end

  defp find_in_window(compiled, zone, from, edge, run, ambiguity_opts, direction) do
    with true <- run in ambiguity_opts,
         {%NaiveDateTime{} = wall, _memo} <- search(compiled, from, direction, new_memo()),
         true <- within?(wall, edge, direction),
         {:ambiguous, earlier, later} <- DateTime.from_naive(wall, zone) do
      if run == :prior, do: earlier, else: later
    else
      false -> nil
      {nil, _memo} -> nil
      {:ok, _date} -> nil
      {:gap, _before, _after} -> nil
    end
  end

  defp within?(wall, edge, :next), do: NaiveDateTime.compare(wall, edge) != :gt
  defp within?(wall, edge, :previous), do: NaiveDateTime.compare(wall, edge) != :lt

  # Every retry jumps over a whole gap or a whole repeated hour, so the
  # number of retries depends on the number of daylight saving changes, not
  # on the length of a change. `last_year` is the year of the last rejected
  # wall-clock time. When the search moves on to another year, no wall-clock
  # time of `last_year` matched.
  @spec search_zoned(
          Compiled.t(),
          DateTime.t(),
          NaiveDateTime.t(),
          [CronExpression.ambiguity_opt()],
          :next | :previous,
          {memo, integer}
        ) :: DateTime.t() | nil
  defp search_zoned(compiled, start, wall_from, ambiguity_opts, direction, {memo, last_year}) do
    case search(compiled, wall_from, direction, memo) do
      {nil, _memo} ->
        nil

      {wall, memo} ->
        memo = if wall.year == last_year, do: memo, else: reject_year(memo, last_year, start)
        resolution = DateTime.from_naive(wall, start.time_zone)

        case pick(resolution, start, ambiguity_opts, direction) do
          %DateTime{} = found ->
            found

          nil ->
            next_wall = skip(resolution, wall, start.time_zone, compiled.extended, direction)
            search_zoned(compiled, start, next_wall, ambiguity_opts, direction, {memo, wall.year})
        end
    end
  end

  defp reject_year(memo, year, start) do
    if year > memo.stable_year and year != DateTime.to_naive(start).year,
      do: %{memo | rejected: Bitwise.bor(memo.rejected, Bitwise.bsl(1, residue(year)))},
      else: memo
  end

  defp skip({:gap, _before, gap_end}, _wall, _zone, extended, :next),
    do: round(DateTime.to_naive(gap_end), extended, :next)

  defp skip({:gap, gap_start, _after}, _wall, _zone, extended, :previous),
    do: truncate(DateTime.to_naive(gap_start), extended)

  defp skip({:ambiguous, earlier, later}, wall, zone, extended, direction) do
    signed_unit = step(direction) * unit(extended)
    edge = window_edge(zone, wall, offset(earlier) - offset(later), signed_unit)
    NaiveDateTime.add(edge, signed_unit)
  end

  defp skip({:ok, _date}, wall, _zone, extended, direction),
    do: NaiveDateTime.add(wall, step(direction) * unit(extended))

  # The last wall-clock time in the direction of `signed_unit` that is still
  # in the same repeated hour as `wall`. A repeated hour is `length` seconds
  # long. When `wall` is the first time of the repeated hour, the last time is
  # `length` away, which three lookups confirm. Otherwise a binary search
  # finds it with about 12 lookups for an hour of seconds.
  @spec window_edge(Calendar.time_zone(), NaiveDateTime.t(), pos_integer, integer) ::
          NaiveDateTime.t()
  defp window_edge(zone, wall, length, signed_unit) do
    unit = abs(signed_unit)
    steps = div(length + unit - 1, unit)
    far = NaiveDateTime.add(wall, (steps - 1) * signed_unit)

    if rem(length, unit) == 0 and not ambiguous?(zone, NaiveDateTime.add(wall, -signed_unit)) and
         ambiguous?(zone, far) and not ambiguous?(zone, NaiveDateTime.add(far, signed_unit)) do
      far
    else
      NaiveDateTime.add(wall, last_inside(zone, wall, signed_unit, 0, steps) * signed_unit)
    end
  end

  defp ambiguous?(zone, wall),
    do: match?({:ambiguous, _earlier, _later}, DateTime.from_naive(wall, zone))

  defp last_inside(_zone, _wall, _signed_unit, inside, outside) when outside - inside <= 1,
    do: inside

  defp last_inside(zone, wall, signed_unit, inside, outside) do
    middle = div(inside + outside, 2)

    if ambiguous?(zone, NaiveDateTime.add(wall, middle * signed_unit)),
      do: last_inside(zone, wall, signed_unit, middle, outside),
      else: last_inside(zone, wall, signed_unit, inside, middle)
  end

  @spec pick(
          {:ok, DateTime.t()}
          | {:ambiguous, DateTime.t(), DateTime.t()}
          | {:gap, DateTime.t(), DateTime.t()}
          | {:error, term},
          DateTime.t(),
          [CronExpression.ambiguity_opt()],
          :next | :previous
        ) :: DateTime.t() | nil
  defp pick({:ok, candidate}, start, _ambiguity_opts, direction),
    do: if(reached?(candidate, start, direction), do: candidate)

  defp pick({:ambiguous, earlier, later}, start, ambiguity_opts, direction) do
    [{:prior, earlier}, {:subsequent, later}]
    |> Enum.filter(fn {option, candidate} ->
      option in ambiguity_opts and reached?(candidate, start, direction)
    end)
    |> Enum.map(fn {_option, candidate} -> candidate end)
    |> then(fn candidates ->
      if(direction == :next, do: List.first(candidates), else: List.last(candidates))
    end)
  end

  defp pick({:gap, _before, _after}, _start, _ambiguity_opts, _direction), do: nil

  defp pick({:error, reason}, start, _ambiguity_opts, _direction) do
    raise ArgumentError,
          "Can't resolve a date in time zone #{start.time_zone}: #{inspect(reason)}"
  end

  defp reached?(candidate, start, :next), do: DateTime.compare(candidate, start) != :lt
  defp reached?(candidate, start, :previous), do: DateTime.compare(candidate, start) != :gt

  defp offset(%DateTime{utc_offset: utc_offset, std_offset: std_offset}),
    do: utc_offset + std_offset

  @spec search(Compiled.t(), NaiveDateTime.t(), :next | :previous, memo) ::
          {NaiveDateTime.t() | nil, memo}
  defp search(compiled, start, direction, memo) do
    if Compiled.impossible?(compiled),
      do: {nil, memo},
      else:
        years(
          compiled,
          start,
          direction,
          Compiled.year_from(compiled, start.year, direction),
          memo
        )
  end

  # `memo.failed` has a bit for each year modulo 400 where no date matched.
  # The calendar repeats every 400 years, so the search looks at each of
  # these years at most once and stops when all 400 have failed.
  #
  # `memo.rejected` has a bit for each year modulo 400 where all matching
  # dates fell into a daylight saving change. It only applies after
  # `memo.stable_year`, where the rules of a time zone repeat with the
  # calendar.
  defp years(_compiled, _start, _direction, nil, memo), do: {nil, memo}

  defp years(_compiled, _start, _direction, _year, %{failed: @all_residues} = memo),
    do: {nil, memo}

  defp years(compiled, start, direction, year, memo) do
    if year > memo.stable_year and Bitwise.bor(memo.failed, memo.rejected) == @all_residues,
      do: after_stable_cycle(compiled, start, direction, memo),
      else: search_year(compiled, start, direction, year, memo)
  end

  # All years after `memo.stable_year` repeat a year that matched nothing. A
  # search forwards ends. A search backwards continues before the stable
  # years.
  defp after_stable_cycle(_compiled, _start, :next, memo), do: {nil, memo}

  defp after_stable_cycle(compiled, start, :previous, memo) do
    year = Compiled.year_from(compiled, memo.stable_year, :previous)
    years(compiled, start, :previous, year, memo)
  end

  defp search_year(compiled, start, direction, year, memo) do
    next_year = Compiled.year_from(compiled, year + step(direction), direction)

    cond do
      year != start.year and failed?(memo, year) ->
        years(compiled, start, direction, next_year, memo)

      found = months(compiled, start, direction, year, first_month(start, year, direction)) ->
        {found, memo}

      year == start.year ->
        years(compiled, start, direction, next_year, memo)

      true ->
        failed = Bitwise.bor(memo.failed, Bitwise.bsl(1, residue(year)))
        years(compiled, start, direction, next_year, %{memo | failed: failed})
    end
  end

  defp failed?(memo, year) do
    bits =
      if year > memo.stable_year, do: Bitwise.bor(memo.failed, memo.rejected), else: memo.failed

    Bitwise.band(Bitwise.bsr(bits, residue(year)), 1) == 1
  end

  defp residue(year), do: Integer.mod(year, @calendar_cycle)

  # A search without a time zone never rejects a year, so it needs no
  # stable year and no clock.
  defp new_memo,
    do: %{failed: 0, rejected: 0, stable_year: Date.utc_today().year + @stable_after_years}

  defp first_month(start, year, direction),
    do: if(year == start.year, do: start.month, else: first(direction, 1, 12))

  defp months(compiled, start, direction, year, from) do
    with month when is_integer(month) <- bit(compiled.month, from, direction) do
      days = Compiled.days(compiled, year, month)
      last = Calendar.ISO.days_in_month(year, month)

      from_day =
        if {year, month} == {start.year, start.month},
          do: start.day,
          else: first(direction, 1, last)

      case days(compiled, start, direction, {year, month}, days, from_day) do
        nil -> months(compiled, start, direction, year, month + step(direction))
        found -> found
      end
    end
  end

  defp days(compiled, start, direction, {year, month}, days, from) do
    with day when is_integer(day) <- bit(days, from, direction) do
      same_day = {year, month, day} == {start.year, start.month, start.day}
      from_hour = if same_day, do: start.hour, else: first(direction, 0, 23)

      case hours(compiled, start, direction, {year, month, day}, same_day, from_hour) do
        nil -> days(compiled, start, direction, {year, month}, days, day + step(direction))
        found -> found
      end
    end
  end

  defp hours(compiled, start, direction, date, same_day, from) do
    with hour when is_integer(hour) <- bit(compiled.hour, from, direction) do
      same_hour = same_day and hour == start.hour
      from_minute = if same_hour, do: start.minute, else: first(direction, 0, 59)

      case minutes(compiled, start, direction, {date, hour}, same_hour, from_minute) do
        nil -> hours(compiled, start, direction, date, same_day, hour + step(direction))
        found -> found
      end
    end
  end

  defp minutes(
         compiled,
         start,
         direction,
         {{year, month, day}, hour} = date_hour,
         same_hour,
         from
       ) do
    with minute when is_integer(minute) <- bit(compiled.minute, from, direction) do
      from_second =
        if same_hour and minute == start.minute, do: start.second, else: first(direction, 0, 59)

      case bit(compiled.second, from_second, direction) do
        nil -> minutes(compiled, start, direction, date_hour, same_hour, minute + step(direction))
        second -> NaiveDateTime.new!(year, month, day, hour, minute, second)
      end
    end
  end

  defp bit(bits, from, :next), do: Compiled.next_bit(bits, from)
  defp bit(bits, from, :previous), do: Compiled.previous_bit(bits, from)

  defp first(:next, min, _max), do: min
  defp first(:previous, _min, max), do: max

  defp step(:next), do: 1
  defp step(:previous), do: -1

  defp unit(true), do: 1
  defp unit(false), do: 60

  # A search forwards starts at the next full minute (or second). A search
  # backwards starts at the current one.
  @spec round(date, boolean, :next | :previous) :: date
  defp round(date, extended, :previous), do: truncate(date, extended)

  defp round(date, extended, :next) do
    truncated = truncate(date, extended)
    if compare(truncated, date) == :lt, do: add(truncated, unit(extended)), else: truncated
  end

  defp truncate(date, true), do: %{date | microsecond: {0, 0}}
  defp truncate(date, false), do: %{date | second: 0, microsecond: {0, 0}}

  defp add(%NaiveDateTime{} = date, seconds), do: NaiveDateTime.add(date, seconds)
  defp add(%DateTime{} = date, seconds), do: DateTime.add(date, seconds)

  defp compare(%NaiveDateTime{} = left, right), do: NaiveDateTime.compare(left, right)
  defp compare(%DateTime{} = left, right), do: DateTime.compare(left, right)
end
