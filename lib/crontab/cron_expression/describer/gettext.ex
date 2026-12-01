# SPDX-FileCopyrightText: 2026 Jonatan Männchen
#
# SPDX-License-Identifier: MIT

if Code.ensure_loaded?(Gettext) do
  defmodule Crontab.CronExpression.Describer.Interpolation do
    @moduledoc false

    # The messages are MessageFormat 2 templates, which localize formats with
    # the locale of the description. Gettext only finds the translation.

    @behaviour Gettext.Interpolation

    @impl Gettext.Interpolation
    def runtime_interpolate(message, _bindings), do: {:ok, message}

    @impl Gettext.Interpolation
    defmacro compile_interpolate(_translation_type, message, bindings) do
      quote do
        _bindings = unquote(bindings)
        {:ok, unquote(message)}
      end
    end

    @impl Gettext.Interpolation
    def message_format, do: "icu-format"
  end

  defmodule Crontab.CronExpression.Describer.Gettext do
    @moduledoc false

    use Gettext.Backend,
      otp_app: :crontab,
      interpolation: Crontab.CronExpression.Describer.Interpolation
  end

  defmodule Crontab.CronExpression.Describer.Translatable do
    @moduledoc false

    # Marks a message for `mix gettext.extract`. The key of the message is
    # its context, because two keys can share an English text but not a
    # translation.

    defmacro translatable(key, template) do
      context = Atom.to_string(key)

      quote do
        require Gettext.Macros

        {unquote(key),
         Gettext.Macros.dpgettext_noop_with_backend(
           Crontab.CronExpression.Describer.Gettext,
           "describer",
           unquote(context),
           unquote(template)
         )}
      end
    end
  end
else
  defmodule Crontab.CronExpression.Describer.Translatable do
    @moduledoc false

    defmacro translatable(key, template), do: {key, template}
  end
end
