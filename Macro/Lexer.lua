-- Macro text → tokens. Lossless and total: every byte belongs to exactly one token, and lex never
-- fails. Spec: docs/spec/token-contract.md. Stock Lua 5.1, no WoW globals.
local _, ns = ...
local Macro = ns.Macro

local Lexer = {}
Macro.Lexer = Lexer

local K = {
    COMMAND = "command", META = "meta", CHAT = "chat", RAW = "raw", NEWLINE = "newline", WS = "ws",
    BAD = "bad", LINK = "link",
    LBRACKET = "lbracket", RBRACKET = "rbracket", COMMA = "comma",
    COND = "cond", COLON = "colon", ARG = "arg", ARGSEP = "argSep",
    AT = "at", TARGETEQ = "targetEq", UNIT = "unit",
    SEMICOLON = "semicolon", BANG = "bang", ACTION = "action",
    STEPSEP = "stepSep", RESETKEY = "resetKey", RESETVALUE = "resetValue",
}
Lexer.K = K

local find, sub = string.find, string.sub

---------------------------------------------------------------- token output

-- A lexing run: the text, the token list, and helpers to emit tokens. Adjacent ws is merged.
local function newRun(text)
    local run = { text = text, tokens = {} }

    function run.emit(kind, s, e, cmd)
        if e < s then
            return
        end
        local tokens = run.tokens
        local last = tokens[#tokens]
        if kind == K.WS and last and last.kind == K.WS and last.e == s - 1 then
            last.e = e
            last.text = last.text .. sub(text, s, e)
            return
        end
        tokens[#tokens + 1] = { kind = kind, text = sub(text, s, e), s = s, e = e, cmd = cmd }
    end

    -- Emits leading whitespace from i (up to stop) and returns the next position.
    function run.ws(i, stop)
        local _, e = find(text, "^[ \t]+", i)
        if e and e > stop then
            e = stop
        end
        if e then
            run.emit(K.WS, i, e)
            return e + 1
        end
        return i
    end

    return run
end

---------------------------------------------------------------- modes

local lexOptions -- defined below; options and list mode share it

-- Raw mode: optional ws, then the rest of the line as one raw token.
local function lexRaw(run, i, stop)
    i = run.ws(i, stop)
    run.emit(K.RAW, i, stop)
end

-- One line's content, from i to stop (inclusive), without its line break.
local function lexLine(run, i, stop, commands)
    local text = run.text
    i = run.ws(i, stop)
    if i > stop then
        return
    end
    local first = sub(text, i, i)
    if first == "/" then
        local _, e = find(text, "^/[^ \t]*", i)
        if e > stop then
            e = stop
        end
        local entry = commands.lookup(sub(text, i, e))
        if entry and entry.meta then
            entry = nil
        end
        run.emit(K.COMMAND, i, e, entry and entry.name)
        if entry and entry.mode ~= "raw" then
            lexOptions(run, e + 1, stop, entry.mode == "list")
        else
            lexRaw(run, e + 1, stop)
        end
    elseif first == "#" then
        local _, e = find(text, "^#[A-Za-z]*", i)
        if e > stop then
            e = stop
        end
        local word = sub(text, i, e)
        local entry = #word > 1 and commands.lookup(word) or nil
        if entry and not entry.meta then
            entry = nil
        end
        run.emit(K.META, i, e, entry and entry.name)
        if entry then
            lexOptions(run, e + 1, stop, entry.mode == "list")
        else
            lexRaw(run, e + 1, stop)
        end
    else
        run.emit(K.CHAT, i, stop)
    end
end

-- Emits the token for text[s..e] with trailing whitespace split off as ws.
local function emitTrimmed(run, kind, s, e)
    local _, _, wsStart = find(sub(run.text, s, e), "^.-()[ \t]*$")
    local lastText = s + wsStart - 2
    run.emit(kind, s, lastText)
    run.ws(lastText + 1, e)
end

-- Arguments after a colon: arg (argSep arg)*. An arg ends at /, , or ] or the end of the line.
local function lexArgs(run, i, stop)
    local text = run.text
    while i <= stop do
        i = run.ws(i, stop)
        local e = (find(text, "[/,%]]", i) or stop + 1) - 1
        if e > stop then
            e = stop
        end
        if e >= i then
            emitTrimmed(run, K.ARG, i, e)
        end
        i = e + 1
        if i <= stop and sub(text, i, i) == "/" then
            run.emit(K.ARGSEP, i, i)
            i = i + 1
        else
            return i
        end
    end
    return i
end

-- A unit after @ or target=: up to , ] or whitespace.
local function lexUnit(run, i, stop)
    i = run.ws(i, stop)
    local _, e = find(run.text, "^[^ \t,%]]+", i)
    if e and e > stop then
        e = stop
    end
    if e then
        run.emit(K.UNIT, i, e)
        return e + 1
    end
    return i
end

-- A Condition group starting at the [ at i. Returns the position after its ], or stop + 1 when the
-- group is unclosed (it then runs to the end of the line).
local function lexGroup(run, i, stop)
    local text = run.text
    run.emit(K.LBRACKET, i, i)
    i = i + 1
    while true do
        i = run.ws(i, stop)
        if i > stop then
            return i
        end
        local c = sub(text, i, i)
        if c == "]" then
            run.emit(K.RBRACKET, i, i)
            return i + 1
        elseif c == "," then
            run.emit(K.COMMA, i, i)
            i = i + 1
        elseif c == "@" then
            run.emit(K.AT, i, i)
            i = lexUnit(run, i + 1, stop)
        elseif c == ":" then
            run.emit(K.COLON, i, i)
            i = lexArgs(run, i + 1, stop)
        elseif i + 6 <= stop and sub(text, i, i + 6):lower() == "target=" then
            run.emit(K.TARGETEQ, i, i + 6)
            i = lexUnit(run, i + 7, stop)
        else
            local _, e = find(text, "^[^ \t,%]:]+", i)
            if e > stop then
                e = stop
            end
            run.emit(K.COND, i, e)
            i = e + 1
        end
    end
end

-- A chat link at i, as the client writes it: |c...|H...|h[Name]|h|r, or bare |H...|h[Name]|h.
-- Returns its last position, or nil.
local function linkEnd(text, i)
    local _, e = find(text, "^|c[^|]*|H[^|]*|h%[[^%]]*%]|h|r", i)
    if not e then
        _, e = find(text, "^|H[^|]*|h%[[^%]]*%]|h", i)
    end
    return e
end

-- Action text from i: up to [ ; (or , in list mode) or the end of the line. Chat links inside it
-- become link tokens. Returns the next position.
local function lexAction(run, i, stop, list)
    local text = run.text
    local stops = list and "[%[;,|]" or "[%[;|]"
    local _, bangEnd = find(text, "^!+", i)
    if bangEnd and bangEnd <= stop then
        run.emit(K.BANG, i, bangEnd)
        i = bangEnd + 1
    end
    local j = i
    while true do
        local at = find(text, stops, j)
        if not at or at > stop then
            emitTrimmed(run, K.ACTION, i, stop)
            return stop + 1
        end
        if sub(text, at, at) == "|" then
            local e = linkEnd(text, at)
            if e and e <= stop then
                emitTrimmed(run, K.ACTION, i, at - 1)
                run.emit(K.LINK, at, e)
                return e + 1
            end
            j = at + 1
        else
            emitTrimmed(run, K.ACTION, i, at - 1)
            return at
        end
    end
end

-- reset= at i (lowercase, as the client matches it) and its value, up to whitespace.
-- Returns the next position, or nil when there is no reset= here.
local function lexReset(run, i, stop)
    if sub(run.text, i, i + 5) ~= "reset=" or i + 5 > stop then
        return nil
    end
    run.emit(K.RESETKEY, i, i + 5)
    local _, e = find(run.text, "^[^ \t]+", i + 6)
    if e and e > stop then
        e = stop
    end
    if e then
        run.emit(K.RESETVALUE, i + 6, e)
        return e + 1
    end
    return i + 6
end

-- Options mode (and list mode when list is true): Condition groups, Clauses, Actions.
function lexOptions(run, i, stop, list)
    local text = run.text
    local valueStarted = false -- in this clause: has an Action, step or reset= been seen?
    while i <= stop do
        i = run.ws(i, stop)
        if i > stop then
            return
        end
        local before = i
        local c = sub(text, i, i)
        if c == "[" then
            i = lexGroup(run, i, stop)
            valueStarted = false -- text before a bracket is ignored: the value starts after it
        elseif c == ";" then
            run.emit(K.SEMICOLON, i, i)
            i = i + 1
            valueStarted = false
        elseif list and c == "," then
            run.emit(K.STEPSEP, i, i)
            i = i + 1
            valueStarted = true
        else
            if list and not valueStarted then
                i = lexReset(run, i, stop) or i
            end
            if i == before then
                i = lexAction(run, i, stop, list)
            end
            valueStarted = true
        end
        if i == before then -- no rule matched: keep the Lexer total and moving
            run.emit(K.BAD, i, i)
            i = i + 1
        end
    end
end

---------------------------------------------------------------- entry points

-- Returns the flat token array for text. Never nil, never throws. profile is optional.
function Lexer.lex(text, profile)
    profile = profile or Macro.Profiles.default
    local run = newRun(text)
    local commands = profile.commands
    local i, n = 1, #text
    while i <= n do
        local nl = find(text, "[\r\n]", i)
        local stop = (nl or n + 1) - 1
        lexLine(run, i, stop, commands)
        if not nl then
            break
        end
        local nlEnd = nl
        if sub(text, nl, nl + 1) == "\r\n" then
            nlEnd = nl + 1
        end
        run.emit(K.NEWLINE, nl, nlEnd)
        i = nlEnd + 1
    end
    return run.tokens
end

-- 1-based line number and byte column of offset s in text. \r\n, \n and a lone \r each end a line.
function Lexer.lineCol(text, s)
    local line, lineStart, i = 1, 1, 1
    while true do
        local nl = find(text, "[\r\n]", i)
        if not nl or nl >= s then
            break
        end
        local nlEnd = (sub(text, nl, nl + 1) == "\r\n") and nl + 1 or nl
        line, lineStart, i = line + 1, nlEnd + 1, nlEnd + 1
    end
    return line, s - lineStart + 1
end
