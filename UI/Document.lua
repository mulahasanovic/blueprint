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

function Mixin:onChange(fn)
    self.listeners[#self.listeners + 1] = fn
end

function Mixin:setText(text)
    if text == self.text then
        return
    end
    local Macro = ns.Macro
    self.text = text
    self.result = Macro.Parser.parse(text)
    self.report = Macro.Validator.validate(self.result, { lookup = self.lookup })
    self.explanation = Macro.Explainer.explain(self.result, self.report, ns.L)
    self.count = Macro.Compiler.charCount(text)
    self.limit = Macro.Profiles.default.limit
    self.over = self.count > self.limit
    for _, fn in ipairs(self.listeners) do
        fn(self)
    end
end
