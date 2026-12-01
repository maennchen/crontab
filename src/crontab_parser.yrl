% SPDX-FileCopyrightText: 2026 Jonatan Männchen
%
% SPDX-License-Identifier: MIT

% yecc writes the header into the generated parser.
% REUSE-IgnoreStart
Header
"%% SPDX-FileCopyrightText: 2026 Jonatan Männchen"
"%%"
"%% SPDX-License-Identifier: MIT".
% REUSE-IgnoreEnd

%% Builds a tree that does not know the fields. Every node is
%% {Type, {StartAnno, EndAnno}, ...}. EndAnno is the location after the last
%% character. Crontab.CronExpression.Parser checks each field.

Nonterminals expression fields field items item base value.
Terminals int word special sep '*' '/' '-' ',' '#' 'L' 'W'.
Rootsymbol expression.

expression -> special : {special, tok_span('$1'), tok_value('$1')}.
expression -> fields : {fields, '$1'}.

fields -> field : ['$1'].
fields -> field sep fields : ['$1' | '$3'].

field -> items : {field, {node_start(hd('$1')), node_end(lists:last('$1'))}, '$1'}.

items -> item : ['$1'].
items -> item ',' items : ['$1' | '$3'].

item -> base : '$1'.
item -> base '/' int : {step, {node_start('$1'), tok_end('$3')}, '$1', int('$3')}.

base -> '*' : {all, tok_span('$1')}.
base -> value : '$1'.
base -> value '-' value : {range, {node_start('$1'), node_end('$3')}, '$1', '$3'}.

value -> int : int('$1').
value -> word : {word, tok_span('$1'), tok_value('$1')}.
value -> 'L' : {last, tok_span('$1')}.
value -> 'L' 'W' : {last_weekday, {tok_start('$1'), tok_end('$2')}}.
value -> int 'W' : {nearest_weekday, {tok_start('$1'), tok_end('$2')}, int('$1')}.
value -> int 'L' : {last_of, {tok_start('$1'), tok_end('$2')}, int('$1')}.
value -> word 'L' : {last_of, {tok_start('$1'), tok_end('$2')}, word('$1')}.
value -> int '#' int : {nth, {tok_start('$1'), tok_end('$3')}, int('$1'), int('$3')}.
value -> word '#' int : {nth, {tok_start('$1'), tok_end('$3')}, word('$1'), int('$3')}.

Erlang code.

int(Token) -> {int, tok_span(Token), tok_value(Token)}.
word(Token) -> {word, tok_span(Token), tok_value(Token)}.

tok_value({_Category, _Anno, Value}) -> Value.

tok_span(Token) -> {tok_start(Token), tok_end(Token)}.

tok_start(Token) -> element(2, Token).

tok_end(Token) -> erl_anno:new(erl_anno:end_location(element(2, Token))).

node_start(Node) -> element(1, element(2, Node)).
node_end(Node) -> element(2, element(2, Node)).
