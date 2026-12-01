# SPDX-FileCopyrightText: 2026 Jonatan Männchen
#
# SPDX-License-Identifier: MIT

if Code.ensure_loaded?(Localize) do
  defmodule Crontab.CronExpression.Describer.Localized do
    @moduledoc false

    # Describes in the languages of `priv/gettext` with localize, which
    # depends on gettext. The messages are in MessageFormat 2. A message gets
    # its values as `$x0` and `$x1`, and `$n` holds `$x0` as a number when it
    # is one, to select a plural form. Names of days and months, times and
    # lists come from CLDR.
    #
    # Some messages get more values, so that a message can select a form by
    # them, such as the gender of a weekday:
    #
    # * A message that describes one value or a list of a field gets the
    #   expression of the field as `$x1`, such as `0`, `5L` or `1,5`.
    # * The ordinal of a weekday gets the weekday as `$x1`, from `0` for
    #   Sunday.
    # * A range gets its ends as `$x2` and `$x3`, such as the hours of a
    #   range of times.
    # * A time gets its hours as `$x1`, such as `1` or `9,17`.

    alias Crontab.CronExpression.Describer.English
    alias Crontab.CronExpression.Describer.Gettext, as: Backend

    # Private use characters, which no list pattern of CLDR contains.
    @markers Enum.map([0xE000, 0xE001, 0xE002], &<<&1::utf8>>)

    @spec locale(Localize.LanguageTag.t()) :: map
    def locale(%Localize.LanguageTag{} = language_tag) do
      if Atom.to_string(language_tag.language) in Gettext.known_locales(Backend) do
        localized(language_tag, translations(Atom.to_string(language_tag.language)))
      else
        English.locale(ok!(Localize.Time.hour_format_from_locale(language_tag)) in [:h23, :h24])
      end
    end

    # A message without a translation keeps its English template.
    defp translations(gettext_locale) do
      Map.new(English.messages(), fn {key, template} ->
        case Backend.lgettext(gettext_locale, "describer", Atom.to_string(key), template, %{}) do
          {:ok, translation} -> {key, translation}
          {:default, template} -> {key, template}
        end
      end)
    end

    defp localized(language_tag, messages) do
      %{
        text: &text(messages, &1, &2, language_tag),
        day: &day(&1, language_tag),
        month: &ok!(Localize.Calendar.display_name(:month, &1, locale: language_tag)),
        time: &time(&1, &2, &3, language_tag),
        separators: separators(language_tag)
      }
    end

    defp text(messages, key, values, language_tag) do
      bindings =
        values
        |> Enum.with_index(fn value, index -> {"x#{index}", value} end)
        |> Map.new()
        |> put_number(values)

      messages
      |> Map.fetch!(key)
      |> Localize.Message.format(bindings, locale: language_tag, bidi: :none)
      |> ok!()
    end

    defp put_number(bindings, [first | _rest]) do
      case Integer.parse(first) do
        {number, ""} -> Map.put(bindings, "n", number)
        _not_a_number -> bindings
      end
    end

    defp put_number(bindings, []), do: bindings

    # The describer counts days from Sunday as 0, CLDR from Monday as 1.
    defp day(0, language_tag), do: day(7, language_tag)

    defp day(day, language_tag),
      do: ok!(Localize.Calendar.display_name(:day_of_week, day, locale: language_tag))

    # For a time without a date, the standard formats take the hour cycle of
    # the locale, so "en-GB" and "en-US-u-hc-h23" get a 24-hour clock.
    defp time(hour, minute, "", language_tag) do
      ok!(
        Localize.Time.to_string(%{hour: hour, minute: minute},
          locale: language_tag,
          format: :short
        )
      )
    end

    defp time(hour, minute, second, language_tag) do
      time = %{hour: hour, minute: minute, second: String.to_integer(second)}
      ok!(Localize.Time.to_string(time, locale: language_tag, format: :medium))
    end

    defp separators(language_tag) do
      [a, b, c] = @markers
      two = ok!(Localize.List.to_string([a, b], locale: language_tag))
      three = ok!(Localize.List.to_string([a, b, c], locale: language_tag))

      {between(two, a, b), between(three, a, b), between(three, b, c)}
    end

    defp between(text, from, to) do
      [_before, rest] = String.split(text, from, parts: 2)
      [separator, _after] = String.split(rest, to, parts: 2)
      separator
    end

    defp ok!({:ok, value}), do: value
    defp ok!({:error, error}), do: raise(error)
  end
end
