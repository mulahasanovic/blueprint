-- An easter egg (user's idea): /payed, a misspelt /played, says what this character's play time
-- would cost as a subscription: the hours as 30-day months nonstop, at a basic monthly price.
-- Only reads the played time and prints a line; nothing else.
local _, ns = ...
local L = ns.L

local Payed = {}
ns.Payed = Payed

local MONTHLY_PRICE = 14.99 -- a basic one-month subscription, in the currency L.PAYED_LINE shows
local HOURS_PER_MONTH = 30 * 24

function Payed.summary(seconds)
    local hours = math.floor(seconds / 3600)
    local months = hours / HOURS_PER_MONTH
    return { hours = hours, months = months, cost = math.floor(months * MONTHLY_PRICE * 100 + 0.5) / 100 }
end

-- 1234567 → "1,234,567"
local function thousands(n)
    local s = tostring(n)
    local first = #s % 3
    if first == 0 then
        first = 3
    end
    return s:sub(1, first) .. s:sub(first + 1):gsub("(%d%d%d)", ",%1")
end

local asked = false -- only answer our own request, not a /played the player typed

ns.On("TIME_PLAYED_MSG", function(_, total)
    if not asked or (issecretvalue and issecretvalue(total)) or type(total) ~= "number" then
        return
    end
    asked = false
    local s = Payed.summary(total)
    ns.Print(L.PAYED_LINE:format(thousands(s.hours), s.months, MONTHLY_PRICE, s.cost))
end)

SLASH_BLUEPRINTPAYED1 = "/payed"
SlashCmdList.BLUEPRINTPAYED = function()
    asked = true
    RequestTimePlayed()
end
