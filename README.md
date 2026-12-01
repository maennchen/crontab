<!--
SPDX-FileCopyrightText: 2016 JOSHMARTIN GmbH
SPDX-FileCopyrightText: 2016 Jonatan Männchen
SPDX-FileCopyrightText: 2016 SK & T AG
SPDX-FileCopyrightText: 2018 Felipe Tuyama
SPDX-FileCopyrightText: 2020 Grant Powell
SPDX-FileCopyrightText: 2021 Kian Meng Ang
SPDX-FileCopyrightText: 2021 Tyler Pachal
SPDX-FileCopyrightText: 2023 Emiliano Jankowski

SPDX-License-Identifier: MIT
-->

<picture style="margin-right: 15px; float: right;">
  <source
    media="(prefers-color-scheme: dark)"
    srcset="assets/logo-dark.svg"
    width="180px"
    align="right"
  />
  <source
    media="(prefers-color-scheme: light)"
    srcset="assets/logo-light.svg"
    width="180px"
    align="right"
  />
  <img
    src="assets/logo-light.svg"
    alt="Logo featuring a clock"
    width="180px"
    align="right"
  />
</picture>

# Crontab

[![Main Branch](https://github.com/maennchen/crontab/actions/workflows/branch_main.yml/badge.svg?branch=main)](https://github.com/maennchen/crontab/actions/workflows/branch_main.yml)
[![Coverage Status](https://coveralls.io/repos/github/maennchen/crontab/badge.svg?branch=main)](https://coveralls.io/github/maennchen/crontab?branch=main)
[![OpenSSF Scorecard](https://api.scorecard.dev/projects/github.com/maennchen/crontab/badge)](https://scorecard.dev/viewer/?uri=github.com/maennchen/crontab)
[![REUSE status](https://api.reuse.software/badge/github.com/maennchen/crontab)](https://api.reuse.software/info/github.com/maennchen/crontab)
[![Module Version](https://img.shields.io/hexpm/v/crontab.svg)](https://hex.pm/packages/crontab)
[![Hex Docs](https://img.shields.io/badge/hex-docs-lightgreen.svg)](https://hexdocs.pm/crontab/)
[![Total Download](https://img.shields.io/hexpm/dt/crontab.svg)](https://hex.pm/packages/crontab)
[![License](https://img.shields.io/hexpm/l/crontab.svg)](https://github.com/maennchen/crontab/blob/main/LICENSE)
[![Last Updated](https://img.shields.io/github/last-commit/maennchen/crontab.svg)](https://github.com/maennchen/crontab/commits/main)

Elixir library for parsing, writing, and calculating Cron format strings.

<br clear="left"/>

## Installation

Add `:crontab` to your list of dependencies in `mix.exs`:

```elixir
def deps do
  [
    {:crontab, "~> 1.1"}
  ]
end
```

## Usage

### Import Cron expression sigil

Everywhere you want to use the Cron expression sigil (`e[cron expression]`).

```elixir
import Crontab.CronExpression
```

### Extended Cron expressions

An extended Cron expression has more precision than a normal Cron expression.
It also specifies the second.

If you want to use extended Cron expressions with the sigil, just append an `e`.

### Checking if a Cron Expression Matches a date

```elixir
iex> import Crontab.CronExpression
iex> Crontab.DateChecker.matches_date?(~e[*/2], ~N[2017-01-01 01:01:00])
false
iex> Crontab.DateChecker.matches_date?(~e[*], ~N[2017-01-01 01:01:00])
true
```

### Find Next / Previous Execution Date candidates

All the date parameters default to now.

For previous, just replace `next` in the code below.

```elixir
iex> import Crontab.CronExpression
iex> Crontab.Scheduler.get_next_run_date(~e[*/2], ~N[2017-01-01 01:01:00])
{:ok, ~N[2017-01-01 01:02:00]}
iex> Crontab.Scheduler.get_next_run_date!(~e[*/2], ~N[2017-01-01 01:01:00])
~N[2017-01-01 01:02:00]
```

```elixir
iex> Enum.take(Crontab.Scheduler.get_next_run_dates(~e[*/2], ~N[2017-01-01 01:01:00]), 3)
[~N[2017-01-01 01:02:00], ~N[2017-01-01 01:04:00], ~N[2017-01-01 01:06:00]]
```

### Parse Cron Expressions

If you statically define cron expressions, use the `~e[cron expression]` sigil.

For dynamic cron expressions, there is a Parser module.

The parser module takes an optional `extended` flag. This is to mark if the
expression contains seconds. This defaults to `false`.

```elixir
iex> Crontab.CronExpression.Parser.parse "* * * * *"
{:ok,
  %Crontab.CronExpression{day: [:*], hour: [:*], minute: [:*],
  month: [:*], weekday: [:*], year: [:*]}}
iex> Crontab.CronExpression.Parser.parse! "* * * * *"
%Crontab.CronExpression{day: [:*], hour: [:*], minute: [:*],
 month: [:*], weekday: [:*], year: [:*]}
```

### Compose Cron expressions

```elixir
iex> Crontab.CronExpression.Composer.compose %Crontab.CronExpression{}
"* * * * * *"
iex> Crontab.CronExpression.Composer.compose %Crontab.CronExpression{minute: [9, {:-, 4, 6}, {:/, :*, 9}]}
"9,4-6,*/9 * * * * *"
```

### Describe Cron expressions

The descriptions follow [cRonstrue](https://github.com/bradymholt/cRonstrue).
English is always available. Other languages and the time format of a locale
need the optional dependency [`localize`](https://hex.pm/packages/localize).

```elixir
iex> Crontab.CronExpression.Describer.describe ~e[0 18 * * 0], locale: :en
"At 06:00 PM, only on Sunday"
iex> Crontab.CronExpression.Describer.describe ~e[*/15 9-17 * * 1-5], locale: "en-GB"
"Every 15 minutes, between 09:00 and 17:59, Monday through Friday"
iex> Crontab.CronExpression.Describer.describe ~e[0 18 * * 0], locale: :de
"Um 18:00, nur am Sonntag"
```

`Crontab.CronExpression.Describer` lists the available languages and
describes how to add one. Translations to other languages are welcome.

## Copyright and License

Copyright (c) 2016, SK & T AG, JOSHMARTIN GmbH, Jonatan Männchen

This library is MIT licensed. See the [LICENSE](https://github.com/maennchen/crontab/blob/main/LICENSE) for details.
