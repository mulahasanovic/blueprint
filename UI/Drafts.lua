-- Unsaved work that survives /reload and logout (#34): one draft per character in
-- BlueprintMacroDB.drafts. No frames here.
local _, ns = ...
ns.UI = ns.UI or {}

local Drafts = {}
ns.UI.Drafts = Drafts

function Drafts.key(name, realm)
    return (name or "?") .. "-" .. (realm or "?")
end

-- state: { text, open = { tab, name }?, icon?, name?, mine? }. mine: another such state, the unsaved macro you can
-- go back to after looking at a ready-made one (#94). name: what the name field said (a new
-- macro's name, or a rename in progress). An empty text with no open macro is forgotten.
local function copy(state)
    return { text = state.text, open = state.open, icon = state.icon, name = state.name }
end

function Drafts.save(db, key, state)
    if (state.text == nil or state.text == "") and not state.open then
        db.drafts[key] = nil
        return
    end
    db.drafts[key] = copy(state)
    db.drafts[key].mine = state.mine and copy(state.mine) or nil
end

function Drafts.load(db, key)
    return db.drafts[key]
end

-- What to show for a draft: { open = entry or nil, text, icon }. find(tab, name) looks the macro up
-- (UI.MacroList.find); a macro deleted meanwhile leaves the text as a new, unsaved macro.
function Drafts.resolve(draft, find)
    if not draft then
        return nil
    end
    local open = draft.open and find(draft.open.tab, draft.open.name) or nil
    return { open = open, text = draft.text or "", icon = draft.icon, name = draft.name,
        mine = draft.mine and copy(draft.mine) or nil }
end
