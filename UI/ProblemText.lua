-- The Problems strip's data (#31): one row per diagnostic, applying a fix, and Shorten's result.
-- No frames here. Messages use the same colours as the explanation (UI/ExplainText.lua).
local _, ns = ...
ns.UI = ns.UI or {}

local ProblemText = {}
ns.UI.ProblemText = ProblemText

-- What the button says when "Fix" isn't enough. With the wrong side, the spell may be the mistake instead.
local FIX_TEXTS = { rank = "UI_FIX_RANK", rankUnknown = "UI_FIX_RANK", wrongSide = "UI_FIX_SIDE" }

-- { severity, code, text, span = { s, e }, fix?, fixText?, shorten? } per diagnostic, in report order
-- (sorted by position).
function ProblemText.rows(doc)
    local out = {}
    for i, d in ipairs(doc.report.diagnostics) do
        out[i] = {
            severity = d.severity,
            code = d.code,
            text = ns.UI.ExplainText.render(doc, doc.explanation.diagnostics[i]),
            span = { s = d.s, e = math.max(d.e, d.s) },
            fix = d.fix,
            -- A rank may be there on purpose, so removing it is a choice and not a repair.
            fixText = d.fix and ns.L[FIX_TEXTS[d.code] or "UI_FIX"],
            shorten = d.code == "overLimit" or nil,
        }
    end
    return out
end

-- text with one fix edit applied.
function ProblemText.applyFix(text, fix)
    return ns.Macro.Compiler.apply(text, { fix })
end

-- What Shorten would make of the document: { text, before, after, fits }.
function ProblemText.shortened(doc)
    local C = ns.Macro.Compiler
    local text = C.apply(doc.text, C.shorten(doc.result)) or doc.text
    local after = C.charCount(text)
    return { text = text, before = doc.count, after = after, fits = after <= doc.limit }
end
