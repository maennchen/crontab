# SPDX-FileCopyrightText: 2026 Jonatan Männchen
#
# SPDX-License-Identifier: MIT

defmodule Crontab.CronExpression.Compiled do
  @moduledoc false

  # A cron expression as bitsets and rules, for fast matching and searching.
  # Bit `n` of a field bitset is set when the value `n` matches. Compiling
  # takes time in proportion to the size of the expression. After that, no
  # operation depends on the size of the expression.

  import Bitwise

  alias Crontab.CronExpression

  @type rule :: :any | {non_neg_integer, [CronExpression.value()]}

  @type t :: %__MODULE__{
          extended: boolean,
          second: non_neg_integer,
          minute: non_neg_integer,
          hour: non_neg_integer,
          month: non_neg_integer,
          day: rule,
          weekday: rule,
          year: :any | non_neg_integer
        }

  @enforce_keys [:extended, :second, :minute, :hour, :month, :day, :weekday, :year]
  defstruct @enforce_keys

  @min_year 0
  @max_year 9999

  @spec compile(CronExpression.t()) :: t
  def compile(%CronExpression{} = expression) do
    %__MODULE__{
      extended: expression.extended,
      second: if(expression.extended, do: bits(expression.second, 0, 59), else: 1),
      minute: bits(expression.minute, 0, 59),
      hour: bits(expression.hour, 0, 23),
      month: bits(expression.month, 1, 12),
      day: day_rule(expression.day),
      weekday: weekday_rule(expression.weekday),
      year: if(:* in expression.year, do: :any, else: bits(expression.year, @min_year, @max_year))
    }
  end

  @spec matches?(t, Calendar.naive_datetime()) :: boolean
  def matches?(%__MODULE__{} = compiled, date) do
    (not compiled.extended or bit?(compiled.second, date.second)) and
      bit?(compiled.minute, date.minute) and
      bit?(compiled.hour, date.hour) and
      bit?(compiled.month, date.month) and
      year?(compiled.year, date.year) and
      bit?(days(compiled, date.year, date.month), date.day)
  end

  @spec impossible?(t) :: boolean
  def impossible?(%__MODULE__{} = compiled) do
    compiled.second == 0 or compiled.minute == 0 or compiled.hour == 0 or compiled.month == 0 or
      compiled.year == 0
  end

  @spec days(t, Calendar.year(), Calendar.month()) :: non_neg_integer
  def days(%__MODULE__{} = compiled, year, month) do
    last = Calendar.ISO.days_in_month(year, month)
    {first_weekday, 1, 7} = Calendar.ISO.day_of_week(year, month, 1, :monday)

    mask(1, last) &&& day_bits(compiled.day, last, first_weekday) &&&
      weekday_bits(compiled.weekday, last, first_weekday)
  end

  @spec year_from(t, integer, :next | :previous) :: Calendar.year() | nil
  def year_from(%__MODULE__{year: :any}, year, _direction) when year in @min_year..@max_year,
    do: year

  def year_from(%__MODULE__{year: :any}, _year, _direction), do: nil
  def year_from(%__MODULE__{year: years}, year, :next), do: next_bit(years, year)
  def year_from(%__MODULE__{year: years}, year, :previous), do: previous_bit(years, year)

  @spec next_bit(non_neg_integer, integer) :: non_neg_integer | nil
  def next_bit(bits, from) do
    case bits >>> from do
      0 -> nil
      shifted when (shifted &&& 1) == 1 -> from
      shifted -> from + bit_length(shifted &&& -shifted) - 1
    end
  end

  @spec previous_bit(non_neg_integer, integer) :: non_neg_integer | nil
  def previous_bit(_bits, from) when from < 0, do: nil

  def previous_bit(bits, from) do
    if bit?(bits, from) do
      from
    else
      case bits &&& mask(0, from) do
        0 -> nil
        masked -> bit_length(masked) - 1
      end
    end
  end

  defp bit_length(number) do
    <<first, _rest::binary>> = binary = :binary.encode_unsigned(number)
    (byte_size(binary) - 1) * 8 + byte_bit_length(first, 0)
  end

  defp byte_bit_length(0, acc), do: acc
  defp byte_bit_length(byte, acc), do: byte_bit_length(byte >>> 1, acc + 1)

  defp year?(:any, _year), do: true
  defp year?(years, year), do: year in @min_year..@max_year and bit?(years, year)

  defp bits(conditions, min, max) do
    Enum.reduce(conditions, 0, &(&2 ||| condition_bits(&1, min, max)))
  end

  defp condition_bits(:*, min, max), do: mask(min, max)

  defp condition_bits(number, min, max) when is_integer(number),
    do: if(number in min..max, do: 1 <<< number, else: 0)

  defp condition_bits({:-, from, to}, min, max) when from <= to,
    do: mask(max(from, min), min(to, max))

  defp condition_bits({:-, from, to}, min, max),
    do: mask(max(from, min), max) ||| mask(min, min(to, max))

  defp condition_bits({:/, :*, divider}, min, max), do: step(min, min, max, divider)

  defp condition_bits({:/, {:-, from, to}, divider}, min, max) when from <= to,
    do: step(from, max(from, min), min(to, max), divider)

  defp condition_bits({:/, {:-, from, to}, divider}, min, max),
    do: step(from, max(from, min), max, divider) ||| step(from, min, min(to, max), divider)

  defp mask(from, to) when from > to, do: 0
  defp mask(from, to), do: (1 <<< (to + 1)) - (1 <<< from)

  # The values from `low` to `high` that are a multiple of `divider` away
  # from `origin`. The sum of `count` bits that are `divider` apart is
  # (2^(count * divider) - 1) / (2^divider - 1). A divider larger than the
  # range never reaches the shift, so a huge divider costs nothing.
  defp step(origin, low, high, divider) when is_integer(divider) and divider > 0 do
    first = low + Integer.mod(origin - low, divider)

    cond do
      first > high ->
        0

      first + divider > high ->
        1 <<< first

      true ->
        count = div(high - first, divider) + 1
        div((1 <<< (count * divider)) - 1, (1 <<< divider) - 1) <<< first
    end
  end

  defp bit?(bits, value), do: (bits >>> value &&& 1) == 1

  defp step?(condition), do: match?({:/, _, _}, condition)

  defp plain?(condition),
    do: is_integer(condition) or match?({:-, _, _}, condition) or step?(condition)

  defp day_rule(conditions) do
    if :* in conditions do
      :any
    else
      {plain, specials} = Enum.split_with(conditions, &plain?/1)
      {bits(plain, 1, 31), Enum.uniq(specials)}
    end
  end

  # Bit 1 to 7 is Monday to Sunday. Sunday matches as 0 and as 7, except in
  # steps, which only see 7.
  defp weekday_rule(conditions) do
    if :* in conditions do
      :any
    else
      {plain, specials} = Enum.split_with(conditions, &plain?/1)
      {steps, values} = Enum.split_with(plain, &step?/1)
      step_bits = bits(steps, 0, 7)
      value_bits = bits(values, 0, 7)

      sunday? = bit?(value_bits, 0) or bit?(value_bits, 7) or bit?(step_bits, 7)
      sunday = if sunday?, do: 1 <<< 7, else: 0

      {((value_bits ||| step_bits) &&& mask(1, 6)) ||| sunday, Enum.uniq(specials)}
    end
  end

  defp day_bits(:any, last, _first_weekday), do: mask(1, last)

  defp day_bits({bits, specials}, last, first_weekday),
    do: Enum.reduce(specials, bits, &(&2 ||| day_special(&1, last, first_weekday)))

  defp day_special(:L, last, _first_weekday), do: 1 <<< last

  defp day_special({:offset, offset}, last, _first_weekday),
    do: if(last - offset >= 1, do: 1 <<< (last - offset), else: 0)

  defp day_special({:W, :L}, last, first_weekday), do: 1 <<< last_workday(last, first_weekday)

  defp day_special({:W, day}, last, first_weekday) when day in 1..31,
    do: 1 <<< nearest_workday(min(day, last), last, first_weekday)

  defp day_special({:W, _day}, _last, _first_weekday), do: 0

  defp weekday_bits(:any, last, _first_weekday), do: mask(1, last)

  defp weekday_bits({bits, specials}, last, first_weekday) do
    plain =
      Enum.reduce(1..last, 0, fn day, acc ->
        if bit?(bits, weekday_of(day, first_weekday)), do: acc ||| 1 <<< day, else: acc
      end)

    Enum.reduce(specials, plain, &(&2 ||| weekday_special(&1, last, first_weekday)))
  end

  defp weekday_special({:L, weekday}, last, first_weekday) when weekday in 0..7,
    do: 1 <<< (last - Integer.mod(weekday_of(last, first_weekday) - iso_weekday(weekday), 7))

  defp weekday_special({:"#", weekday, n}, last, first_weekday)
       when weekday in 0..7 and n in 1..5 do
    day = 1 + Integer.mod(iso_weekday(weekday) - first_weekday, 7) + 7 * (n - 1)
    if day <= last, do: 1 <<< day, else: 0
  end

  defp weekday_special({:L, _weekday}, _last, _first_weekday), do: 0
  defp weekday_special({:"#", _weekday, _n}, _last, _first_weekday), do: 0

  defp iso_weekday(0), do: 7
  defp iso_weekday(weekday) when weekday in 1..7, do: weekday

  defp weekday_of(day, first_weekday), do: rem(first_weekday - 1 + day - 1, 7) + 1

  defp last_workday(day, first_weekday) do
    if weekday_of(day, first_weekday) > 5, do: last_workday(day - 1, first_weekday), else: day
  end

  # A Saturday moves to Friday and a Sunday to Monday, but never out of the
  # month.
  defp nearest_workday(day, last, first_weekday) do
    case weekday_of(day, first_weekday) do
      7 when day < last -> day + 1
      7 -> day - 2
      6 when day > 1 -> day - 1
      6 -> day + 2
      _workday -> day
    end
  end
end
