# SPDX-FileCopyrightText: 2018 JOSHMARTIN GmbH
# SPDX-FileCopyrightText: 2018 Jonatan Männchen
#
# SPDX-License-Identifier: MIT

[
  import_deps: [:stream_data],
  inputs: [
    "{mix,.formatter}.exs",
    "{lib,test,config}/**/*.{ex,exs}"
  ],
  plugins: [Styler, DoctestFormatter],
  styler: [
    minimum_supported_elixir_version: "1.16.0"
  ]
]
