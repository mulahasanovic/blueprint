-- The macro being edited and everything the engine says about it. Re-runs Parser, Validator and
-- Explainer when the text changes, and tells listeners. No frames here.
local _, ns = ...
ns.UI = ns.UI or {}

local Document = {}
ns.UI.Document = Document

local Mixin = {}

-- lookup: optional { spell = fn, item = fn } for the Validator (Core/Lookups.lua in game).
function Document.new(lookup)
    local d = { text = nil, lookup = lookup, listeners = {} }
    for k, v in pairs(Mixin) do
        d[k] = v
    end
    return d
end

-- fn(document, settled): settled when only what's said about the same text changed.
function Mixin:onChange(fn)
    self.listeners[#self.listeners + 1] = fn
end

-- typingAt: the caret while the player types, or nil. The name there isn't judged yet; self.pending then says
-- that setting the same text without typingAt will have more to say.
function Mixin:setText(text, typingAt)
    if text == self.text and not (self.pending and not typingAt) then
        return
    end
    local Macro = ns.Macro
    local settled = text == self.text
    self.text = text
    self.result = Macro.Parser.parse(text)
    self.report = Macro.Validator.validate(self.result, { lookup = self.lookup, typingAt = typingAt })
    self.pending = self.report.pending
    self.explanation = Macro.Explainer.explain(self.result, self.report, ns.L)
    self.count = Macro.Compiler.charCount(text)
    self.limit = Macro.Profiles.default.limit
    self.over = self.count > self.limit
    for _, fn in ipairs(self.listeners) do
        fn(self, settled)
    end
end
