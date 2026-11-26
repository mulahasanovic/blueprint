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
