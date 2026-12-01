# SPDX-FileCopyrightText: 2026 Jonatan Männchen
#
# SPDX-License-Identifier: MIT

if Code.ensure_loaded?(Localize) do
  defmodule Crontab.CronExpression.DescriberLocalizedTest do
    @moduledoc false

    use ExUnit.Case, async: true

    alias Crontab.CronExpression.Describer
    alias Crontab.CronExpression.Describer.English
    alias Crontab.CronExpression.Describer.Gettext, as: Backend
    alias Crontab.CronExpression.Parser

    # {expression, extended, description}
    @german [
      {"* * * * *", false, "Jede Minute"},
      {"* * * * * *", true, "Jede Sekunde"},
      {"*/5 * * * *", false, "Alle 5 Minuten"},
      {"5/15 * * * *", false, "Alle 15 Minuten, beginnend bei Minute 5"},
      {"30 6,14,16 * * *", false, "Um 06:30, 14:30 und 16:30"},
      {"0-10 11 * * *", false, "Jede Minute zwischen 11:00 und 11:10"},
      {"0 9-17 * * 1-5", false, "Jede Stunde, zwischen 09:00 und 17:00, Montag bis Freitag"},
      {"*/15 9-17 * * 1-5", false, "Alle 15 Minuten, zwischen 09:00 und 17:59, Montag bis Freitag"},
      {"0 18 * * 0", false, "Um 18:00, nur am Sonntag"},
      {"0 0 1,15 * *", false, "Um 00:00, am Tag 1 und 15 des Monats"},
      {"0 0 L * *", false, "Um 00:00, am letzten Tag des Monats"},
      {"0 0 LW * *", false, "Um 00:00, am letzten Werktag des Monats"},
      {"0 0 1W * *", false, "Um 00:00, am ersten Werktag des Monats"},
      {"0 0 15W * *", false, "Um 00:00, am nächstgelegenen Werktag zum 15. des Monats"},
      {"0 0 L-1 * *", false, "Um 00:00, 1 Tag vor dem letzten Tag des Monats"},
      {"0 0 L-3 * *", false, "Um 00:00, 3 Tage vor dem letzten Tag des Monats"},
      {"0 0 15,L * *", false, "Um 00:00, am Tag 15 und am letzten Tag des Monats"},
      {"0 0 5/8 * *", false, "Um 00:00, alle 8 Tage, beginnend am Tag 5 des Monats"},
      {"0 0 10-20 * *", false, "Um 00:00, zwischen dem 10. und dem 20. des Monats"},
      {"0 0 * * 5L", false, "Um 00:00, am letzten Freitag des Monats"},
      {"0 0 * * 1#2", false, "Um 00:00, am zweiten Montag des Monats"},
      {"0 0 * * 1,5L", false, "Um 00:00, nur am Montag und am letzten Freitag des Monats"},
      {"0 0 * * */2", false, "Um 00:00, alle 2 Tage der Woche"},
      {"0 0 1 */3 *", false, "Um 00:00, am Tag 1 des Monats, alle 3 Monate"},
      {"0 0 1 1-6 *", false, "Um 00:00, am Tag 1 des Monats, Januar bis Juni"},
      {"0 0 1 1 * 2030,2032", false, "Um 00:00, am Tag 1 des Monats, nur im Januar, nur im Jahr 2030 und 2032"},
      {"0 0 1 1 * */2", false, "Um 00:00, am Tag 1 des Monats, nur im Januar, alle 2 Jahre"},
      {"30 15 10 * * *", true, "Um 10:15:30"},
      {"5-10 * * * * *", true, "Sekunden 5 bis 10"},
      {"0 */2 * * *", false, "Zur vollen Stunde, alle 2 Stunden"},
      {"0 0 31 * 2", false, "Um 00:00, am Tag 31 des Monats, nur am Dienstag"},
      {"@reboot", false, "Einmal beim Start"}
    ]

    for {expression, extended, description} <- @german do
      test "#{expression} in German" do
        cron_expression = Parser.parse!(unquote(expression), unquote(extended))
        assert Describer.describe(cron_expression, locale: :de) == unquote(description)
      end
    end

    @translations [
      da: [
        {"*/5 * * * *", "Hvert 5. minut"},
        {"30 6,14,16 * * *", "Kl. 06.30, 14.30 og 16.30"},
        {"0 9-17 * * 1-5", "Hver time, mellem 09.00 og 17.00, mandag til fredag"},
        {"0 18 * * 0", "Kl. 18.00, kun søndag"},
        {"0 0 * * 0#1", "Kl. 00.00, den første søndag i måneden"},
        {"0 0 * * 6L", "Kl. 00.00, den sidste lørdag i måneden"},
        {"0 0 L-1 * *", "Kl. 00.00, 1 dag før den sidste dag i måneden"},
        {"0 0 1 1 * 2030-2040", "Kl. 00.00, på dag 1 i måneden, kun i januar, 2030 til 2040"},
        {"0 1 * * *", "Kl. 01.00"},
        {"*/5 1-3 * * *", "Hvert 5. minut, mellem 01.00 og 03.59"},
        {"0 0 * * 1-3,5", "Kl. 00.00, kun mandag til onsdag og fredag"},
        {"@reboot", "Kør én gang, ved opstart"}
      ],
      es: [
        {"*/5 * * * *", "Cada 5 minutos"},
        {"30 6,14,16 * * *", "A las 6:30, 14:30 y 16:30"},
        {"0 9-17 * * 1-5", "Cada hora, entre las 9:00 y las 17:00, de lunes a viernes"},
        {"0 18 * * 0", "A las 18:00, solo el domingo"},
        {"0 0 * * 0#1", "A las 0:00, el primer domingo del mes"},
        {"0 0 * * 6L", "A las 0:00, el último sábado del mes"},
        {"0 0 L-1 * *", "A las 0:00, 1 día antes del último día del mes"},
        {"0 0 1 1 * 2030-2040", "A las 0:00, el día 1 del mes, solo en enero, de 2030 a 2040"},
        {"0 1 * * *", "A la 1:00"},
        {"*/5 1-3 * * *", "Cada 5 minutos, entre la 1:00 y las 3:59"},
        {"0 0 * * 1-3,5", "A las 0:00, solo el lunes a miércoles y viernes"},
        {"@reboot", "Ejecutar una vez, al iniciar"}
      ],
      fr: [
        {"*/5 * * * *", "Toutes les 5 minutes"},
        {"30 6,14,16 * * *", "À 06:30, 14:30 et 16:30"},
        {"0 9-17 * * 1-5", "Toutes les heures, de 09:00 à 17:00, de lundi à vendredi"},
        {"0 18 * * 0", "À 18:00, uniquement le dimanche"},
        {"0 0 * * 0#1", "À 00:00, le premier dimanche du mois"},
        {"0 0 * * 6L", "À 00:00, le dernier samedi du mois"},
        {"0 0 L-1 * *", "À 00:00, 1 jour avant le dernier jour du mois"},
        {"0 0 1 1 * 2030-2040", "À 00:00, le 1er du mois, uniquement en janvier, de 2030 à 2040"},
        {"0 1 * * *", "À 01:00"},
        {"*/5 1-3 * * *", "Toutes les 5 minutes, de 01:00 à 03:59"},
        {"0 0 * * 1-3,5", "À 00:00, uniquement le lundi–mercredi et vendredi"},
        {"@reboot", "Exécuter une fois, au démarrage"}
      ],
      it: [
        {"*/5 * * * *", "Ogni 5 minuti"},
        {"30 6,14,16 * * *", "Alle 06:30, 14:30 e 16:30"},
        {"0 9-17 * * 1-5", "Ogni ora, tra le 09:00 e le 17:00, da lunedì a venerdì"},
        {"0 18 * * 0", "Alle 18:00, solo di domenica"},
        {"0 0 * * 0#1", "Alle 00:00, la prima domenica del mese"},
        {"0 0 * * 6L", "Alle 00:00, l'ultimo sabato del mese"},
        {"0 0 L-1 * *", "Alle 00:00, 1 giorno prima dell'ultimo giorno del mese"},
        {"0 0 1 1 * 2030-2040", "Alle 00:00, il giorno 1 del mese, solo a gennaio, dal 2030 al 2040"},
        {"0 1 * * *", "Alle 01:00"},
        {"*/5 1-3 * * *", "Ogni 5 minuti, tra le 01:00 e le 03:59"},
        {"0 0 * * 1-3,5", "Alle 00:00, solo di lunedì–mercoledì e venerdì"},
        {"@reboot", "Esegui una volta, all'avvio"}
      ],
      nb: [
        {"*/5 * * * *", "Hvert 5. minutt"},
        {"30 6,14,16 * * *", "Kl. 06:30, 14:30 og 16:30"},
        {"0 9-17 * * 1-5", "Hver time, mellom 09:00 og 17:00, mandag til fredag"},
        {"0 18 * * 0", "Kl. 18:00, kun søndag"},
        {"0 0 * * 0#1", "Kl. 00:00, første søndag i måneden"},
        {"0 0 * * 6L", "Kl. 00:00, siste lørdag i måneden"},
        {"0 0 L-1 * *", "Kl. 00:00, 1 dag før siste dag i måneden"},
        {"0 0 1 1 * 2030-2040", "Kl. 00:00, på dag 1 i måneden, kun i januar, 2030 til 2040"},
        {"0 1 * * *", "Kl. 01:00"},
        {"*/5 1-3 * * *", "Hvert 5. minutt, mellom 01:00 og 03:59"},
        {"0 0 * * 1-3,5", "Kl. 00:00, kun mandag til onsdag og fredag"},
        {"@reboot", "Kjør én gang, ved oppstart"}
      ],
      nl: [
        {"*/5 * * * *", "Elke 5 minuten"},
        {"30 6,14,16 * * *", "Om 06:30, 14:30 en 16:30"},
        {"0 9-17 * * 1-5", "Elk uur, tussen 09:00 en 17:00, maandag tot en met vrijdag"},
        {"0 18 * * 0", "Om 18:00, alleen op zondag"},
        {"0 0 * * 0#1", "Om 00:00, op de eerste zondag van de maand"},
        {"0 0 * * 6L", "Om 00:00, op de laatste zaterdag van de maand"},
        {"0 0 L-1 * *", "Om 00:00, 1 dag voor de laatste dag van de maand"},
        {"0 0 1 1 * 2030-2040", "Om 00:00, op dag 1 van de maand, alleen in januari, 2030 tot en met 2040"},
        {"0 1 * * *", "Om 01:00"},
        {"*/5 1-3 * * *", "Elke 5 minuten, tussen 01:00 en 03:59"},
        {"0 0 * * 1-3,5", "Om 00:00, alleen op maandag tot en met woensdag en vrijdag"},
        {"@reboot", "Eenmaal uitvoeren, bij het opstarten"}
      ],
      pt: [
        {"*/5 * * * *", "A cada 5 minutos"},
        {"30 6,14,16 * * *", "Às 06:30, 14:30 e 16:30"},
        {"0 9-17 * * 1-5", "A cada hora, entre 09:00 e 17:00, de segunda-feira a sexta-feira"},
        {"0 18 * * 0", "Às 18:00, somente no domingo"},
        {"0 0 * * 0#1", "Às 00:00, no primeiro domingo do mês"},
        {"0 0 * * 6L", "Às 00:00, no último sábado do mês"},
        {"0 0 L-1 * *", "Às 00:00, 1 dia antes do último dia do mês"},
        {"0 0 1 1 * 2030-2040", "Às 00:00, no dia 1 do mês, somente em janeiro, de 2030 a 2040"},
        {"0 1 * * *", "À 01:00"},
        {"*/5 1-3 * * *", "A cada 5 minutos, entre 01:00 e 03:59"},
        {"0 0 * * 1-3,5", "Às 00:00, somente segunda-feira a quarta-feira e sexta-feira"},
        {"@reboot", "Executar uma vez, na inicialização"}
      ],
      sv: [
        {"*/5 * * * *", "Var 5:e minut"},
        {"30 6,14,16 * * *", "Kl. 06:30, 14:30 och 16:30"},
        {"0 9-17 * * 1-5", "Varje timme, mellan 09:00 och 17:00, måndag till fredag"},
        {"0 18 * * 0", "Kl. 18:00, endast söndag"},
        {"0 0 * * 0#1", "Kl. 00:00, på månadens första söndag"},
        {"0 0 * * 6L", "Kl. 00:00, på månadens sista lördag"},
        {"0 0 L-1 * *", "Kl. 00:00, 1 dag före månadens sista dag"},
        {"0 0 1 1 * 2030-2040", "Kl. 00:00, den 1 i månaden, endast i januari, 2030 till 2040"},
        {"0 1 * * *", "Kl. 01:00"},
        {"*/5 1-3 * * *", "Var 5:e minut, mellan 01:00 och 03:59"},
        {"0 0 * * 1-3,5", "Kl. 00:00, endast måndag till onsdag och fredag"},
        {"@reboot", "Kör en gång, vid uppstart"}
      ]
    ]

    for {language, cases} <- @translations, {expression, description} <- cases do
      test "#{expression} in #{language}" do
        cron_expression = Parser.parse!(unquote(expression))
        assert Describer.describe(cron_expression, locale: unquote(language)) == unquote(description)
      end
    end

    test "verbose in German" do
      assert Describer.describe(Parser.parse!("* * * * *"), locale: :de, verbose: true) ==
               "Jede Minute, jede Stunde, jeden Tag"
    end

    test "the locale chooses the clock" do
      cron_expression = Parser.parse!("30 18 * * *")

      assert Describer.describe(cron_expression, locale: "en-US") == "At 06:30 PM"
      assert Describer.describe(cron_expression, locale: "en-GB") == "At 18:30"
      assert Describer.describe(cron_expression, locale: "en-US-u-hc-h23") == "At 18:30"
      assert Describer.describe(cron_expression, locale: "de-CH") == "Um 18:30"
    end

    test "an invalid locale raises" do
      assert_raise Localize.InvalidLocaleError, fn ->
        Describer.describe(Parser.parse!("30 18 * * *"), locale: "not a locale!")
      end
    end

    test "a language without a translation gets English" do
      assert Describer.describe(Parser.parse!("30 18 * * *"), locale: :fi) == "At 18:30"
    end

    test "the default is the current locale of localize" do
      Localize.with_locale(:de, fn ->
        assert Describer.describe(Parser.parse!("30 18 * * *")) == "Um 18:30"
      end)
    end

    test "every language translates every message" do
      for language <- Gettext.known_locales(Backend), {key, template} <- English.messages() do
        assert {:ok, _translation} =
                 Backend.lgettext(language, "describer", Atom.to_string(key), template, %{}),
               "#{language} #{key}"
      end
    end

    test "a message without a translation keeps its template" do
      assert Backend.lgettext("de", "describer", "missing", "{{Missing {$x0}}}", %{}) ==
               {:default, "{{Missing {$x0}}}"}
    end

    # English formats its templates without localize.
    test "English formats as localize does" do
      for {key, template} <- English.messages(), values <- [["1"], ["2"], ["5"], ["1 and 15"]] do
        values = if template =~ "$x1", do: values ++ ["9"], else: values
        bindings = English.bindings(values)

        if template =~ "$n" and not Map.has_key?(bindings, "n") do
          :skip
        else
          assert English.format(template, values) ==
                   Localize.Message.format!(template, bindings, locale: :en, bidi: :none),
                 "#{key} with #{inspect(values)}"
        end
      end
    end
  end
else
  defmodule Crontab.CronExpression.DescriberLocalizedTest do
    @moduledoc false

    use ExUnit.Case, async: true

    alias Crontab.CronExpression.Describer
    alias Crontab.CronExpression.Parser

    test "English works without localize" do
      assert Describer.describe(Parser.parse!("30 18 * * *"), locale: "en-GB") == "At 06:30 PM"
    end

    test "other languages need localize" do
      assert_raise ArgumentError, ~r/optional dependency :localize/, fn ->
        Describer.describe(Parser.parse!("30 18 * * *"), locale: :de)
      end
    end
  end
end
