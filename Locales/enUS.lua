local _, ns = ...

-- Missing keys fall back to the key itself, so a forgotten string is visible, not an error.
-- Dev builds also report each missing key once.
--@debug@
local reported = {}
--@end-debug@
local L = setmetatable({}, { __index = function(_, key)
    --@debug@
    if not reported[key] then
        reported[key] = true
        geterrorhandler()("Blueprint Macro: missing locale key " .. tostring(key))
    end
    --@end-debug@
    return key
end })
ns.L = L

L.ADDON_TITLE = "Blueprint Macro"
L.VERSION_LINE = "version %s"
L.UNKNOWN_SUBCOMMAND = "unknown command \"%s\". Try /bpm or /bpm debug."
L.DEBUG_NOT_INCLUDED = "debug tools aren't included in this build."
L.DB_NEWER = "your saved settings come from a newer version. They were left untouched."
L.QUEUED_FOR_COMBAT = "%s will run when you leave combat."

-- Debug harness (dev builds only)
L.DEBUG_TITLE = "Blueprint Macro: in-game tests"
L.DEBUG_RUN = "Run"
L.DEBUG_RUN_ALL_AUTO = "Run all auto"
L.DEBUG_REPORT = "Report"
L.DEBUG_CLEAN_UP = "Clean up"
L.DEBUG_PREV = "< Prev"
L.DEBUG_NEXT = "Next >"
L.DEBUG_YES = "Yes"
L.DEBUG_NO = "No"
L.DEBUG_SKIP = "Skip"
L.DEBUG_TO_CURSOR = "Macro to cursor"
L.DEBUG_NOTE = "Note:"
L.DEBUG_CASE_HEADER = "%d / %d   [%s]   %s   (%s)"
L.DEBUG_RESULT = "Result: %s"
L.DEBUG_NOT_RUN = "not run yet"
L.DEBUG_MACRO_LABEL = "Test macro:"
L.DEBUG_IN_COMBAT = "Not in combat, please. Leave combat and try again."
L.DEBUG_ON_CURSOR = "The test macro is on your cursor. Drop it on an action bar slot, then press it."
L.DEBUG_RAN_AUTO = "Ran %d auto cases."
L.DEBUG_CLEANED = "Test macros deleted."
L.DEBUG_REPORT_TITLE = "Debug report (Ctrl+A, Ctrl+C)"
L.DEBUG_REPORT_SAVED = "The report is also saved in BlueprintMacroDB. /reload to write it to disk."
L.DEBUG_MACRO_FAILED = "Couldn't create the test macro: %s"
