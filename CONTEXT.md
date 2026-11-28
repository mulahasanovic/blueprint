# Blueprint Macro

A WoW: Forever add-on that turns macro text into a visual graph and plain-English explanation, and back, so beginners can read and build macros.

## Macro text

**Macro**:
The whole text saved in one macro slot, at most 255 characters.

**Line**:
One newline-separated line of a Macro. Either a Command line or a Meta line.

**Meta line**:
A line starting with `#`, such as `#showtooltip` or `#show`, that changes the macro's icon or tooltip rather than doing anything when pressed.

**Command**:
A slash command and its arguments on one Line, such as `/cast [mod:shift] Shield; Flash Heal`.
_Avoid_: Statement, instruction

**Clause**:
One `;`-separated part of a Command: zero or more Condition groups followed by an Action. The first Clause whose conditions match is the one that runs.
_Avoid_: Branch, option, case

**Condition group**:
One bracketed `[...]` set of Conditions. Its Conditions must all hold (AND); several groups on one Clause are alternatives (OR).
_Avoid_: Conditional block, bracket

**Condition**:
A single test inside a Condition group, such as `mod:shift`, `help` or `nodead`.
_Avoid_: Conditional (when meaning a single test), modifier (that is one kind of Condition)

**Target override**:
The `@unit` (or `target=unit`) in a Condition group. It is not a test: it names the unit the group's Conditions are checked against and the unit the Action is aimed at.
_Avoid_: Target condition, unit condition

**Action**:
What a Clause does when it is chosen: the spell, item or sequence it casts or uses.
_Avoid_: Target, result

**Sequence step**:
One comma-separated entry in a `/castsequence` or `/castrandom` Action, such as `Smite` in `Shadow Word: Pain, Smite`.
_Avoid_: Step action, sequence item

## Lexing

**Token**:
One piece of macro text the Lexer cuts out. Every part of a Macro belongs to exactly one Token, so the Tokens join back to the exact input.

**Trivia**:
Tokens that carry no meaning but must be kept for round-trip: whitespace (`ws`) and line breaks (`newline`).
_Avoid_: Padding, filler

**Client profile**:
The data that differs between WoW clients (commands, conditionals, the character limit and facts checked in game), bundled into one table the engine receives. Forever is the only one so far.
_Avoid_: Flavour, version config

**Command mode**:
How the Lexer reads the rest of a Line after its Command word: *options* (Condition groups, Clauses, Actions), *list* (options plus Sequence steps and `reset=`) or *raw* (one opaque piece, for `/run` and unknown commands).

## Parsing

**Ignored text**:
Text in a Clause that the game skips, such as `a` in `/cast a [nocombat] b`. It is kept in the tree and shown greyed out, never dropped.
_Avoid_: Dead text, junk

**Inert command**:
A Command that does nothing when pressed, because one of its Condition groups is missing its `]`. The whole line is skipped, later Clauses included.
_Avoid_: Broken command, disabled line

**Path id**:
A node's id built from its position, such as `2.1.g1.c2` (line 2, clause 1, group 1, condition 2). The same text always gives the same ids.
_Avoid_: Node key, uid

**Diagnostic**:
A problem found in a Macro, stored as data: where it is, how serious, a code, and optionally a text edit that fixes it. The wording comes later from the locale table.
_Avoid_: Error (when it may be a warning), lint
