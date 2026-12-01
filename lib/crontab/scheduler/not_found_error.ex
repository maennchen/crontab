# SPDX-FileCopyrightText: 2026 Jonatan Männchen
#
# SPDX-License-Identifier: MIT

defmodule Crontab.Scheduler.NotFoundError do
  @moduledoc """
  Error for a search in `Crontab.Scheduler` that finds no matching date.

  * `cron_expression` is the expression of the search.
  * `date` is the date where the search started.
  * `direction` is `:next` for a search forwards and `:previous` for a search
    backwards.
  """

  alias Crontab.CronExpression
  alias Crontab.CronExpression.Composer

  @type t :: %__MODULE__{
          cron_expression: CronExpression.t(),
          date: NaiveDateTime.t() | DateTime.t(),
          direction: :next | :previous
        }

  defexception [:cron_expression, :date, :direction]

  @doc """
  Creates the error from the options `:cron_expression`, `:date` and
  `:direction`.

  ## Examples

      iex> error =
      ...>   Crontab.Scheduler.NotFoundError.exception(
      ...>     cron_expression: %Crontab.CronExpression{
      ...>       minute: [0],
      ...>       hour: [0],
      ...>       day: [30],
      ...>       month: [2]
      ...>     },
      ...>     date: ~N[2027-03-10 14:23:00],
      ...>     direction: :next
      ...>   )
      ...>
      ...> Exception.message(error)
      ~s(The cron expression "0 0 30 2 * *" matches no date after 2027-03-10 14:23:00.)

  """
  @impl Exception
  def exception(opts) do
    %__MODULE__{
      cron_expression: Keyword.fetch!(opts, :cron_expression),
      date: Keyword.fetch!(opts, :date),
      direction: Keyword.fetch!(opts, :direction)
    }
  end

  @impl Exception
  def message(%__MODULE__{cron_expression: cron_expression, date: date, direction: direction}) do
    relation = if direction == :next, do: "after", else: "before"

    ~s(The cron expression "#{Composer.compose(cron_expression)}" matches no date #{relation} #{date}.)
  end
end
