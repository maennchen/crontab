Definitions.

D = [0-9]
A = [A-Za-z]
WS = [\s\t]

Rules.

{D}+ : {token, {int, anno(TokenLoc, TokenChars), list_to_integer(TokenChars)}}.
@{A}+ : {token, {special, anno(TokenLoc, TokenChars), special(TokenChars)}}.
{A}+ : {token, {word, anno(TokenLoc, TokenChars), TokenChars}}.
[*/,#-] : {token, {list_to_atom(TokenChars), anno(TokenLoc, TokenChars)}}.
{WS}+ : {token, {sep, anno(TokenLoc, TokenChars)}}.

Erlang code.

%% leex copies this section, with the license header, into the generated
%% scanner.
%%
%% SPDX-FileCopyrightText: 2026 Jonatan Männchen
%%
%% SPDX-License-Identifier: MIT

anno(Location, Chars) -> erl_anno:set_text(Chars, erl_anno:new(Location)).

special([$@ | Name]) -> list_to_binary(string:lowercase(Name)).
