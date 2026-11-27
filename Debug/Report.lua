-- Formats debug results as plain text. Pure Lua 5.1, no WoW calls, so it is unit-tested.
local _, ns = ...
ns = ns or {}

local Report = {}
ns.Report = Report

-- One field on one line: newlines become " / ", and "|" becomes "\124" so neither the
-- table separator nor WoW's escape codes can be confused with the value.
function Report.clean(value)
    if value == nil then
        return ""
    end
    local s = tostring(value)
    s = s:gsub("\r\n", "\n"):gsub("[\r\n]", " / ")
    s = s:gsub("|", "\\124")
    return s
end

-- header: array of { label, value }. cases: array of { id = ... }. results: id -> { status, result, note }.
function Report.format(header, cases, results)
    local clean = Report.clean
    local out = { "```", "Blueprint Macro debug report" }
    for _, pair in ipairs(header) do
        out[#out + 1] = pair[1] .. ": " .. clean(pair[2])
    end

    local counts, order = {}, {}
    local rows = {}
    for _, case in ipairs(cases) do
        local r = results[case.id]
        local status = r and r.status or "not run"
        if not counts[status] then
            counts[status] = 0
            order[#order + 1] = status
        end
        counts[status] = counts[status] + 1
        rows[#rows + 1] = table.concat({
            case.id, clean(status), clean(r and r.result), clean(r and r.note),
        }, " | ")
    end

    local summary = {}
    for _, status in ipairs(order) do
        summary[#summary + 1] = status .. "=" .. counts[status]
    end
    out[#out + 1] = "summary: " .. table.concat(summary, ", ")
    out[#out + 1] = ""
    out[#out + 1] = "id | status | result | note"
    for _, row in ipairs(rows) do
        out[#out + 1] = row
    end
    out[#out + 1] = "```"
    return table.concat(out, "\n")
end

return Report
