local _, ns = ...
local L = ns.L
print(L.HELLO, L["WITH_BRACKETS"])
print(L.MISSING_ONE)
print(L["MISSING_TWO"])
print(L["COND_" .. "help"]) -- built at runtime: not checked here
print(SOMEL.NOT_A_KEY)
