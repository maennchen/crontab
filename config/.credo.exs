# SPDX-FileCopyrightText: 2017 JOSHMARTIN GmbH
# SPDX-FileCopyrightText: 2017 Jonatan Männchen
# SPDX-FileCopyrightText: 2017 SK & T AG
#
# SPDX-License-Identifier: MIT

%{
  configs: [
    %{
      name: "default",
      files: %{
        included: ["lib/", "test/"],
        excluded: []
      },
      checks: [
        # For others you can also set parameters
        {Credo.Check.Readability.MaxLineLength, priority: :low, max_length: 120},
        {Credo.Check.Design.TagTODO, exit_status: 0}
      ]
    }
  ]
}
