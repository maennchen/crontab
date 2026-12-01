# SPDX-FileCopyrightText: 2016 JOSHMARTIN GmbH
# SPDX-FileCopyrightText: 2016 Jonatan Männchen
# SPDX-FileCopyrightText: 2016 SK & T AG
# SPDX-FileCopyrightText: 2024 shaolang
#
# SPDX-License-Identifier: MIT

import Config

config :elixir, :time_zone_database, Tz.TimeZoneDatabase

config :localize,
  locale_cache_dir: Path.expand("../_build/localize", __DIR__),
  supported_locales: [:en, :"en-GB", :da, :de, :es, :fr, :it, :nb, :nl, :pt, :sv],
  allow_runtime_locale_download: true
