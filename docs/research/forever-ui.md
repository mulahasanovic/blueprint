# UI building blocks on the Forever client

Research for issue #26 (part of map #25, milestone M2): which UI building blocks the Forever
client gives an add-on that is about to build its first window: a paste box, an explanation panel,
a diagnostics list, Open / Save / Save-as-new buttons and a name dialog. The window uses Blizzard
frame templates and our own small widgets, no libraries.

Researched 2026-11-28. We read Blizzard's code for facts only. Nothing here is copied beyond short
signatures, and nothing should be pasted into the add-on from these sources. Glossary terms
(Macro, Clause, Action, ...) follow `CONTEXT.md`.

## Answer in brief

- **All the templates we need are on Forever.** `PortraitFrameTemplate`, `ButtonFrameTemplate`,
  `BasicFrameTemplateWithInset`, `DefaultPanelTemplate`, `InputScrollFrameTemplate`,
  `ScrollingEditBoxTemplate`, `UIPanelButtonTemplate`, `UIPanelCloseButton`, `WowScrollBoxList`,
  `MinimalScrollBar` and the deprecated `FauxScrollFrameTemplate` are all defined in the Forever UI
  source and in the template list taken from the client ([ui], [bir-tpl]). Forever is a
  *mainline-family* game type, so files tagged `[AllowLoadGameType mainline]` load on it unless
  they also say `[ExcludeLoadGameType camelot]`. Forever only reskins a few frame corners.
- **The Blizzard macro window is the closest model.** It is a `ButtonFrameTemplate` with a
  `ScrollBoxSelectorTemplate` grid of macros, a plain multi-line `EditBox` (`letters="255"`,
  `countInvisibleLetters="true"`) in a `ScrollFrameTemplate`, `UIPanelButtonTemplate` buttons and
  a `StaticPopupDialogs` confirm for Delete ([ui] `Blizzard_MacroUI/`).
- **EditBox positions are bytes, 0-based.** `GetCursorPosition`, `SetCursorPosition` and
  `HighlightText(start, stop)` take byte offsets. Blizzard's own code passes `strlen(...)` to them
  and uses a separate `GetUTF8CursorPosition` when it needs characters. `stop` is exclusive.
  `GetNumLetters` counts characters, and the macro window builds its "n/255" counter from it.
- **A pasted `|` arrives doubled (`||`).** Blizzard's login screen turns `||` back into `|` after
  reading an EditBox ([ui] `AccountLogin.lua` L213). The exact behaviour for our paste box needs an
  in-game check.
- **Macro API.** The legacy globals (`CreateMacro`, `EditMacro`, `DeleteMacro`, `GetMacroInfo`,
  `GetMacroBody`, `GetNumMacros`, `GetMacroIndexByName`, `PickupMacro`) exist on Forever
  ([bir-api]) but are **not** in Blizzard's generated API docs. Their signatures come from
  Blizzard's call sites plus the wiki. Indexes 1–120 are account macros and 121–150 character
  macros (`MAX_ACCOUNT_MACROS = 120`, `MAX_CHARACTER_MACROS = 30` on Forever). Names are capped
  at **16 letters** by the UI. `EditMacro` returns the macro's **new index**, because macros are
  kept sorted by name.
- **Combat:** the wiki marks the create, edit and delete functions as `#nocombat`. Nothing in the
  shipped docs lists them as restricted. Whether Midnight's non-combat restrictions also block them
  is still #24.
- **No monospace font ships with the client.** Every font file the UI references is proportional
  (FRIZQT, ARIALN, MORPHEUS, SKURRI and the CJK fonts). `ConsoleFontNormal` and `ChatFontNormal`
  are Arial Narrow. A code-style look needs colour, not a fixed width, or a font we ship ourselves.
- **Colours:** `NORMAL_FONT_COLOR`, `RED_FONT_COLOR` and the rest are `ColorMixin` objects that the
  client builds at load from `C_UIColor.GetColors()`. Each also has a `_CODE` string
  (`|cAARRGGBB`). `CreateColor(r, g, b, a)` and `color:WrapTextInColorCode(text)` are available.
- **Escape to close:** `UISpecialFrames` still works but needs a **global frame name**, which
  breaks our no-globals rule. 12.x adds `RegisterGameMenuEscHandler(GameMenuEscPriority.AddOn, fn)`,
  which takes a function and needs no global.

## Sources

| Ref | Source | Trust |
|---|---|---|
| [ui] | Blizzard UI source, Forever build 1.60.1 (71139), Gethe/wow-ui-source `forever` branch at commit `d9c22e32cb` (https://github.com/Gethe/wow-ui-source/tree/d9c22e32cb240afb82bb2ecefbb78ef935333f59). Paths below are relative to `Interface/AddOns/`. Main files: `Blizzard_SharedXML/` (`Blizzard_SharedXML.toc`, `Mainline/SharedUIPanelTemplates.{xml,lua}`, `Camelot/SharedUIPanelTemplates.lua`, `PortraitFrame.lua`, `Shared/InputBox/InputBoxTemplates.{xml,lua}`, `Shared/Scroll/*`, `DataProvider.lua`, `SecureScrollTemplates.{xml,lua}`, `SecureUIPanelTemplates.xml`), `Blizzard_UIPanelTemplates/`, `Blizzard_MacroUI/`, `Blizzard_StaticPopup/`, `Blizzard_StaticPopup_Game/`, `Blizzard_Fonts_Shared/`, `Blizzard_SharedXMLBase/Color.lua`, `Blizzard_UIParentPanelManager/Shared/UIParentPanelManager.lua`, `Blizzard_GameMenuEsc/`, `Blizzard_AutoComplete/AutoComplete.lua`, `Blizzard_ChatFrameBase/Shared/ChatFrameEditBox.lua`, `Blizzard_GlueXML/Mainline/AccountLogin.lua`, `Blizzard_APIDocumentationGenerated/{SimpleEditBoxAPI,SimpleFrameAPI,UIMacros,MacroConstants,RestrictedActions,UIColor}Documentation.lua` | Primary (shipped client code). Blizzard copyright, read for facts only. |
| [bir-api] [bir-tpl] [bir-gs] | Ketho/BlizzardInterfaceResources, `forever` branch at `e230342a47` (labelled 1.60.1 (70938), one build older than [ui]): `Resources/GlobalAPI.lua` (C API functions exported by the client), `Resources/Templates.lua` (every XML template the client loaded), `Resources/GlobalStrings/enUS.lua` | Primary data, dumped from the client |
| [wiki-cm] [wiki-em] [wiki-gmi] [wiki-gnm] [wiki-dm] [wiki-gibn] | https://warcraft.wiki.gg/wiki/API_CreateMacro, `API_EditMacro`, `API_GetMacroInfo`, `API_GetNumMacros`, `API_DeleteMacro`, `API_GetMacroIndexByName` (all last edited 2026-08-10) | Community reference. Used only where Blizzard publishes no docs (the legacy macro globals). |
| [wiki-eb] | https://warcraft.wiki.gg/wiki/UIOBJECT_EditBox (last edited 2026-10-21) | Community reference. Says nothing about units or `|` handling, so no claim rests on it. |
| [harness] | Our own `Debug/Harness.lua` and `Debug/Cases.lua`, already run in game (runs 1 and 2) | In-game evidence for the templates it uses |

Permalink pattern for [ui]: `https://github.com/Gethe/wow-ui-source/blob/d9c22e32cb240afb82bb2ecefbb78ef935333f59/Interface/AddOns/<path>#L<n>`.

---

## 0. Which Blizzard files load on Forever

Forever's game type is `camelot`. The TOCs gate files by game type, and `camelot` counts as a
member of the `mainline` family:

- Lines such as `Mainline\QuestUtilsOverrides.lua [AllowLoadGameType mainline] [ExcludeLoadGameType camelot]`
  only make sense if `mainline` already includes `camelot` ([ui] `Blizzard_FrameXMLUtil/Blizzard_FrameXMLUtil.toc` L10,
  `Blizzard_StatusTrackingBar/Blizzard_StatusTrackingBar.toc` L11–12, `Blizzard_Minimap/Blizzard_Minimap.toc` L13).
- `[Family]` expands to `Mainline` on Forever. For example, `Blizzard_SharedXML.toc` loads
  `[Family]\SharedUIPanelTemplates.lua`, then `Camelot\SharedUIPanelTemplates.lua [AllowLoadGameType camelot]`,
  which overrides a single mixin method defined in the Mainline file ([ui] `Blizzard_SharedXML/Blizzard_SharedXML.toc` L190–193).
- Forever's visual changes to frames are small: a 28×28 close button anchored at (0, 3)
  ([ui] `Blizzard_SharedXML/Camelot/SharedUIPanelTemplates.lua` L1–5) and different metal corner
  atlases ([ui] `Blizzard_SharedXML/Camelot/NineSliceLayoutOverrides.lua`).

So the Mainline (retail) templates are what we get. [bir-tpl] confirms that each template named
below was loaded in a real Forever client.

## 1. Templates

### 1.1 Window frames

| Template | Defined at [ui] | What it gives |
|---|---|---|
| `PortraitFrameTemplate` | `Blizzard_SharedXML/Mainline/SharedUIPanelTemplates.xml` L658 (base L563–616) | NineSlice border, rock background, `TitleContainer.TitleText` (GameFontNormal), round `PortraitContainer.portrait` (62×62, masked) top left, `CloseButton` (`UIPanelCloseButtonDefaultAnchors`). Mixin `PortraitFrameMixin` (`PortraitFrame.lua` L32–96): `SetTitle`, `SetTitleFormatted`, `SetPortraitToAsset(texture)`, `SetPortraitShown`, `SetBorder(layout)`. |
| `ButtonFrameTemplate` | same file L711 (base L677–709) | Everything in the portrait frame plus `Inset` (`InsetFrameTemplate`, from (4, −60) to (−6, 26)), leaving a 26 px button bar at the bottom. Helpers in `Mainline/SharedUIPanelTemplates.lua`: `ButtonFrameTemplate_HidePortrait` / `ShowPortrait` (L111–125, which also moves the title and inset), `HideButtonBar` / `ShowButtonBar` (L66–72), `HideAttic` / `ShowAttic` (L74–88). `MagicButtonTemplate` (XML L749) is a `UIPanelButtonTemplate` that snaps to the bottom corners with the right border art. |
| `BasicFrameTemplateWithInset` | `Blizzard_UIPanelTemplates/Mainline/UIPanelTemplates.xml` L602 (base `BaseBasicFrameTemplate` L514, `BasicFrameTemplate` L575) | Older textured frame: `TitleText` FontString (not `TitleContainer`), `TitleBg`, `CloseButton`, a marble `InsetBg` with its border textures. No portrait, no mixin, so no `SetTitle`. Loaded by `Blizzard_UIPanelTemplates`, a dependency of `Blizzard_FrameXML`, so it is always present in game. Already used by our [harness]. |
| `DefaultPanelTemplate` | `Blizzard_SharedXML/Mainline/SharedUIPanelTemplates.xml` L528 (base L478) | NineSlice border (layout `ButtonFrameTemplateNoPortrait`), `TitleContainer.TitleText`, rock background. **No close button and no inset.** Mixin `DefaultPanelMixin` gives `SetTitle`. `DefaultPanelFlatTemplate` (L549) is the same with a flat background. |

`TitledPanelMixin` (`PortraitFrame.lua` L1–30) provides `SetTitle`, `SetTitleColor`,
`SetTitleOffsets` and the rest to both the portrait and default panels.

### 1.2 Multi-line text input

**`InputScrollFrameTemplate`** ([ui] `Blizzard_SharedXML/Shared/InputBox/InputBoxTemplates.xml` L72–177,
Lua in `InputBoxTemplates.lua` L82–129):

- A `ScrollFrame` (inherits `ScrollFrameTemplate`, so it gets the modern scroll bar) with the
  common input-box border textures, a scroll child `EditBox` (`multiLine`,
  `countInvisibleLetters="true"`, `autoFocus="false"`, font `GameFontHighlightSmall`), grey
  placeholder text `EditBox.Instructions` (GameFontNormalSmall), and a **character counter**
  `CharCount` (GameFontDisableLarge) in the bottom-right corner.
- Settings go in KeyValues: `maxLetters` (default 0), `instructions`, `hideCharCount`. On load it
  calls `EditBox:SetMaxLetters(self.maxLetters)` (L90).
- The counter shows the **letters left** (`GetMaxLetters() - GetNumLetters()`, L112), not "n/255",
  and moves left when the scroll bar is shown. With `maxLetters = 0` it would show a negative number,
  so we would hide it (`hideCharCount`) and draw our own.
- `OnTextChanged` is taken by `InputScrollFrame_OnTextChanged`. To add our own handler we must
  `HookScript("OnTextChanged", ...)` or call it from ours.

**`ScrollingEditBoxTemplate`** ([ui] `Blizzard_SharedXML/Shared/Scroll/ScrollTemplates.xml` L21–44,
`ScrollTemplates.lua` L1–288):

- A bare `Frame` with a `WowScrollBox` holding an `EventEditBox` (`multiLine`). **No border, no
  scroll bar and no counter.** You add a `MinimalScrollBar` and register it with
  `ScrollUtil.RegisterScrollBoxWithScrollBar(frame:GetScrollBox(), bar)`.
- Settings go in KeyValues: `fontName` (required, `assert` at L18), `defaultFontName`,
  `maxLetters`, `defaultText` (placeholder), `fontColor`, `defaultFontColor`.
- It is a `CallbackRegistryMixin` and fires `OnTextChanged(editBox, userChanged)`,
  `OnCursorChanged`, `OnEnterPressed`, `OnEscapePressed`, `OnFocusGained/Lost`, `OnKeyDown`, `OnTabPressed`
  (L2–13, L216–221). Subscribe with `frame:RegisterCallback("OnTextChanged", fn, owner)`.
  Enter inserts `\n` and Escape clears focus by default (L63–75).
- Wrapper methods: `GetText`, `SetText` (through `ApplyText`), `Insert`, `ClearText`,
  `SetFocus`, `ClearFocus`, `SetEnabled`, `GetEditBox()` for the raw EditBox (L123).

**Blizzard's macro editor** uses neither template. It uses a plain `EditBox` inside a
`MacroFrameScrollFrameTemplate` (a `ScrollFrameTemplate` with scroll-bar offsets) and the classic
`ScrollingEdit_OnTextChanged` / `ScrollingEdit_OnCursorChanged` / `ScrollingEdit_OnUpdate`
helpers to keep the cursor in view ([ui] `Blizzard_MacroUI/Mainline/Blizzard_MacroScrollFrame.xml` L3–9,
`Blizzard_MacroUI.xml` L117–147, `InputBoxTemplates.lua` L21–60).

### 1.3 Buttons

- `UIPanelButtonTemplate` ([ui] `Mainline/SharedUIPanelTemplates.xml` L315): the standard red
  button, 40×22 by default. It inherits `UIPanelButtonNoTooltipTemplate`, which grows to fit its
  text with 40 px padding (`SecureUIPanelTemplates.xml` L39–45). `UIPanelButtonMixin:OnEnter`
  shows `self.tooltipText` as a tooltip (`Mainline/SharedUIPanelTemplates.lua` L225–233).
- `UIPanelCloseButton` (XML L148): the red X. Its `OnClick` is `UIPanelCloseButton_OnClick`
  (Lua L152–164), which asks `parent.onCloseCallback` and then calls `HideUIPanel(parent)`. See
  §5.3 for why that matters in combat.
- Tabs: the macro window uses `PanelTopTabButtonTemplate` (XML L1006) with
  `PanelTemplates_SetNumTabs` / `PanelTemplates_SetTab` (Lua L542 onward), which fits an
  account/character choice.

### 1.4 Lists

- **Use `ScrollBox` + `DataProvider`.** Blizzard says so itself: "All code in this file are
  deprecated. All variations of HybridScrollFrame and FauxScrollFrame are deprecated. It is VERY
  HIGHLY encouraged to ... choose the ScrollBox API" ([ui] `Blizzard_SharedXML/SecureScrollTemplates.lua` L1–4,
  and the comment above `HybridScrollFrame.lua` in the TOC, L239).
  `FauxScrollFrameTemplate` still exists (`SecureScrollTemplates.xml` L158) for old add-ons.
- The pieces:
  - `WowScrollBoxList` (`Shared/Scroll/ScrollTemplates.xml` L4), a frame with `ScrollBoxListMixin`.
  - `MinimalScrollBar` (`Shared/Scroll/MinimalScrollBar.xml` L15), a thin 8 px bar.
  - `CreateScrollBoxListLinearView(top, bottom, left, right, spacing)` (`Shared/Scroll/ScrollBoxLinearView.lua` L246).
    Then `view:SetElementInitializer(templateOrFrameType, initializer)` (`ScrollBoxListView.lua` L496)
    and `view:SetElementExtent(h)` (`ScrollBoxLinearView.lua` L102) for fixed row heights.
  - `ScrollUtil.InitScrollBoxListWithScrollBar(scrollBox, scrollBar, view)` (`Shared/Scroll/ScrollUtil.lua` L137).
    `ScrollUtil.AddManagedScrollBarVisibilityBehavior` (L350) hides the bar when nothing scrolls.
  - `CreateDataProvider(tbl)` (`DataProvider.lua` L277), with `Insert`, `InsertTable`, `Flush`,
    `Remove`, `GetSize` (L50–267). Then `scrollBox:SetDataProvider(dp, retainScrollPosition)`
    (`ScrollBox.lua` L703). `ScrollToElementData(elementData, alignment)` (L855) scrolls to an item.
- The Blizzard macro list is a `ScrollBoxSelectorTemplate` (a grid of icon buttons built on the
  same ScrollBox code), with `SetSelectionsDataProvider(getInfo, getCount)`, a stride of 6 and
  `SetSelectedCallback` ([ui] `Blizzard_MacroUI/Blizzard_MacroUI.xml` L98–107, `Blizzard_MacroUI.lua` L64–95, L180–201).

### 1.5 Dialogs (`StaticPopupDialogs`)

- `StaticPopupDialogs` is still a global table of definitions, and `StaticPopup_Show(which, text_arg1, text_arg2, data, insertedFrame, customOnHideScript)`
  still shows one ([ui] `Blizzard_StaticPopup/StaticPopup.lua` L21, L309). Blizzard's own macro
  window registers `CONFIRM_DELETE_SELECTED_MACRO` this way (`Blizzard_MacroUI/Blizzard_MacroUI.lua` L4–14).
  `StaticPopup_AddDefinition(which, def)` (L28) is the same as assigning to the table.
- Callbacks receive the **dialog** first: `OnAccept(dialog, data, data2)`, `OnShow(dialog, data)`,
  `OnHide(dialog, data)` (L596, L644, L731). **Returning `true` from `OnAccept` keeps the dialog
  open** (`hide = not OnAccept(...)`, L731), so a name dialog can refuse a duplicate and stay up.
- Edit box: `hasEditBox = true`, `maxLetters`, `countInvisibleLetters`, `editBoxInstructions`,
  `editBoxWidth` (`Blizzard_StaticPopup_Game/GameDialog.lua` L236–262). Edit-box callbacks are
  `EditBoxOnEnterPressed(editBox, data)`, `EditBoxOnEscapePressed(editBox, data)` and
  `EditBoxOnTextChanged(editBox, data)` (`Blizzard_StaticPopup/SharedTemplates.lua` L44–80).
  Read the text with `dialog:GetEditBox():GetText()` (`GameDialog.lua` L574–580).
  `hasDropdown` exists too (L266), but we found no documented way to fill it.
- **Restrictions found:**
  - Only **four** shared dialog frames exist (`StaticPopup1`–`4`, `GameDialog.xml` L348–365).
    If all are busy, `StaticPopup_Show` calls `OnCancel` and returns nil (`StaticPopup.lua` L396–401).
  - `editBoxSecureText` errors when the caller is tainted (L323–325). We don't need it.
  - Our callbacks run directly inside Blizzard's shared dialog code, without `securecallfunction`
    (L596, L731). Add-on code in a shared Blizzard frame is the classic way to spread taint. We found
    no Blizzard note that forbids add-on dialogs, but whether ours taints later Blizzard popups
    needs an in-game check with `taintLog`.

## 2. Multi-line EditBox behaviour

API signatures are from [ui] `Blizzard_APIDocumentationGenerated/SimpleEditBoxAPIDocumentation.lua`.

| Question | Answer | Source |
|---|---|---|
| `HighlightText(start, stop)` units | `start` defaults to 0 and `stop` to −1 (L435–444). The docs give no units, but Blizzard's callers pass **byte lengths**: `editBox:HighlightText(strlen(editBoxText), strlen(newText))` selects exactly the text appended after `editBoxText`. So offsets are **0-based, in bytes, with `stop` exclusive**. `HighlightText(0, 0)` clears the selection. | [ui] `Blizzard_AutoComplete/AutoComplete.lua` L409, `Blizzard_ChatFrameBase/Shared/ChatFrameEditBox.lua` L538, `Blizzard_SharedXML/Shared/InputBox/InputBoxTemplates.lua` L18 |
| `GetCursorPosition` / `SetCursorPosition` | Bytes. Blizzard calls `SetCursorPosition(strlen(text))` to put the cursor at the end, and has a separate **`GetUTF8CursorPosition()`** for the position in characters, which it compares with `strlenutf8(text)`. This matches run 1 of our [harness]. Both getters are tagged `SecretReturnsForAspect = { Cursor, Text }` (L87–99, L381–393). `SetCursorPosition` checks the `ScriptedInput` forbidden aspect (L646–656). Neither applies to our own, untainted EditBox. | [ui] `AutoComplete.lua` L410, L415, L459; `ChatFrameEditBox.lua` L525 |
| Spans from our AST | The AST spec stores 1-based, inclusive byte offsets (`docs/spec/ast.md` L44). For a span `[s, e]` call `HighlightText(s - 1, e)`. | derived |
| `SetMaxLetters` / `SetMaxBytes` | Both exist (L759–777), with `GetMaxLetters` / `GetMaxBytes`. Letters = characters: the macro window shows `MACROFRAME_CHAR_LIMIT` ("%d/255 Characters Used") from `GetNumLetters()`, on an EditBox with `letters="255"`. A limit **truncates input**, so a pasted macro over the limit loses its tail before we ever see it. | [ui] `Blizzard_MacroUI/Blizzard_MacroUI.xml` L123, L134; [bir-gs] `MACROFRAME_CHAR_LIMIT` |
| `SetCountInvisibleLetters(bool)` | Exists (L636–643). Blizzard sets `countInvisibleLetters="true"` on the macro box and on `InputScrollFrameTemplate`. We read it as "escape sequences such as `|cff…` count towards the letter count", but no doc says so. | [ui] as above, `InputBoxTemplates.xml` L150. Exact meaning: needs in-game check. |
| `OnTextChanged(self, userInput)` | The second argument is true for typing or pasting and false for `SetText`. Blizzard comments: "We're going to be setting the text programatically which will clear the userInput flag on the editBox". `EventEditBox` and `ScrollingEditBoxTemplate` pass it on as `userChanged`. Script handlers are not in the generated docs. | [ui] `AutoComplete.lua` L401, `ChatFrameEditBox.lua` L486, L530; `Shared/Scroll/ScrollTemplates.lua` L216 |
| How a pasted `|` arrives | The login screen reads its user-name EditBox and runs `string.gsub(username, "||", "|")` before logging in, so **a typed or pasted `|` comes back from `GetText()` as `||`**. Not documented anywhere. For a macro the questions are whether Blizzard's macro editor saves `||` or `|`, and what `GetMacroBody` returns. | [ui] `Blizzard_GlueXML/Mainline/AccountLogin.lua` L213. Needs in-game check. |
| **Checked in game (after #29)** | A typed `|` comes back from `GetText()` as `||` (`a|b` → `a||b`, 4 bytes). A 7,893-byte paste arrived whole, with no hidden limit. We save the box text as it is, as Blizzard's macro window does, so the 255 counter counts the box text. | `/bpm debug` cases `ui.pipe`, `ui.long` |
| Other useful calls | `GetNumLetters`, `GetNumLines`, `Insert`, `ClearHighlightText`, `SetHighlightColor`, `SetTextInsets`, `SetSpacing`, `SetFontObject`, `GetDisplayText`. `SetSecurityDisablePaste()` exists and is used by Group Finder to block pasting, so **paste can be turned off per box**. Not on by default. | [ui] SimpleEditBoxAPIDocumentation.lua; `Blizzard_GroupFinder/Mainline/LFGList.lua` L4790 |

## 3. Macro API on Forever

### 3.1 Signatures

None of the legacy macro globals is in `Blizzard_APIDocumentationGenerated`. Only
`C_Macro.GetMacroName`, `C_Macro.GetSelectedMacroIcon`, `C_Macro.RunMacroText`,
`C_Macro.SetMacroExecuteLineCallback` and the `UPDATE_MACROS` event are documented
([ui] `UIMacrosDocumentation.lua` L10–73). [bir-api] confirms that the client exports all of the
globals below (`GlobalAPI.lua` L5157, 5175, 5224, 5578, 5580, 5581, 5673, 6280).

| Function | Signature | Evidence |
|---|---|---|
| `CreateMacro` | `index = CreateMacro(name, icon, body, perCharacter)`. `icon` is a fileID or texture path. `body` may be nil. `perCharacter = true` creates a character macro. Returns the new macro's absolute index. Errors when the tab is full. | [ui] `Blizzard_MacroUI/Blizzard_MacroIconSelector.lua` L108–109 (`CreateMacro(text, iconTexture, nil, isCharacterMacro) - macroFrame.macroBase`); [wiki-cm] |
| `EditMacro` | `index = EditMacro(indexOrName, name, icon, body)`. Pass nil to leave a field unchanged. Returns the **new** index, which changes when a rename re-sorts the list. | [ui] `Blizzard_MacroUI.lua` L364 (`EditMacro(actualIndex, nil, nil, text)`), `Blizzard_MacroIconSelector.lua` L112; [wiki-em] |
| `DeleteMacro` | `DeleteMacro(indexOrName)`. Later macros shift down by one. | [ui] `Blizzard_MacroUI.lua` L314–324; [wiki-dm] |
| `GetMacroInfo` | `name, icon, body = GetMacroInfo(indexOrName)`. Returns nil for an empty slot. | [ui] `Blizzard_MacroUI.lua` L184–191, L299; [wiki-gmi] |
| `GetMacroBody` | `body = GetMacroBody(indexOrName)` | [bir-api] only (no Blizzard caller). Wiki page not fetched. |
| `GetNumMacros` | `numAccount, numCharacter = GetNumMacros()` | [ui] `Blizzard_MacroUI.lua` L182, L286; [wiki-gnm] |
| `GetMacroIndexByName` | `index = GetMacroIndexByName(name)`. Returns **0** when not found, and "seems" to return the first match when names repeat. | [wiki-gibn] only |
| `PickupMacro` | `PickupMacro(indexOrName)` puts the macro on the cursor (drag to a bar). | [ui] `Blizzard_MacroUI.lua` L40–43, L94 |
| `C_Macro.GetMacroName` | `name? = C_Macro.GetMacroName(macroId)` | [ui] `UIMacrosDocumentation.lua` L10–24 |

### 3.2 Index split, limits and names

- `Constants.MacroConsts.MAX_ACCOUNT_MACROS = 120` and `MAX_CHARACTER_MACROS = 30` on Forever
  ([ui] `MacroConstantsDocumentation.lua` L10–11). The wiki's `CreateMacro` page still says 18 per
  character, so read the constants, as CLAUDE.md already says.
- **Absolute index = tab base + position.** Account macros are `1 … numAccount` (base 0). Character
  macros are `MAX_ACCOUNT_MACROS + 1 … MAX_ACCOUNT_MACROS + numCharacter` (base 120), with no gap even
  when the account tab is not full. The Blizzard UI does exactly this with `macroBase` and
  `GetMacroDataIndex(i) = macroBase + i` ([ui] `Blizzard_MacroUI.lua` L164–178, L262–264).
- The "tab is full" check in Blizzard's UI is `numMacros < macroMax` (L217–218).
- **Name:** the name box has `letters="16"` and the prompt says "Enter Macro Name (Max 16 Characters):"
  ([ui] `Blizzard_SharedXML/Mainline/SharedUIPanelTemplates.xml` L1845; [bir-gs] `MACRO_POPUP_TEXT`).
  Before saving, the UI strips double quotes with `gsub(text, "\"", "")` ([ui] `Blizzard_MacroIconSelector.lua` L106).
  The client itself allows duplicate names ([wiki-cm]). Whether `CreateMacro` accepts a name over 16
  characters is undocumented.
- **Default icon:** `QUESTION_MARK_ICON = "INTERFACE\\ICONS\\INV_MISC_QUESTIONMARK.BLP"`
  ([ui] `Blizzard_FrameXMLBase/Constants.lua` L588). With `#showtooltip`, the question mark makes the
  bar show the spell's icon. Whether that works for a texture path, or needs the fileID
  (134400 on the wiki), needs an in-game check.

### 3.3 `UPDATE_MACROS`

- Documented as `UPDATE_MACROS`, `SynchronousEvent = true`, no payload ([ui] `UIMacrosDocumentation.lua` L65–72).
- The macro window registers it only while shown, and on each event refreshes its list and
  re-selects by **position** ([ui] `Blizzard_MacroUI.lua` L110–137). An add-on that keeps "the macro
  I opened" must re-find it after every `UPDATE_MACROS`, because a create, delete or rename by anyone
  (Blizzard's window included) shifts indexes.

### 3.4 Protected or restricted?

- The generated docs have no entry for these functions, so there is no `HasRestrictions` flag to read.
  The documented `C_Macro.RunMacroText` and `SetMacroExecuteLineCallback` do carry
  `HasRestrictions = true` (L43, L55). We don't call them.
- The wiki marks `CreateMacro`, `EditMacro` and `DeleteMacro` as **restricted / `#nocombat`**
  ("cannot be called while in combat") since 2.0.1 ([wiki-cm], [wiki-em], [wiki-dm]). This rests on the
  wiki alone, but matches CLAUDE.md and the existing combat queue.
- `RestrictedActionsDocumentation.lua` lists only the generic machinery (`InCombatLockdown`,
  `IsAddOnRestrictionActive`, `ADDON_ACTION_BLOCKED`, `MACRO_ACTION_BLOCKED`, ...), not a list of
  functions. Whether `EditMacro` is blocked under the *Encounter*, *ChallengeMode* or *Map*
  restriction types stays open (#24), as `addon-patterns.md` §4 already noted.

### 3.5 Editing a macro that sits on an action bar

The Blizzard macro window does **nothing** special: Save calls `EditMacro(index, nil, nil, text)` and
refreshes its own list ([ui] `Blizzard_MacroUI.lua` L360–368). No Lua code touches action slots after
a macro edit. The only Lua handler of `UPDATE_MACROS` is the macro window itself. Action buttons react
to `ACTIONBAR_SLOT_CHANGED` (`Blizzard_ActionBar/Shared/ActionButton.lua` L216, L981). Keeping the
bar slot pointed at the right macro after a rename re-sorts the list therefore happens in the client,
not in the UI. Whether the bar keeps the macro after (a) a body edit, (b) a rename that changes the
index, and (c) a delete of an earlier macro needs an in-game check.

## 4. Fonts and colours

### 4.1 Font objects

| Use | Font object | Defined at [ui] `Blizzard_Fonts_Shared/` |
|---|---|---|
| Body text, white | `GameFontHighlight` (FRIZQT 12) | `Shared/FontStyles.xml` L62 |
| Headings and labels, gold | `GameFontNormal` (`SystemFont_Shadow_Med1`, FRIZQT 12) | L50; `Shared/Fonts.xml` L275–277 |
| Small text and the macro editor's own font | `GameFontHighlightSmall` | `Shared/FontStyles.xml` L92; used by `Blizzard_MacroUI.xml` L144 |
| Disabled or placeholder text | `GameFontDisable`, `GameFontDisableLarge` | L86 |
| Errors, OK | `GameFontRed`, `GameFontGreen` | L66, L70 |
| Larger | `GameFontNormalLarge`, `GameFontHighlightMedium` | L172, L260 |
| "Console" style | `ConsoleFontNormal`, `ConsoleFontSmall`, `ChatFontNormal` (all `NumberFont_Shadow_*`, **Arial Narrow**) | `Shared/Fonts.xml` L1373–1383; `Mainline/Fonts.xml` L775–777 |

**Monospace:** none. The full set of font files referenced by `Blizzard_Fonts_Shared` is `2002`, `ARHei`,
`arheiuhk_bd`, `ARIALN`, `ARKai_C`, `ARKai_T`, `bHEI00M`, `bHEI01B`, `bKAI00M`, `blei00d`, `FRIZQT__`,
`FRIZQT___CYR`, `K_Damage`, `K_Pagetext`, `MORPHEUS(_CYR)`, `SKURRI(_CYR)`, all proportional. The
`_Mono_` in `NumberFont_OutlineThick_Mono_Small` is not a fixed-width font: it is ARIALN 12 with an
outline (`Mainline/GameFonts.xml` L59–61). For M2, code-style segments should differ by colour, and
perhaps by `ChatFontNormal`. A real monospace font would mean shipping an OFL-licensed `.ttf` under
our folder and calling `SetFont` with its path. That is for the M3 Code view and a separate decision.

### 4.2 Colours

- `CreateColor(r, g, b, a)` returns a `ColorMixin` ([ui] `Blizzard_SharedXMLBase/Color.lua` L3).
  Methods: `GetRGB`, `GetRGBA`, `SetRGBA`, `IsEqualTo`, `GenerateHexColor`, `GenerateHexColorMarkup`
  (`|c` + AARRGGBB), `WrapTextInColorCode(text)`. Globals `WrapTextInColorCode(text, hex)` and
  `WrapTextInColor(text, color)` exist too (L9–78). `CreateColorFromHexString` lives in
  `Blizzard_SharedXML/ColorUtil.lua` L10.
- `NORMAL_FONT_COLOR`, `HIGHLIGHT_FONT_COLOR`, `RED_FONT_COLOR`, `GREEN_FONT_COLOR`, `GRAY_FONT_COLOR`
  and the rest are **not written in Lua**. At load, `Color.lua` L80–88 loops over
  `C_UIColor.GetColors()` and sets `_G[baseTag]` to a `ColorMixin` and `_G[baseTag.."_CODE"]` to its
  markup string. So the names and values come from client data, and a list must be taken in game.
  Blizzard's macro window uses `RED_FONT_COLOR.r/.g/.b` (`Blizzard_MacroUI.lua` L243), so that one exists.

## 5. Other things that could trip up a first window

### 5.1 Escape to close

- `UISpecialFrames` is still a list of **frame names**, and `CloseSpecialWindows` hides
  `_G[name]` for each entry. It runs via `securecall` from `CloseWindows`, which is registered as a
  `GameMenuEscPriority.AddOnPost` handler ([ui] `Blizzard_UIParentPanelManager/Shared/UIParentPanelManager.lua` L21–27, L1104–1116, L1168, L1190).
  **Using it needs a global frame name**, which our no-globals convention forbids unless we allow one
  exception.
- **Checked in game (after #29): don't use `RegisterGameMenuEscHandler` from an add-on.** Closing our
  window with Escape through it raised "BlueprintMacro has been blocked from an action only available
  to the Blizzard UI": the add-on handler taints Blizzard's Escape chain. We use one named frame in
  `UISpecialFrames` instead (CLAUDE.md → Conventions). The notes below are kept as found.
- New in this code base: `RegisterGameMenuEscHandler(priority, handler)`. The handler is a function
  that returns true when it used the key. Blizzard documents `GameMenuEscPriority.AddOn = 8` as "For
  addons whose handler order is generally unimportant", runs handlers in priority order through
  `securecallfunction`, and its own LoadOnDemand UIs use it
  ([ui] `Blizzard_GameMenuEsc/Blizzard_GameMenuEsc.lua` L6–60, L76–110;
  e.g. `Blizzard_Professions/Blizzard_ProfessionsRegistration.lua` L37). Needs no global.
- A focused EditBox gets Escape first. Both edit templates clear focus on Escape
  (`InputBoxTemplates.lua` L127; `ScrollTemplates.lua` L71–75), so the first Escape unfocuses the
  paste box and the second closes the window. Blizzard's macro window behaves the same.

### 5.2 Strata, levels and moving

- Blizzard's macro window is `toplevel="true"`, `movable="true"`, `enableMouse="true"`, parented to
  `UIParent`, on the default (MEDIUM) strata, with some child buttons on HIGH. Its name popup is HIGH
  ([ui] `Blizzard_MacroUI.xml` L25, L87, L98; `Blizzard_MacroIconSelector.xml`). StaticPopups use
  `toplevel` with a HIGH cover frame (`GameDialog.xml` L51, L163).
- `SetMovable`, `RegisterForDrag`, `StartMoving(alwaysStartFromMouse)`, `StopMovingOrSizing`,
  `SetClampedToScreen`, `SetToplevel`, `SetFrameStrata` and `Raise` are documented. Several carry
  `IsProtectedFunction = true` ([ui] `SimpleFrameAPIDocumentation.lua` L1000, L1054, L1207, L1293,
  L1405, L1496, L1548–1580). Our understanding, from the wiki and not from these docs, is that this
  only bites on *protected* frames in combat. Our window has no secure children, so it should not be
  affected, but this needs a check.
- `SetUserPlaced` and `SetDontSavePosition` exist (L1228, L1508). The client's own position saving
  (layout-cache) needs a named frame, so with an unnamed frame we save the anchor ourselves in
  SavedVariables (`GetPoint()` after `StopMovingOrSizing`). Map #25 already plans that (schema v2).

### 5.3 Panel manager and combat

- **Don't register in `UIPanelWindows`.** The macro window does, with
  `{ area = "left", pushable = 1, ... }`, and opens with `ShowUIPanel` ([ui] `Blizzard_MacroUI.lua` L2, L16–18).
  But `ShowUIPanel` and `HideUIPanel` refuse in combat when the caller is not secure: "We no longer allow
  addons to show or hide UI panels in combat" (`UIParentPanelManager.lua` L853–861, L885–887, L919–921).
  A plain frame with no `area` attribute just calls `frame:Show()` / `frame:Hide()`, which are not protected.
- **The template close button goes through `HideUIPanel`.** `UIPanelCloseButton_OnClick` calls
  `HideUIPanel(parent)` (`Mainline/SharedUIPanelTemplates.lua` L152–164), and so does
  `HideParentPanel` (L190–192). For our unregistered frame that ends in `frame:Hide()`, but only after
  `CheckProtectedFunctionsAllowed()`. Whether `issecure()` is false there when the button belongs to an
  add-on frame, so the X would show "Interface action blocked" in combat, needs an in-game check. It is
  cheap to avoid: give the close button our own `OnClick` that calls `Hide()`.
- **Taint.** Using templates is normal and does not taint Blizzard code by itself. The riskier spots are
  (a) putting our callbacks into the shared StaticPopup frames (§1.5), (b) writing into Blizzard tables
  such as `UIPanelWindows`, and (c) hooking Blizzard frames. For (c), M2's fog item "Explain button in
  Blizzard's macro window" already says `hooksecurefunc` only.

### 5.4 Settings

M2 doesn't need a Settings panel. If one comes, `addon-patterns.md` §6 has the 12.x registration
(`Settings.RegisterCanvasLayoutCategory` and `RegisterAddOnCategory`). Nothing in the window design
depends on it.

## Recommendations for M2

| Part | Use | Why |
|---|---|---|
| Main window | `ButtonFrameTemplate` (portrait shown with a macro icon via `SetPortraitToAsset`, or hidden with `ButtonFrameTemplate_HidePortrait`) | It is what the Blizzard macro window uses, so it looks native on Forever (Camelot corners included). It gives `SetTitle`, a close button, an `Inset` for content and a bottom button bar for Open / Save / Save as new. `BasicFrameTemplateWithInset` works (the harness uses it) but is older art and lacks `SetTitle`. |
| Show and hide | Plain `Show()` / `Hide()` from `/bpm`, **not** `UIPanelWindows` / `ShowUIPanel` | Works in combat. Avoids the panel manager's combat refusal and writing into a Blizzard table. Override the close button's `OnClick` with `Hide()`. |
| Escape | One named frame (`BlueprintMacroFrame`) in `UISpecialFrames`. **Not** `RegisterGameMenuEscHandler`: in game it tainted Blizzard's Escape chain (see §5.1) | The standard way, closed by Blizzard's own secure path. The name is CLAUDE.md's one exception to no globals. |
| Paste box | `ScrollingEditBoxTemplate` plus a `MinimalScrollBar` inside a simple border, **no letter limit**. Our own counter label below it | Callback events with `userChanged`, a placeholder, no counter we have to hide. Must be uncapped so a 300-character macro arrives whole and Shorten can work. `InputScrollFrameTemplate` is the fallback if we want Blizzard's border for free, with `hideCharCount = true` and our own `OnTextChanged` hook. |
| 255 counter | Our `Utf8` count of the stored text (CLAUDE.md), not `GetNumLetters` | One source of truth that is tested outside the game. The `||` question (§2) decides whether we count the box text or the un-escaped text. |
| Span highlight from explanation or diagnostics | `editBox:HighlightText(s - 1, e)` with AST byte offsets, plus `SetCursorPosition(s - 1)` to scroll it into view | Bytes, 0-based, `stop` exclusive, as Blizzard's own callers use it. |
| Explanation panel | `WowScrollBoxList` + linear view + `CreateDataProvider`. One row per Clause with a FontString (`GameFontHighlight`, coloured with `WrapTextInColorCode`) | Variable-length lists without the deprecated Faux or Hybrid scroll frames. Rows can take `OnEnter` / `OnMouseDown` for hover and click highlighting. |
| Diagnostics list | Same as above, rows with a severity colour (`RED_FONT_COLOR`, `NORMAL_FONT_COLOR`) and a `UIPanelButtonTemplate` "Fix" button | Same pattern, and the list can scroll. |
| Buttons | `UIPanelButtonTemplate` (or `MagicButtonTemplate` along the bottom bar). Set `tooltipText` for the disabled-reason tooltip | The standard look. Built-in tooltip support. |
| Name dialog (Save as new) | Our own small panel (title, `InputBoxTemplate` with `SetMaxLetters(16)`, two `PanelTopTabButtonTemplate` tabs or radio buttons for account / character, OK / Cancel), opened over the window | It needs a tab choice a StaticPopup doesn't offer, an inline "name taken" or "tab full" message, and it keeps our code out of the four shared dialog frames. If we use a StaticPopup anyway, refuse inside `OnAccept` by returning `true`. |
| Confirm prompts | None in alpha.1 (map: no extra confirmation). If one is needed later, a StaticPopup is acceptable for a simple yes/no | Lowest effort. Taint risk is small without secure text. |
| Fonts | `GameFontNormal` for headings, `GameFontHighlight` for body text, `GameFontHighlightSmall` in the paste box (as the macro editor does), `GameFontDisable` for placeholders. Code-style segments in colour only | No monospace font ships with the client. Shipping one is an M3 decision. |
| Saving | Re-find the opened macro by name and body after each `UPDATE_MACROS` and before `EditMacro`. Compute tab ranges from `GetNumMacros()` and the constants. Scan only that tab's range with `GetMacroInfo` for the duplicate-name check (not `GetMacroIndexByName`, which searches everything and returns only the first match) | Indexes shift on every create, rename and delete, by us or by Blizzard's window. |

## Open questions (for the in-game test ticket)

1. **Pipes:** type and paste `/run print("a|b")` into (a) our EditBox and (b) Blizzard's macro editor. What
   does `GetText()` return (`|` or `||`)? What does `GetMacroBody` return after each is saved? Does the
   saved macro still run?
2. **`HighlightText` on multi-byte text:** in "üü/cast X", does `HighlightText(4, 9)` select exactly
   "/cast"? Confirms bytes, 0-based, `stop` exclusive.
3. **`SetCountInvisibleLetters`:** with it on and off, what does `GetNumLetters` give for
   `|cffff0000ab|r`?
4. **Uncapped paste:** with `SetMaxLetters(0)`, does a 1,000-character paste arrive whole? Is there a
   hidden default byte cap (`GetMaxBytes`, `GetVisibleTextByteLimit`)?
5. **Escape:** does a `RegisterGameMenuEscHandler(GameMenuEscPriority.AddOn, ...)` handler close our
   window, in and out of combat, without opening the game menu?
6. **Close button in combat:** does the template's X (`UIPanelCloseButton_OnClick` → `HideUIPanel`) close
   our add-on frame in combat, or show "Interface action blocked"?
7. **Moving in combat:** do `StartMoving` and `StopMovingOrSizing` work on our window in combat?
8. **Macro name:** does `CreateMacro` accept a 17-character name, a name with `"`, and a duplicate name
   in the same tab?
9. **Question-mark icon:** with `#showtooltip`, does `CreateMacro(name, QUESTION_MARK_ICON, body, ...)` (a path)
   behave like fileID 134400 (dynamic icon)?
10. **Action bars:** after (a) `EditMacro` changes only the body, (b) a rename moves the macro to a new
    index, and (c) a delete of an earlier macro shifts it, does the bar slot still hold the same macro?
11. **Indexes:** with 5 account and 2 character macros, are the character macros at 121–122? Does
    `CreateMacro` return the absolute index?
12. **Colour names:** dump the `baseTag` list from `C_UIColor.GetColors()` on Forever, to know which
    `*_FONT_COLOR` names we can rely on.
13. **StaticPopup taint (only if we use one):** with `/console taintLog 2`, show our dialog, then trigger a
    Blizzard popup that does a protected action. Does `taint.log` name us?
14. **Restrictions (#24):** `CreateMacro` / `EditMacro` out of combat inside a dungeon and during an
    encounter: `ADDON_ACTION_BLOCKED`, or fine?
