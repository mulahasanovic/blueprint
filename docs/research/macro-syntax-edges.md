# Macro syntax at the edges

Research for issue #3. What parsing rules does the client actually apply to macro text?

**Status:** researched 2026-11-26 against Blizzard's FrameXML for **12.1.5 (build 70961)**, the
`live` branch of [Gethe/wow-ui-source](https://github.com/Gethe/wow-ui-source) at commit
[`ab5cb85`](https://github.com/Gethe/wow-ui-source/tree/ab5cb850a3f65e742959e379c4689353a2f4549f).
Forever runs the Mainline client, so this source should be the same code Forever ships. That is an
assumption. Spot-check it in game.

Confidence tags used below:

- **[source]**: read directly in Blizzard's Lua. This is the strongest evidence.
- **[wiki]**: stated on Warcraft Wiki but not visible in Lua, because the logic is in the C client.
- **[needs in-game check]**: uncertain, conflicting, or only community-reported.

Source links below point to
`https://github.com/Gethe/wow-ui-source/blob/ab5cb850a3f65e742959e379c4689353a2f4549f/Interface/AddOns`.

---

## 0. The pipeline: how one macro line runs

1. **C client** (not visible) splits the macro body into lines and handles `#` meta lines. Then it
   passes each remaining line to a Lua callback registered with
   `C_Macro.SetMacroExecuteLineCallback`
   ([`Blizzard_ChatFrameBase/Shared/MacroExecutionManager.lua`](https://github.com/Gethe/wow-ui-source/blob/ab5cb850a3f65e742959e379c4689353a2f4549f/Interface/AddOns/Blizzard_ChatFrameBase/Shared/MacroExecutionManager.lua)).
2. The callback copies the default chat box's chat type onto a hidden private EditBox, then calls
   `SetText(line)` and `SendText()`. **A macro line is processed exactly as if it were typed into
   chat.** [source]
3. `ParseText` ([`ChatFrameEditBox.lua` L208–283](https://github.com/Gethe/wow-ui-source/blob/ab5cb850a3f65e742959e379c4689353a2f4549f/Interface/AddOns/Blizzard_ChatFrameBase/Shared/ChatFrameEditBox.lua#L208-L283))
   picks the command out of the line and dispatches it:

   ```lua
   if ( strsub(text, 1, 1) ~= "/" ) then return; end         -- not a command → falls through to chat
   local command = strmatch(text, "^(/[^%s]+)") or "";      -- command = "/" + everything up to first whitespace
   if ( command ~= text ) then
       msg = strsub(text, strlen(command) + 2);              -- skip the one separator char
       msg = strmatch(msg, "^%s*(.*)$") or msg;              -- drop further leading whitespace
   end
   command = strupper(command);
   if ( send == 1 and addonTbl.hash_SecureCmdList[command] ) then
       addonTbl.hash_SecureCmdList[command](strtrim(msg));   -- secure cmds (/cast, /use, ...) first
       ...
   -- then chat types (/s, /p ...), then addon SlashCmdList, then emotes, else:
   ChatFrameUtil.DisplayHelpTextSimple(self.chatFrame);      -- unknown command
   ```

4. The command handler (for example `/cast`) calls **`SecureCmdOptionParse(msg)`**. It returns
   `action, target` for the first clause whose conditions hold, or `nil`.
5. The handler interprets `action`. `/cast` and `/use` call `SecureCmdItemParse` for slot forms.
   `/castsequence` parses `reset=` and the comma list itself.

### SecureCmdOptionParse is C, not Lua

No Lua definition exists anywhere in the 12.1.5 FrameXML. A code search returns only callers, such
as `SlashCommands.lua`, `CastSequenceManager.lua` and `SecureStateDriver.lua`, plus its whitelist
entry in `RestrictedEnvironment.lua`. Its tokeniser therefore **cannot be quoted**. What we know
comes from documentation:

- Signature: `result, target = SecureCmdOptionParse(options)`. `result` is "the value of the first
  satisfied clause … nil if none of the conditions are satisfied". `target` is set "by either
  `target=...` or `@...`" ([API SecureCmdOptionParse](https://warcraft.wiki.gg/wiki/API_SecureCmdOptionParse)). [wiki]
- "A secure command options string consists of one or more **clauses** delimited by semicolons. …
  zero or more conditions … and an arbitrary string value, which **may not contain the `[];`
  characters**." A clause with no conditions "is considered to have a single, empty condition".
  "`[]` … is always considered satisfied". "Conditions are evaluated in order, stopping at the first
  satisfied condition" ([Secure command options](https://warcraft.wiki.gg/wiki/Secure_command_options)). [wiki]
- Item links can't be used, because their `[...]` would be read as conditions ([API page](https://warcraft.wiki.gg/wiki/API_SecureCmdOptionParse)). [wiki]

Because the function is a global that `/dump` can call, **every tokeniser question below can be
settled in 2 minutes in game**. See the test script in section 12.

---

## 1. Case sensitivity

| Thing | Rule | Evidence |
|---|---|---|
| Slash commands (`/CAST`, `/Cast`) | **Case-insensitive.** The command is `strupper`ed and matched against an uppercased hash of every `SLASH_<NAME><n>` alias, localized ones included. | [source] `ParseText` L232. `ImportListToHash` in [`ChatFrameUtil.lua` L794–813](https://github.com/Gethe/wow-ui-source/blob/ab5cb850a3f65e742959e379c4689353a2f4549f/Interface/AddOns/Blizzard_ChatFrameBase/Shared/ChatFrameUtil.lua#L794-L813). `IsSecureCmd` in `SlashCommandsRegistry.lua`. The wiki agrees: "not case sensitive" ([Macro commands](https://warcraft.wiki.gg/wiki/Macro_commands)). |
| `#showtooltip` / `#show` | **Must be lowercase.** | [wiki] "unlike slash commands, #show and #showtooltip must be written in lower case letters" ([Making a macro](https://warcraft.wiki.gg/wiki/Making_a_macro)). [needs in-game check] |
| Conditionals (`[Help]`, `[MOD:SHIFT]`) | **Case-sensitive, reportedly.** | [wiki] "Conditions are case-sensitive. If you use [Help] instead of [help], the macro will generate an error" ([Making a macro](https://warcraft.wiki.gg/wiki/Making_a_macro)). This is done in C. **[needs in-game check]**, including whether modifier args like `mod:SHIFT` are case-sensitive too. |
| `@unit` tokens | Unit IDs are probably case-insensitive. **Player names are case-sensitive.** | [forum] "Names are case-sensitive and only valid if the named player is a member of your group" ([Macros: Essential Information](https://us.forums.blizzard.com/en/wow/t/macros-essential-information/21139)). [needs in-game check] for `@Focus`. |
| Spell / item names in `/cast`, `/use` | Probably case-insensitive. The C `CastSpellByName` resolves them. | [needs in-game check]. Indirect [source] evidence: `/castsequence` and `/castrandom` `strlower` every action before using it ([`CastSequenceManager.lua` L15](https://github.com/Gethe/wow-ui-source/blob/ab5cb850a3f65e742959e379c4689353a2f4549f/Interface/AddOns/Blizzard_ChatFrameBase/Shared/CastSequenceManager.lua#L15)). |
| `reset=` keyword | **Literal lowercase `reset=`** must start the clause value. The *values* after it are lowercased, so `reset=Target/COMBAT` works but `Reset=target` does not. | [source] `strmatch(sequence, "^reset=([^%s]+)%s*(.*)")` and `entry.reset = strlower(reset or "")`, [L149–155](https://github.com/Gethe/wow-ui-source/blob/ab5cb850a3f65e742959e379c4689353a2f4549f/Interface/AddOns/Blizzard_ChatFrameBase/Shared/CastSequenceManager.lua#L149-L155). |

**Implications:** the Lexer matches commands case-insensitively and keeps the original spelling for
round-trip. The Validator warns on non-lowercase conditionals and `#Showtooltip` until the in-game
check settles it. The Compiler always emits lowercase commands, conditionals and meta lines.

## 2. Whitespace

| Position | Rule | Evidence |
|---|---|---|
| Between command and arguments | **At least one whitespace character is required.** `"/cast[mod:shift] X"` makes the command token `/CAST[MOD:SHIFT]`, which is unknown and prints the help text. | [source] `strmatch(text, "^(/[^%s]+)")`, L224. |
| Extra whitespace after the command | Ignored: one separator char is skipped, then `^%s*` strips the rest. The whole `msg` is then `strtrim`med, so **trailing whitespace is dropped** too. | [source] L228–229, L241. |
| Leading whitespace before `/` | The line **is not a command**: `strsub(text,1,1) ~= "/"`. It falls through to being *sent as chat* (see section 9) unless the C side trims lines first. | [source] for the Lua side. **[needs in-game check]** for whether C trims lines before the callback. |
| Between `]` and the action, around `;` | Optional. `/use [help]Flash Heal` behaves the same as `/use [help] Flash Heal`. | [forum] [Macros: Essential Information](https://us.forums.blizzard.com/en/wow/t/macros-essential-information/21139). Presumed: C trims each clause value. [needs in-game check] |
| Inside brackets (`[ mod:shift , help ]`, `[mod: shift]`) | Unknown. Community reports say spaces "had no effect", but nobody has tested this rigorously. | **[needs in-game check]** |
| Inside spell names | Significant. The name must match exactly ("correct spelling, punctuation, spacing"). | [wiki] [Making a macro](https://warcraft.wiki.gg/wiki/Making_a_macro). |
| `/castsequence` list | Each comma-separated entry is `strtrim`med. `reset=` must be followed by whitespace or the end, because the value is `[^%s]+`. A space inside the reset value ends it. | [source] L15, L149. |
| `/use <bag> <slot>` | `^(%d+)%s+(%d+)$`: any whitespace run between the two numbers, anchored at both ends. | [source] `SecureCmdItemParse`, [`ChatFrameUtil.lua` L1196–1210](https://github.com/Gethe/wow-ui-source/blob/ab5cb850a3f65e742959e379c4689353a2f4549f/Interface/AddOns/Blizzard_ChatFrameBase/Shared/ChatFrameUtil.lua#L1196-L1210). |

**Implications:** the parser tolerates any whitespace (keeping it in tokens for round-trip), but
flags "no space after command" and "line starts with whitespace" as **errors**. The Compiler emits
the shortest canonical form: `/cast [a,b][c] X;Y`. Whether to drop the space after `]` and `;` is
our choice. It saves characters, but it's less readable.

## 3. The `!` prefix

- `/cast !Stealth`, `/cast !Shoot`. Without `!`, `/cast` "will toggle spells again"; with `!` it
  never toggles an already-active ability off ([Making a macro](https://warcraft.wiki.gg/wiki/Making_a_macro)). [wiki]
- It is part of the **action string** passed to C `CastSpellByName`, not part of the conditional
  syntax. FrameXML strips it only for display/matching in sequences: `gsub(action, "!*(.*)", "%1")`.
  That pattern accepts *any number* of leading `!`
  ([`CastSequenceManager.lua` L26](https://github.com/Gethe/wow-ui-source/blob/ab5cb850a3f65e742959e379c4689353a2f4549f/Interface/AddOns/Blizzard_ChatFrameBase/Shared/CastSequenceManager.lua#L26)). [source]
- `/castsequence` passes the `!`-prefixed string to `C_Spell.GetSpellIDForSpellIdentifier(action)`
  (L27). If that returns nil for `"!spell"`, the step's spell ID is nil, so it never matches a cast
  event and **the sequence would never advance** past a `!` step. Hypothesis only. It may be one cause
  of the "castsequence broken since TWW" reports. **[needs in-game check]**
- Model: `Action { name, toggleGuard = true }`. Lex `!` as its own token directly before the action.

## 4. The `no` prefix

- "The `no` prefix reverses this", e.g. `nodead` = alive ([Macro conditionals](https://warcraft.wiki.gg/wiki/Macro_conditionals)). [wiki]
- Works with arguments too: `nomod:shift`, `noform:1`. Forum guides say "most conditionals" can be
  negated. **`@unit` / `target=` cannot**, because it isn't a test
  ([Macros: Essential Information](https://us.forums.blizzard.com/en/wow/t/macros-essential-information/21139)). [forum]
- Which conditionals *reject* `no` (if any) is undocumented. **[needs in-game check]**: run
  `/dump SecureCmdOptionParse("[no<cond>] y; n")` for every entry in `Conditionals.lua`.
- `help`/`harm`/`dead` imply `exists`, so `[nohelp]` is also true when there's no target. That's a
  common beginner trap and worth explaining ([same forum guide](https://us.forums.blizzard.com/en/wow/t/macros-essential-information/21139)). [forum]

## 5. `@unit` vs `target=unit`

- "`target=` is an alias for `@`" ([Macro conditionals](https://warcraft.wiki.gg/wiki/Macro_conditionals)). [wiki]
- Special values: `@cursor` (ground under the cursor, since 7.1.0) and `@none` (no auto self-cast,
  forces a targeting cursor). Also `@player`, `@focus`, `@mouseover`, `@targettarget`, `@party1`,
  `@arena1` and so on, plus any unit ID or group member name. [wiki]
- The unit applies to the whole condition group: the group's target-evaluated conditionals are
  checked against it, and the Action is aimed at it. It "only applies to a single action; it does not
  change the player's selected target". Without it, target-evaluated conditionals default to
  `@target`. [wiki]
- The returned `target` is just a string. Some commands use it differently: `/target` and `/focus`
  *replace* the action with it when present. `/target [@focus] x` targets focus, because
  `if not target or target == "target" then target = action end`
  ([`SlashCommands.lua` L478–486](https://github.com/Gethe/wow-ui-source/blob/ab5cb850a3f65e742959e379c4689353a2f4549f/Interface/AddOns/Blizzard_ChatFrameBase/Shared/SlashCommands.lua#L478-L486),
  [L580–592](https://github.com/Gethe/wow-ui-source/blob/ab5cb850a3f65e742959e379c4689353a2f4549f/Interface/AddOns/Blizzard_ChatFrameBase/Shared/SlashCommands.lua#L580-L592)). [source]
- Open: does position inside the group matter (`[harm,@focus]` vs `[@focus,harm]`)? What happens if
  a group has two `@`? **[needs in-game check]**. Compiler: always emit `@unit` first in the group, and
  always as `@` (shorter). The parser accepts both spellings and records which one was used, for
  round-trip.

## 6. `/castsequence` and `reset=`

Fully in Lua, in [`CastSequenceManager.lua`](https://github.com/Gethe/wow-ui-source/blob/ab5cb850a3f65e742959e379c4689353a2f4549f/Interface/AddOns/Blizzard_ChatFrameBase/Shared/CastSequenceManager.lua). [source]

```lua
local sequence, target = SecureCmdOptionParse(msg)            -- conditions/;-clauses first
local reset, spells = strmatch(sequence, "^reset=([^%s]+)%s*(.*)")
CreateCanonicalActions(entry, strsplit(",", spells))          -- each: strlower(strtrim(x)); empties skipped
entry.reset = strlower(reset or "")
-- resets:
strfind(entry.reset, "shift"/"ctrl"/"alt", 1, true)           -- modifier held when pressed → restart at 1
strmatch(entry.reset, "(%d+)")                                -- timeout seconds, renewed on every press
PLAYER_TARGET_CHANGED → strfind(entry.reset, "target", 1, true)
PLAYER_REGEN_ENABLED  → strfind(entry.reset, "combat", 1, true)  -- i.e. on *leaving* combat
PLAYER_DEAD resets every sequence; the last step completing wraps to step 1.
```

What this means:

- **Values:** an integer number of seconds, `target`, `combat`, `shift`, `ctrl`, `alt`. The wiki
  documents the same list ([MACRO castsequence](https://warcraft.wiki.gg/wiki/MACRO_castsequence)). [wiki+source]
- **Separators are irrelevant to the code.** Matching is a plain substring search, so
  `reset=target/combat/30`, `reset=30,target` and even `reset=targetcombat` all behave the same.
  Any non-whitespace separator works. `/` is the documented one, so emit `/`.
- **Only the first number counts**: `reset=5/10` → 5s; `reset=1.5` → 1s. Validator: warn on
  decimals or more than one number.
- `mod` and `modifier` are **not** reset keywords. `reset=mod` does nothing. Unknown words are
  silently ignored. Validator: warn.
- `reset=` must come **first in the clause value**, after the conditions (`/castsequence [combat]
  reset=10 A, B; C, D`). Each `;` clause is its own sequence with its own `reset=`.
- `a,,b` is a 2-step sequence. A trailing comma adds nothing.
- State is keyed by the **exact clause-value string**, so two macros with identical text share one
  sequence position.
- Advancing needs `UNIT_SPELLCAST_SUCCEEDED` whose spell ID matches the step's ID via
  `FindSpellOverrideByID`/`FindBaseSpellByID`. A step whose ID doesn't resolve (an unknown name, a `!`
  prefix (section 3), or perhaps a talent-replaced spell) never advances. That fits the reported
  "broken since TWW" behaviour. **[needs in-game check]**. Keep "supported, with a warning".
- Items are allowed (detected with `C_Item.GetItemInfo` or a slot form). An equippable, unequipped
  item is *equipped* instead of used.
- `/castrandom` uses the same comma splitting and lowercasing
  ([`CastRandomManager.lua`](https://github.com/Gethe/wow-ui-source/blob/ab5cb850a3f65e742959e379c4689353a2f4549f/Interface/AddOns/Blizzard_ChatFrameBase/Shared/CastRandomManager.lua)). [source]

## 7. `/use` (and `/cast`) argument forms

`SecureCmdItemParse` ([`ChatFrameUtil.lua` L1196–1220](https://github.com/Gethe/wow-ui-source/blob/ab5cb850a3f65e742959e379c4689353a2f4549f/Interface/AddOns/Blizzard_ChatFrameBase/Shared/ChatFrameUtil.lua#L1196-L1220)): [source]

```lua
local bag, slot = strmatch(item, "^(%d+)%s+(%d+)$");   -- "/use 0 1"  → bag 0 (backpack), slot 1
if ( not bag ) then slot = strmatch(item, "^(%d+)$"); end  -- "/use 13" → inventory slot 13
```

| Form | Behaviour |
|---|---|
| `/use 13` | `UseInventoryItem(13, target)`, an equipment slot (13/14 trinkets) |
| `/use 0 1` | `C_Container.UseContainerItem(0, 1, target)`, bag 0–4 (0 = backpack), slot from 1 |
| `/use item:12345` | Not special-cased in Lua. It goes to `C_Item.GetItemInfo` / `C_Item.UseItemByName`, which accept item strings. The wiki lists "item id (item:12345)" as a valid form. [wiki] **[needs in-game check]** |
| `/use Name` | Item if `C_Item.GetItemInfo(name)` resolves, else `CastSpellByName`. **`/use` prefers items.** |
| `/cast Name` | `C_Spell.DoesSpellExist(action)` first, then items. **`/cast` prefers spells.** |

([`SlashCommands.lua` L363–387](https://github.com/Gethe/wow-ui-source/blob/ab5cb850a3f65e742959e379c4689353a2f4549f/Interface/AddOns/Blizzard_ChatFrameBase/Shared/SlashCommands.lua#L363-L387))

- A bare number in `/cast` (for example `/cast 12345`) is checked with `DoesSpellExist` first, then
  read as an *inventory slot*. Whether spell IDs work in `/cast` is **[needs in-game check]**.
  CLAUDE.md already says the Compiler emits localized names resolved from IDs.
- `Spell()` / `Spell(Rank 2)` suffixes are still recognised by `/castrandom` (`name.."()"`,
  `name.."("..rank..")"`), so the parser keeps `(...)` as part of the action name. [source]
- `/cancelaura` accepts a numeric spell ID (`tonumber(spell)` → `CancelSpellByID`). [source]
- `/equipslot` wants `<slot> <item>`. `/click` wants `<button> [mouseButton] [down]`. [source]

## 8. `#showtooltip` and `#show`

From [MACRO metashowtooltip](https://warcraft.wiki.gg/wiki/MACRO_metashowtooltip) and [Making a macro](https://warcraft.wiki.gg/wiki/Making_a_macro). This is handled in C and not visible in Lua. [wiki]

- Syntax: `#showtooltip [options] action`. It "accepts secure command options", so full conditional
  clauses are allowed: `#showtooltip [mod:shift] A; B`.
- Arguments: anything `/cast` accepts, i.e. spell name, item name, `item:ID`, inventory slot (`13`),
  or bag and slot (`0 1`).
- **No argument:** the client derives icon, cooldown and tooltip from the macro's `/cast`,
  `/castsequence`, `/castrandom`, `/equip` and `/equipslot` commands. Bare `#showtooltip` is the
  common form.
- `#show` sets the icon only. `#showtooltip` sets the icon and the tooltip.
- **Only the first one counts**: "If the icon was already specified by a previous #show, then this
  command is ignored entirely … Any successive metacommands to define the icon or tooltip will be
  ignored." Validator: warn on a second one.
- The icon only changes dynamically if the macro uses the **question-mark icon**. If the shown
  action is unavailable, the button shows "?".
- If no clause of a conditional `#showtooltip` matches, it reportedly does *not* fall back to the
  macro's commands ([Blizzard forum](https://us.forums.blizzard.com/en/wow/t/is-there-a-showtooltip-conditional/991770)). **[needs in-game check]**
- Lowercase only (section 1). Placement: the wiki doesn't say it must be line 1, and convention puts
  it first. **[needs in-game check]** whether it works on a later line.
- "Unknown metacommands will be silently ignored" ([Macro commands](https://warcraft.wiki.gg/wiki/Macro_commands)). [wiki]

## 9. `--`, blank lines, non-slash lines, unknown commands

There is **no comment syntax** in macros. `--` means nothing special. [source+wiki]

| Line | What happens | Evidence |
|---|---|---|
| `#anything` | Unknown meta lines are silently ignored. **This is the only safe "comment"** (`#comment`, `# note`). | [wiki] [Macro commands](https://warcraft.wiki.gg/wiki/Macro_commands) |
| `-- note` or any text not starting with `/` | Not a command, so `SendText` **sends it as a chat message** on the current chat type (`C_ChatInfo.SendChatMessage`). Visible to others. | [source] [`ChatFrameEditBox.lua` L214, L285–296](https://github.com/Gethe/wow-ui-source/blob/ab5cb850a3f65e742959e379c4689353a2f4549f/Interface/AddOns/Blizzard_ChatFrameBase/Shared/ChatFrameEditBox.lua#L285-L296). **[needs in-game check]** whether SAY is now blocked outside instances, or the C side drops such lines. |
| `/cast X -- note` | ` -- note` becomes part of the spell name, so the cast fails. | [source] (no stripping anywhere in the Lua) |
| Blank line | `ParseText` returns on `""`. `SendText` sends nothing (`strfind(text, "%s*[^%s]+")` fails). Harmless, but the `\n` still counts toward 255. | [source] L210, L290 |
| Unknown `/command` | Prints the "unknown command / type /help" text in chat and runs nothing. Later lines presumably still run. Addon slash commands and emotes *are* valid in macros. | [source] L276–282. **[needs in-game check]** that execution continues. |

**Implications:** the Explainer must label non-`/`, non-`#` lines as "will be said in chat". The
Validator flags `--` with a hint to use `#` instead. Unknown commands get a "not a built-in command
(an add-on may provide it)" warning, not an error.

## 10. The 255 limit: bytes or characters?

- The Blizzard macro editor is `<EditBox name="MacroFrameText" multiLine="true" letters="255"
  countInvisibleLetters="true">`. Its counter shows `MacroFrameText:GetNumLetters()`
  ([`Blizzard_MacroUI.xml` L121–132](https://github.com/Gethe/wow-ui-source/blob/ab5cb850a3f65e742959e379c4689353a2f4549f/Interface/AddOns/Blizzard_MacroUI/Blizzard_MacroUI.xml#L121-L132)). [source]
  `letters` counts **UTF-8 characters**, not bytes, and `countInvisibleLetters` means colour/link escape
  codes count too. Blizzard's own insert code checks
  `strlenutf8(text) + strlenutf8(link) <= GetMaxLetters()` (`Blizzard_ProfessionsCrafting.lua`). [source]
- `EditMacro`/`CreateMacro`: "If this string is longer than 255 characters, only the first 255 will
  be saved" ([API EditMacro](https://warcraft.wiki.gg/wiki/API_EditMacro)). The wiki doesn't say
  bytes or characters. [wiki]
- **So the UI limit is 255 characters. The storage limit is unknown and might be 255 bytes.** For
  ASCII text the two are the same. They differ for localized spell names (ruRU, koKR, zhCN, deDE
  umlauts). CONTEXT.md currently says "at most 255 bytes", which is unverified.
  **[needs in-game check]**: on a ruRU/deDE client, `EditMacro(i, nil, nil, <255 two-byte chars>)`
  then `#GetMacroBody(i)` and `strlenutf8(GetMacroBody(i))`, and see whether it survives a `/reload`.
- Newlines count as one character (`\n`).
- Recommendation until checked: count UTF-8 characters (matching Blizzard's counter), and also show
  a warning when the byte length is over 255.

## 11. Conditional argument syntax (tokeniser rules to implement)

From [Macro conditionals](https://warcraft.wiki.gg/wiki/Macro_conditionals) and
[Secure command options](https://warcraft.wiki.gg/wiki/Secure_command_options). [wiki]

```
line     := '/' command (WS+ options)?
options  := clause (';' clause)*
clause   := group* value            -- value: any text without [ ] ;  (trimmed)
group    := '[' (cond (',' cond)*)? ']'      -- ',' = AND ; adjacent groups = OR ; [] = always true
cond     := '@' unit | 'target=' unit | 'no'? name (':' arg ('/' arg)*)?   -- '/' = OR within one cond
```

- Aliases: `mod`/`modifier`, `btn`/`button`, `bar`/`actionbar`, `form`/`stance`, `equipped`/`worn`,
  `target=`/`@`. Modifier args include `shift ctrl alt lshift rshift lctrl rctrl lalt ralt` and
  binding names. `[mod:ctrlalt]` (combined modifiers) appears in a forum guide. **[needs in-game check]**
- A forum guide says `[combat,mod]` = both and `[combat][mod]` = either, which matches the grammar.
- `known:` takes a name or a spell ID (added in 10.0.2). `talent` was removed in 10.0.0. `house:`
  was added in 11.2.7.

## 12. In-game verification script

Every open point above can be checked with `/dump` (`SecureCmdOptionParse` is a normal global). Paste
these lines one at a time and record the output in `tests/fixtures/` notes:

```
/dump select(4, GetBuildInfo())
/dump SecureCmdOptionParse("[help] a; b")              -- baseline (with no target: b)
/dump SecureCmdOptionParse("[Help] a; b")              -- case of conditionals
/dump SecureCmdOptionParse("[mod:SHIFT] a; b")         -- case of args (hold shift)
/dump SecureCmdOptionParse("[ mod:shift , nocombat ] a; b")   -- whitespace inside brackets
/dump SecureCmdOptionParse("[mod: shift] a; b")
/dump SecureCmdOptionParse("  [nocombat]   a  ;  b  ")  -- value trimming
/dump SecureCmdOptionParse("[harm,@player] a; b")      -- @ position; returns target?
/dump SecureCmdOptionParse("[@focus,@player] a")       -- two @
/dump SecureCmdOptionParse("[target=player] a")
/dump SecureCmdOptionParse("[nohelp] a; b")
/dump SecureCmdOptionParse("[mod:ctrlalt] a; b")
/dump SecureCmdOptionParse("a,b,c")                    -- commas outside brackets untouched?
/dump C_Spell.GetSpellIDForSpellIdentifier("!stealth")    -- castsequence ! hypothesis
```

Then test macros (not `/dump`): `/cast[nocombat] X` (no space), ` /cast X` (leading space), a
`-- note` line in a solo macro, `/fakecmd` followed by `/say ok`, `#showtooltip` on line 3,
`#Showtooltip`, `/use item:6948`, `/cast 1459`, `/castsequence reset=5 !Stealth, X`, and a
255-char Cyrillic macro.

---

## Sources

Primary (Blizzard FrameXML 12.1.5, Gethe mirror @ `ab5cb85`):

- [`Blizzard_ChatFrameBase/Shared/MacroExecutionManager.lua`](https://github.com/Gethe/wow-ui-source/blob/ab5cb850a3f65e742959e379c4689353a2f4549f/Interface/AddOns/Blizzard_ChatFrameBase/Shared/MacroExecutionManager.lua)
- [`Blizzard_ChatFrameBase/Shared/ChatFrameEditBox.lua`](https://github.com/Gethe/wow-ui-source/blob/ab5cb850a3f65e742959e379c4689353a2f4549f/Interface/AddOns/Blizzard_ChatFrameBase/Shared/ChatFrameEditBox.lua)
- [`Blizzard_ChatFrameBase/Shared/SlashCommands.lua`](https://github.com/Gethe/wow-ui-source/blob/ab5cb850a3f65e742959e379c4689353a2f4549f/Interface/AddOns/Blizzard_ChatFrameBase/Shared/SlashCommands.lua)
- [`Blizzard_ChatFrameBase/Shared/SlashCommandsRegistry.lua`](https://github.com/Gethe/wow-ui-source/blob/ab5cb850a3f65e742959e379c4689353a2f4549f/Interface/AddOns/Blizzard_ChatFrameBase/Shared/SlashCommandsRegistry.lua)
- [`Blizzard_ChatFrameBase/Shared/ChatFrameUtil.lua`](https://github.com/Gethe/wow-ui-source/blob/ab5cb850a3f65e742959e379c4689353a2f4549f/Interface/AddOns/Blizzard_ChatFrameBase/Shared/ChatFrameUtil.lua)
- [`Blizzard_ChatFrameBase/Shared/CastSequenceManager.lua`](https://github.com/Gethe/wow-ui-source/blob/ab5cb850a3f65e742959e379c4689353a2f4549f/Interface/AddOns/Blizzard_ChatFrameBase/Shared/CastSequenceManager.lua)
- [`Blizzard_ChatFrameBase/Shared/CastRandomManager.lua`](https://github.com/Gethe/wow-ui-source/blob/ab5cb850a3f65e742959e379c4689353a2f4549f/Interface/AddOns/Blizzard_ChatFrameBase/Shared/CastRandomManager.lua)
- [`Blizzard_MacroUI/Blizzard_MacroUI.xml`](https://github.com/Gethe/wow-ui-source/blob/ab5cb850a3f65e742959e379c4689353a2f4549f/Interface/AddOns/Blizzard_MacroUI/Blizzard_MacroUI.xml)

Warcraft Wiki:
[Macro conditionals](https://warcraft.wiki.gg/wiki/Macro_conditionals) ·
[Secure command options](https://warcraft.wiki.gg/wiki/Secure_command_options) ·
[API SecureCmdOptionParse](https://warcraft.wiki.gg/wiki/API_SecureCmdOptionParse) ·
[Making a macro](https://warcraft.wiki.gg/wiki/Making_a_macro) ·
[Macro commands](https://warcraft.wiki.gg/wiki/Macro_commands) ·
[MACRO castsequence](https://warcraft.wiki.gg/wiki/MACRO_castsequence) ·
[MACRO metashowtooltip](https://warcraft.wiki.gg/wiki/MACRO_metashowtooltip) ·
[API EditMacro](https://warcraft.wiki.gg/wiki/API_EditMacro)

Community (lower trust):
[Macros: Essential Information (Blizzard forums)](https://us.forums.blizzard.com/en/wow/t/macros-essential-information/21139) ·
[Is there a #showtooltip conditional? (Blizzard forums)](https://us.forums.blizzard.com/en/wow/t/is-there-a-showtooltip-conditional/991770)
