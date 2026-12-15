-- Explanation sentences → WoW text: a colour per segment kind, spell and item icons, and a hidden
-- |Hbpm:<node id>|h link on every segment tied to a node, so hovering or clicking it can highlight
-- that node's text (#30, docs/spec/explainer.md → segments). No frames here.
local _, ns = ...
ns.UI = ns.UI or {}

local ExplainText = {}
ns.UI.ExplainText = ExplainText

ExplainText.LINK = "bpm"

local COLOURS = {
    action = "ffffd100",    -- NORMAL_FONT_COLOR
    unit = "ff69ccf0",
    condition = "ff9fe870",
    code = "ffbbbbbb",
    number = "ffffffff",
    unknown = "ffff9933",   -- a spell the lookups couldn't find; warnings in the code box
    command = "ffd7a6ff",   -- code box only: /cast, #showtooltip
    error = "ffff4040",     -- code box only: errors
}
ExplainText.COLOURS = COLOURS
local DIMMED = "ff888888"

-- The code box returns a typed | as || (found in game, #29), which the game already displays as
-- one |. Only a lone | (from an inserted chat link) could start a WoW escape, so only that one is
-- doubled.
local function escape(text)
    return (text:gsub("||", "\0"):gsub("|", "||"):gsub("%z", "||"))
end
ExplainText.escape = escape

-- id → node for the document's tree (cached per parse).
local function nodes(doc)
    if doc.nodesFor ~= doc.result then
        local map = {}
        ns.Macro.Parser.walk(doc.result, function(n)
            map[n.id] = n
        end)
        doc.nodesById, doc.nodesFor = map, doc.result
    end
    return doc.nodesById
end

local function segmentText(doc, seg, followed)
    local text = escape(seg.text)
    if seg.kind == "text" then
        return text
    end
    local colour = COLOURS[seg.kind] or COLOURS.code
    local prefix = ""
    local node = seg.node and nodes(doc)[seg.node]
    if seg.kind == "action" and node and node.type == "action" then
        local found = doc.report.resolved[node]
        if found and found.icon then
            prefix = "|T" .. found.icon .. ":0|t "
        elseif not found and node.kind == "spell" and doc.lookup and doc.lookup.spell then
            colour = COLOURS.unknown
        end
    end
    if followed and seg.node ~= followed then
        colour = DIMMED
    end
    local out = prefix .. "|c" .. colour .. text .. "|r"
    if seg.node then
        out = "|H" .. ExplainText.LINK .. ":" .. seg.node .. "|h" .. out .. "|h"
    end
    return out
end

-- One sentence as WoW text. followed (optional): the id of the phrase to keep in colour; the others
-- are dimmed (the cursor is in its code, #45).
function ExplainText.render(doc, sentence, followed)
    local parts = {}
    for i, seg in ipairs(sentence.segments) do
        parts[i] = segmentText(doc, seg, followed)
    end
    return table.concat(parts)
end

-- The rows the explanation pane shows, in order: { kind = "summary"|"clause", line, id, text,
-- sentence }.
-- Notes are left to the Problems strip.
function ExplainText.rows(doc)
    local out = {}
    for _, line in ipairs(doc.explanation.lines) do
        if line.summary then
            out[#out + 1] = { kind = "summary", line = tonumber(line.id), id = line.summary.id,
                sentence = line.summary, text = ExplainText.render(doc, line.summary) }
        end
        for _, s in ipairs(line.clauses) do
            out[#out + 1] = { kind = "clause", line = tonumber(line.id), id = s.id,
                sentence = s, text = ExplainText.render(doc, s) }
        end
    end
    return out
end

-- The byte span { s, e } a link points at, or nil (not ours, unknown node, or an empty node).
function ExplainText.span(doc, link)
    local id = link:match("^" .. ExplainText.LINK .. ":(.+)$")
    local node = id and nodes(doc)[id]
    if node and node.e >= node.s then
        return { s = node.s, e = node.e }
    end
    return nil
end
