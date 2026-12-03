-- Goldenrod Game Corner's Voltorb Flip table (src/voltorb_flip.c), which no suite had played.
--
-- The Coin Case comes from a script `additem`; only the coin balance is seeded. Everything else is
-- real input: the table is talked to, PLAY, RULES and QUIT are picked from its menu, and the board is
-- played with the D-pad, A, B, L and R. The suite reads the hidden cards from RAM only to decide
-- which card to flip, the way a player who solved the clues would.
--
-- Per board: the card mix must be one of the level's ten layouts, the cursor starts in the middle and
-- the counter at 0. Scenarios: no Coin Case; a Voltorb on the first flip from 0 coins; a full clear
-- (coins grow by the product of the flipped cards, the table moves up a level); B then NO keeps the
-- board, B then YES with nothing flipped pays nothing; cashing out after some flips pays that
-- product; every memo mark on every card, erased again, then flipped through; a win one coin under
-- the cap (trimmed to 1 and announced as 1); a full case (the table refuses); B pressed on the frame
-- after the last multiplier; and seeded mashes of every key from the first message to the last.
-- `reset` saves beside the table and soft resets at seeded moments (messages, menu, fade, board
-- with winnings pending); Continue must restore the saved coins and a Lv. 1 table.
-- The last scenario makes the board check reject every deal (#1027), by patching the layouts' free
-- multiplier limit to 0 in the loaded ROM: the table must still deal a board after its retry limit.
-- After every exit the field must be walkable with no window, sprite or heap block left behind.
--
-- PW_VF_SEED=<n> reseeds the mashes, PW_VF_ONLY=<text> runs matching scenarios, PW_VF_ROUNDS=<n>
-- sets how many mashed sessions run (default 6).
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/VoltorbFlipStress.lua

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "VoltorbFlipStress")

local CONTEXT_SHUTDOWN = 2
local ITEM_COIN_CASE = 718
local MAX_COINS = 9999
local TABLE = { 84, 12, 17, 11 } -- stand west of the table's lower left tile, face Right
local BUF = S.gStringVar4 + 900
local SEED = tonumber(os.getenv("PW_VF_SEED") or "") or 9090
local ONLY = os.getenv("PW_VF_ONLY")
local ROUNDS = tonumber(os.getenv("PW_VF_ROUNDS") or "") or 6
local KEYS = { "A", "B", "Start", "Select", "L", "R", "Up", "Down", "Left", "Right" }
local V1, V2, V3, VOLTORB = 0, 1, 2, 3

-- sBoardConfigs, as {voltorbs, x2, x3}, by level (0-based).
local CONFIGS = {
  [0] = { { 6, 3, 1 }, { 6, 0, 3 }, { 6, 5, 0 }, { 6, 2, 2 }, { 6, 4, 1 } },
  [1] = { { 7, 1, 3 }, { 7, 6, 0 }, { 7, 3, 2 }, { 7, 0, 4 }, { 7, 5, 1 } },
  [2] = { { 8, 2, 3 }, { 8, 7, 0 }, { 8, 4, 2 }, { 8, 1, 4 }, { 8, 6, 1 } },
  [3] = { { 8, 3, 3 }, { 8, 0, 5 }, { 10, 8, 0 }, { 10, 5, 2 }, { 10, 2, 4 } },
  [4] = { { 10, 7, 1 }, { 10, 4, 3 }, { 10, 1, 5 }, { 10, 9, 0 }, { 10, 6, 2 } },
  [5] = { { 10, 3, 4 }, { 10, 0, 6 }, { 10, 8, 1 }, { 10, 5, 3 }, { 10, 2, 5 } },
  [6] = { { 10, 7, 2 }, { 10, 4, 4 }, { 13, 1, 6 }, { 13, 9, 1 }, { 10, 6, 3 } },
  [7] = { { 10, 0, 7 }, { 10, 8, 2 }, { 10, 5, 4 }, { 10, 2, 6 }, { 10, 7, 3 } },
}

local function wanted(tag) return not ONLY or tag:find(ONLY, 1, true) ~= nil end
local rngState = SEED
local function rnd(n)
  rngState = (rngState * 1103515245 + 12345) & 0x7FFFFFFF
  return (rngState >> 8) % n
end

local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function runScript(bytes)
  for i, v in ipairs(bytes) do F.w8(BUF + i - 1, v) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, BUF)
  F.w8(S.sGlobalScriptContextStatus, 0)
end
local function additem(id)
  runScript({ 0x44, id & 0xFF, id >> 8, 1, 0, 0x02 })
  for _ = 1, 300 do F.idle(1); if F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN then return end end
end
local function warp(at)
  local g, n, x, y = at[1], at[2], at[3], at[4]
  runScript({ 0x39, g, n, 0xFF, x & 0xFF, x >> 8, y & 0xFF, y >> 8, 0x27, 0x02 })
  for _ = 1, 600 do
    F.idle(4)
    local px, py = F.pos()
    if F.grp() == g and F.mapn() == n and px == x and py == y and hasControl() then F.idle(30); return true end
  end
  return false
end

local function key16() return F.r32(F.sb2() + S.SaveBlock2.encryptionKey) & 0xFFFF end
local function coins() return F.r16(F.sb1() + S.SaveBlock1.coins) ~ key16() end
local function setCoins(v) F.w16(F.sb1() + S.SaveBlock1.coins, v ~ key16()) end
local function tempVar(n) return F.r16(F.sb1() + S.SaveBlock1.vars + 2 * n) end
local function level() return tempVar(4) end

local CH = {}
for i = 0, 9 do CH[0xA1 + i] = string.char(48 + i) end
for i = 0, 25 do CH[0xBB + i] = string.char(65 + i); CH[0xD5 + i] = string.char(97 + i) end
CH[0x00] = " "; CH[0xAB] = "!"; CH[0xAC] = "?"; CH[0xAD] = "."; CH[0xB4] = "'"; CH[0xB8] = ","
CH[0xFE] = " "; CH[0xFA] = " "; CH[0xFB] = " "; CH[0x5C] = "("; CH[0x5D] = ")"; CH[0xAE] = "-"
local function shownText()
  local s = {}
  for i = 0, 239 do
    local c = F.r8(S.gStringVar4 + i)
    if c == 0xFF then break end
    s[#s + 1] = CH[c] or " "
  end
  return table.concat(s)
end

-- ---- leak baselines ----------------------------------------------------------------------------
local function windowsUsed()
  local n = 0
  for i = 0, 31 do if F.r8(S.gWindows + i * S.Window.stride + S.Window.bg) ~= 0xFF then n = n + 1 end end
  return n
end
local function spritesUsed()
  local n = 0
  for i = 0, S.Sprite.count - 1 do
    if (F.r8(S.gSprites + i * S.Sprite.stride + S.Sprite.inUse) & 1) == 1 then n = n + 1 end
  end
  return n
end
-- Bytes held by the heap's allocated blocks (struct MemBlock: allocated is bit 0, size the low 18
-- bits of the word at +4, next at +12).
local function heapUsed()
  local used, a = 0, S.gHeap
  for _ = 1, 4096 do
    if a < S.gHeap or a >= S.gHeap + 0x1C500 or F.r16(a + 2) ~= 0xA3A3 then return -1 end
    if F.r16(a) & 1 ~= 0 then used = used + (F.r32(a + 4) & 0x3FFFF) end
    a = F.r32(a + 12)
    if a == S.gHeap then break end
  end
  return used
end
local function tasksUsed()
  local n = 0
  for i = 0, S.Task.count - 1 do if F.r8(S.gTasks + i * S.Task.stride + S.Task.isActive) ~= 0 then n = n + 1 end end
  return n
end

-- ---- the board ---------------------------------------------------------------------------------
local function taskLive(fn)
  for i = 0, S.Task.count - 1 do
    local a = S.gTasks + i * S.Task.stride
    if F.r8(a + S.Task.isActive) ~= 0 and (F.r32(a + S.Task.func) & ~1) == fn then return true end
  end
  return false
end
local function st() return F.r32(S.sVoltorbFlipState) end
local function boardLive()
  local p = st()
  return p >= 0x02000000 and p < 0x02040000 and not F.ow()
end
local function boardInput() return boardLive() and taskLive(S.Task_VoltorbFlipWaitForKeyPress) end
local function quitPrompt() return boardLive() and taskLive(S.Task_VoltorbFlipHandleQuitInput) end
local function menuUp() return F.ow() and taskLive(S.Task_HandleScrollingMultichoiceInput) end
-- struct VoltorbFlipState under -mabi=apcs-gnu: each VoltorbCardState is padded to 4 bytes, so the
-- 25 cards take 100 bytes, then pointerSprite, outlineSprite, cursorX, cursorY, cursorWriteValue.
local CARD_STRIDE, OFF_CURSOR_X, OFF_CURSOR_Y, OFF_MARK = 4, 102, 103, 104
local function card(i)
  local b0, b1 = F.r8(st() + CARD_STRIDE * i), F.r8(st() + CARD_STRIDE * i + 1)
  return { value = b0 & 0xF, shown = (b0 >> 4) & 1 == 1, n1 = (b0 >> 5) & 1, n2 = (b0 >> 6) & 1, n3 = (b0 >> 7) & 1,
           nv = b1 & 1 }
end
local function cursor() return F.r8(st() + OFF_CURSOR_X), F.r8(st() + OFF_CURSOR_Y), F.r8(st() + OFF_MARK) end
local function counts()
  local c = { [V1] = 0, [V2] = 0, [V3] = 0, [VOLTORB] = 0 }
  for i = 0, 24 do local v = card(i).value; c[v] = (c[v] or 0) + 1 end
  return c
end
local function winnings()
  local p = F.r32(S.sVflip)
  return F.r32(p + 8), F.r32(p + 12)
end
local function boardText()
  local rows = {}
  for y = 0, 4 do
    local r = {}
    for x = 0, 4 do
      local c = card(y * 5 + x)
      r[#r + 1] = (c.value == VOLTORB and "V" or tostring(c.value + 1)) .. (c.shown and "*" or " ")
    end
    rows[#rows + 1] = table.concat(r)
  end
  return table.concat(rows, "/")
end

local crashed = false
local function frame(keys)
  joypad.set(keys or {})
  emu.frameadvance()
end
local function idle(n) for _ = 1, n do frame() end end
local function press(k, n) for _ = 1, n or 2 do frame({ [k] = true }) end; frame() end

local function moveTo(x, y)
  for _ = 1, 20 do
    local cx, cy = cursor()
    if cx == x and cy == y then return true end
    if cx < x then press("Right") elseif cx > x then press("Left")
    elseif cy < y then press("Down") else press("Up") end
    idle(2)
  end
  return false
end
local function setMark(m)
  for _ = 1, 6 do
    local _, _, w = cursor()
    if w == m then return true end
    press("R"); idle(2)
  end
  return false
end
local function flip(i)
  if not boardInput() then return false end
  if not (moveTo(i % 5, i // 5) and setMark(0)) then return false end
  press("A"); idle(3)
  return true
end
local function cardsOf(pred)
  local t = {}
  for i = 0, 24 do if pred(card(i)) then t[#t + 1] = i end end
  return t
end

-- Save from the Start menu, and soft reset then Continue (the "reset" scenario).
local function driveSave()
  F.w16(S.gSaveAttemptStatus, 0xFFFF)
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(7) then return "noicon" end
  for i = 1, 3000 do
    if F.r16(S.gSaveAttemptStatus) ~= 0xFFFF then
      F.idle(30)
      for _ = 1, 6 do F.press("B", 2); F.idle(20) end
      return F.r16(S.gSaveAttemptStatus) == 1 and "done" or "failed"
    end
    if i % 20 == 1 then joypad.set({ A = true }) else joypad.set({}) end
    emu.frameadvance()
  end
  return "timeout"
end
local function softResetContinue()
  for _ = 1, 8 do joypad.set({ A = true, B = true, Start = true, Select = true }); emu.frameadvance() end
  joypad.set({}); F.idle(60)
  if not F.boot(nil, true) then return false end
  for _ = 1, 600 do if hasControl() then return true end; F.idle(1) end
  return hasControl()
end

-- ---- one talk with the table -------------------------------------------------------------------
-- `plan` is a list of menu actions, taken one per menu showing: "play:<how>", "rules" or "quit".
-- <how> drives one board. The talk ends when control returns. Returns what was said and one record
-- per board.
local session
local function boardStart(tag)
  for _ = 1, 600 do if boardInput() then break end; idle(1) end
  local rec = { level = level(), ok = boardInput() }
  if not rec.ok then return rec end
  idle(20)
  local c = counts()
  rec.mix = string.format("%d voltorb, %d x2, %d x3", c[VOLTORB], c[V2], c[V3])
  rec.mixOk = false
  for _, cfg in ipairs(CONFIGS[math.min(rec.level, 7)]) do
    if cfg[1] == c[VOLTORB] and cfg[2] == c[V2] and cfg[3] == c[V3] then rec.mixOk = true end
  end
  local cx, cy, w = cursor()
  local win, cur = winnings()
  rec.startOk = cx == 2 and cy == 2 and w == 0 and win == 0 and cur == 0
  rec.start = string.format("cursor %d,%d mark %d winnings %d/%d", cx, cy, w, win, cur)
  rec.board = boardText()
  rec.product = 0
  F.L(string.format("  %s: Lv.%d board %s (%s)", tag, rec.level + 1, rec.board, rec.mix))
  return rec
end
local function noteFlip(rec, i)
  local v = card(i).value
  if v == VOLTORB then rec.product = 0; rec.hit = true
  else rec.product = (rec.product == 0) and (v + 1) or rec.product * (v + 1) end
end
local function waitBoardGone()
  for _ = 1, 1500 do if not boardLive() then return true end; idle(1) end
  return false
end
local function quitYes()
  press("B"); idle(20)
  if not quitPrompt() then return false end
  press("A"); idle(4)
  return true
end

local HOW = {}
function HOW.lose(rec, tag)
  local v = cardsOf(function(c) return c.value == VOLTORB end)
  noteFlip(rec, v[1]); rec.flipOk = flip(v[1])
  idle(10); F.shot(tag .. "_voltorb")
end
function HOW.clear(rec, tag)
  rec.flipOk = true
  for _, i in ipairs(cardsOf(function(c) return c.value == V2 or c.value == V3 end)) do
    noteFlip(rec, i)
    if not flip(i) then rec.flipOk = false; break end
    local win = winnings()
    if win ~= rec.product then rec.counterBad = string.format("counter %d, product %d", win, rec.product) end
  end
  idle(20); F.shot(tag .. "_cleared")
end
-- Eight or more cards flipped and the board cleared: what the Lv. 8 streak counts.
function HOW.clear8(rec, tag)
  rec.flipOk = true
  local m = cardsOf(function(c) return c.value == V2 or c.value == V3 end)
  local ones = cardsOf(function(c) return c.value == V1 end)
  for n = 1, math.max(0, 8 - #m) do
    noteFlip(rec, ones[n])
    if not flip(ones[n]) then rec.flipOk = false end
  end
  for _, i in ipairs(m) do
    noteFlip(rec, i)
    if not flip(i) then rec.flipOk = false; break end
  end
  idle(20); F.shot(tag .. "_cleared8")
end
-- A Voltorb, then B on the very next frame: the round is already lost.
function HOW.voltorbThenB(rec, tag)
  local m = cardsOf(function(c) return c.value == V2 or c.value == V3 end)
  noteFlip(rec, m[1]); rec.flipOk = flip(m[1])
  local v = cardsOf(function(c) return c.value == VOLTORB end)
  noteFlip(rec, v[1])
  moveTo(v[1] % 5, v[1] // 5); setMark(0)
  frame({ A = true }); frame({ B = true }); frame({ B = true })
  idle(30)
  rec.promptAfterLoss = quitPrompt()
  F.shot(tag .. "_b_after_voltorb")
  if rec.promptAfterLoss then press("A"); idle(4) end
end
function HOW.quit0(rec, tag)
  press("B"); idle(20)
  rec.promptUp = quitPrompt()
  F.shot(tag .. "_quit_prompt")
  press("B"); idle(20)                       -- NO
  rec.backToBoard = boardInput()
  local cx, cy = cursor()
  press("Left"); idle(4)
  local nx = cursor()
  rec.cursorMoves = boardInput() and nx == cx - 1
  press("B"); idle(20)
  press("Down"); idle(6); press("A"); idle(20) -- cursor to NO, A
  rec.noByA = boardInput()
  rec.quit = quitYes()
end
function HOW.cash(rec, tag)
  rec.flipOk = true
  local m = cardsOf(function(c) return c.value == V2 or c.value == V3 end)
  local ones = cardsOf(function(c) return c.value == V1 end)
  for _, i in ipairs({ ones[1], m[1], m[2], ones[2] }) do
    noteFlip(rec, i)
    if not flip(i) then rec.flipOk = false end
  end
  rec.counter = winnings()
  F.shot(tag .. "_before_cash")
  rec.quit = quitYes()
end
function HOW.memo(rec, tag)
  rec.memoOk = true
  for mark = 1, 4 do
    if not setMark(mark) then rec.memoOk = false end
    for i = 0, 24 do
      moveTo(i % 5, i // 5); press("A"); idle(2)
    end
  end
  for i = 0, 24 do
    local c = card(i)
    if c.n1 + c.n2 + c.n3 + c.nv ~= 4 or c.shown then rec.memoOk = false end
  end
  local win = winnings()
  if win ~= 0 then rec.memoOk = false end
  idle(10); F.shot(tag .. "_all_marks")
  -- Flip a marked 1, then erase the marks on the top row and flip through the multipliers.
  local ones = cardsOf(function(c) return c.value == V1 end)
  noteFlip(rec, ones[1]); flip(ones[1])
  setMark(4)
  for i = 0, 4 do moveTo(i, 0); if not card(i).shown then press("A"); idle(2) end end
  rec.erased = true
  for i = 0, 4 do if not card(i).shown and card(i).nv ~= 0 then rec.erased = false end end
  idle(10); F.shot(tag .. "_marks_erased")
  rec.flipOk = true
  for _, i in ipairs(cardsOf(function(c) return c.value == V2 or c.value == V3 end)) do
    noteFlip(rec, i)
    if not flip(i) then rec.flipOk = false; break end
  end
end
-- The last multiplier, then B on the very next frame: the board has already been cleared.
function HOW.lastThenB(rec, tag)
  rec.flipOk = true
  local m = cardsOf(function(c) return c.value == V2 or c.value == V3 end)
  for n, i in ipairs(m) do
    noteFlip(rec, i)
    if n < #m then
      if not flip(i) then rec.flipOk = false end
    else
      moveTo(i % 5, i // 5); setMark(0)
      frame({ A = true }); frame({ B = true }); frame({ B = true })
      idle(30)
      rec.promptAfterClear = quitPrompt()
      F.shot(tag .. "_b_after_last")
      if rec.promptAfterClear then press("A"); idle(4) end
    end
  end
end
function HOW.mash(rec, tag)
  local n = 300 + rnd(900)
  for _ = 1, n do
    if not boardLive() then break end
    local k = KEYS[rnd(#KEYS) + 1]
    local hold = 1 + rnd(3)
    for _ = 1, hold do frame({ [k] = true }) end
    if rnd(3) == 0 then frame() end
    if F.crashScreen() then crashed = true; return end
  end
  rec.mashed = true
  rec.counter = boardLive() and winnings() or -1
  if boardLive() then
    for _ = 1, 40 do
      if not boardLive() then break end
      if quitPrompt() then press("A"); idle(6)
      elseif boardInput() then press("B"); idle(20)
      else idle(10) end
    end
  end
end

local function talk(tag, plan, opts)
  opts = opts or {}
  session = { said = {}, boards = {}, menuLevels = {} }
  if not F.check(tag .. ": stand beside the table", warp(TABLE)) then return session end
  local base = { win = windowsUsed(), spr = spritesUsed(), heap = heapUsed(), task = tasksUsed() }
  F.face("Right")
  F.w8(S.gStringVar4, 0xFF)
  press("A")
  local last, step, coinsSeen = nil, 1, { coins() }
  for i = 1, 20000 do
    local s = shownText()
    if s ~= last then last = s; if #s > 0 then session.said[#session.said + 1] = s; F.L("  " .. tag .. ": " .. s) end end
    if coins() ~= coinsSeen[#coinsSeen] then coinsSeen[#coinsSeen + 1] = coins() end
    if i > 30 and hasControl() then break end
    if F.crashScreen() then crashed = true; break end
    if boardLive() then
      local how = (plan[step - 1] or "play:clear"):match("^play:(.*)$") or "clear"
      local rec = boardStart(tag)
      rec.how = how
      session.boards[#session.boards + 1] = rec
      if rec.ok then
        rec.coinsBefore = coins()
        HOW[how](rec, tag .. "_b" .. #session.boards)
        if crashed then break end
      end
      rec.left = waitBoardGone()
      if not rec.left then break end
      idle(30)
    elseif menuUp() then
      idle(30)
      if opts.shotMenu and not session.menuShot then session.menuShot = true; F.shot(tag .. "_menu") end
      if opts.emptyCaseAtMenu then setCoins(0) end
      session.menuLevels[#session.menuLevels + 1] = level()
      local act = plan[step] or "quit"
      step = step + 1
      if act == "rules" then press("Down"); idle(10); press("A")
      elseif act == "quit" then press("Down"); idle(10); press("Down"); idle(10); press("A")
      elseif act == "quitB" then press("B")
      else press("A") end
      idle(20)
    elseif opts.mash then
      local k = KEYS[rnd(#KEYS) + 1]
      for _ = 1, 1 + rnd(3) do frame({ [k] = true }) end
    elseif i % 20 == 0 then
      press("A")
    else
      frame()
    end
  end
  idle(40)
  F.shot(tag .. "_end")
  session.coinsSeen = coinsSeen
  if crashed then F.check(tag .. ": no crash screen", false, tostring(F.crashScreen())); return session end
  F.check(tag .. ": control returns", hasControl(), "")
  local x0 = F.pos()
  local stepped = F.step("Left")
  F.check(tag .. ": the field is walkable", stepped, "x=" .. x0)
  local now = { win = windowsUsed(), spr = spritesUsed(), heap = heapUsed(), task = tasksUsed() }
  F.check(tag .. ": no window left open", now.win == base.win, string.format("%d -> %d", base.win, now.win))
  F.check(tag .. ": no sprite left behind", now.spr == base.spr, string.format("%d -> %d", base.spr, now.spr))
  F.check(tag .. ": no task left behind", now.task == base.task, string.format("%d -> %d", base.task, now.task))
  F.check(tag .. ": no heap block left behind", now.heap == base.heap, string.format("%d -> %d", base.heap, now.heap))
  F.check(tag .. ": the board is freed", F.r32(S.sVoltorbFlipState) == 0 and F.r32(S.sVflip) == 0, "")
  F.check(tag .. ": the table resets to Lv. 1", level() == 0 and tempVar(7) == 0, "level var " .. level())
  return session
end
local function saidAny(pattern)
  for _, s in ipairs(session.said) do if s:lower():find(pattern:lower(), 1, true) then return true end end
  return false
end
local function allSaid() return table.concat(session.said, " | ") end
local function boardChecks(tag)
  for n, rec in ipairs(session.boards) do
    local t = tag .. " board " .. n
    if F.check(t .. ": the board opened", rec.ok, "") then
      F.check(t .. ": the card mix is one of the level's layouts", rec.mixOk, "Lv." .. (rec.level + 1) .. " " .. rec.mix)
      F.check(t .. ": cursor in the middle, counter at 0", rec.startOk, rec.start)
      F.check(t .. ": the board closed", rec.left, "")
    end
  end
end

-- ---- scenarios ---------------------------------------------------------------------------------
F.run(function()
  if not F.boot(100) then F.check("boot", false); F.finish(); return end
  F.L("seed " .. SEED)

  if wanted("no_case") then
    setCoins(0)
    talk("no_case", {})
    F.check("no_case: the table asks for a Coin Case", saidAny("need a COIN CASE to play"), allSaid())
    F.check("no_case: no board opened", #session.boards == 0, "")
  end

  additem(ITEM_COIN_CASE)

  if wanted("lose_first") then
    setCoins(0)
    talk("lose_first", { "play:lose", "quit" }, { shotMenu = true })
    boardChecks("lose_first")
    F.check("lose_first: the rules are explained before the first board", saidAny("Twenty-five cards") and saidAny("memo mark"), allSaid())
    F.check("lose_first: the loss is announced", saidAny("A VOLTORB! The round's COINS"), allSaid())
    F.check("lose_first: no coins change hands", coins() == 0 and #session.coinsSeen == 1, "coins=" .. coins())
    F.check("lose_first: no level change is announced", not saidAny("drops to") and not saidAny("moves up"), allSaid())
  end

  if wanted("clear") then
    setCoins(0)
    talk("clear", { "play:clear", "play:clear", "quit" })
    boardChecks("clear")
    local b1, b2 = session.boards[1] or {}, session.boards[2] or {}
    F.check("clear: every multiplier flipped", b1.flipOk and b2.flipOk and not b1.counterBad and not b2.counterBad,
      tostring(b1.counterBad or b2.counterBad))
    F.check("clear: the clear is announced", saidAny("Board cleared!"), allSaid())
    F.check("clear: the first payout is the product of the flipped cards",
      saidAny("received " .. tostring(b1.product) .. " COIN(S)!") and session.coinsSeen[2] == b1.product,
      "product=" .. tostring(b1.product) .. " coins seen " .. table.concat(session.coinsSeen, ","))
    F.check("clear: both payouts land", coins() == (b1.product or 0) + (b2.product or 0),
      "coins=" .. coins() .. " want " .. tostring((b1.product or 0) + (b2.product or 0)))
    F.check("clear: the table moves up a level each time", b1.level == 0 and b2.level == 1 and saidAny("moves up to Lv. 2")
      and saidAny("moves up to Lv. 3") and saidAny("Play VOLTORB FLIP Lv. 3?"), allSaid())
    F.check("clear: the rules are not repeated", not saidAny("Twenty-five cards"), allSaid())
  end

  if wanted("quit_paths") then
    setCoins(50)
    talk("quit_paths", { "rules", "play:quit0", "quitB" })
    boardChecks("quit_paths")
    local b = session.boards[1] or {}
    F.check("quit_paths: RULES explains the game again", saidAny("Twenty-five cards") and saidAny("memo mark"), allSaid())
    F.check("quit_paths: B asks to quit", b.promptUp, "")
    F.check("quit_paths: B at the prompt keeps the board", b.backToBoard and b.cursorMoves, "")
    F.check("quit_paths: NO by A keeps the board", b.noByA, "")
    F.check("quit_paths: YES leaves", b.quit and b.left, "")
    F.check("quit_paths: nothing flipped pays nothing", coins() == 50 and not saidAny("received"), "coins=" .. coins())
  end

  if wanted("cash_out") then
    setCoins(7)
    talk("cash_out", { "play:clear", "play:clear", "play:cash", "quit" })
    boardChecks("cash_out")
    local b1, b2, b3 = session.boards[1] or {}, session.boards[2] or {}, session.boards[3] or {}
    local want = 7 + (b1.product or 0) + (b2.product or 0) + (b3.product or 0)
    F.check("cash_out: the counter shows the product", b3.flipOk and b3.counter == b3.product,
      "counter=" .. tostring(b3.counter) .. " product=" .. tostring(b3.product))
    F.check("cash_out: cashing out pays the product", coins() == want and saidAny("received " .. tostring(b3.product) .. " COIN(S)!"),
      "coins=" .. coins() .. " want " .. want)
    -- Four cards flipped at Lv. 3 is CalcNextVoltorbFlipLevel's (L >= 3 && flipped >= 4): stay.
    F.check("cash_out: four flips at Lv. 3 keep Lv. 3", b3.level == 2 and saidAny("Play VOLTORB FLIP Lv. 3?")
      and not saidAny("drops to"), allSaid())
  end

  if wanted("memo") then
    setCoins(100)
    talk("memo", { "play:memo", "quit" })
    boardChecks("memo")
    local b = session.boards[1] or {}
    F.check("memo: all four marks sit on all 25 cards and flip nothing", b.memoOk, "")
    F.check("memo: writing a mark again erases it", b.erased, "")
    F.check("memo: the marked board still clears and pays", b.flipOk and coins() == 100 + (b.product or 0),
      "coins=" .. coins() .. " product=" .. tostring(b.product))
  end

  if wanted("cap") then
    setCoins(MAX_COINS - 1)
    talk("cap_minus_1", { "play:clear", "quit" })
    boardChecks("cap_minus_1")
    F.check("cap_minus_1: the win is trimmed to the room left", coins() == MAX_COINS, "coins=" .. coins())
    F.check("cap_minus_1: the trimmed amount is announced", saidAny("can't hold them all") and saidAny("received 1 COIN(S)."), allSaid())
    F.check("cap_minus_1: the full case ends the session", saidAny("Your COIN CASE is full") and #session.boards == 1, allSaid())

    talk("cap", { "play:clear" })
    F.check("cap: a full case is refused", saidAny("Your COIN CASE is full") and #session.boards == 0, allSaid())
    F.check("cap: coins unchanged", coins() == MAX_COINS, "coins=" .. coins())

    setCoins(0)
    talk("exact_fit_setup", { "play:clear", "quit" })
    local p = (session.boards[1] or {}).product or 0
    -- A Lv. 1 board's product is not known before it is dealt, so "exactly fits" is checked as
    -- "a payout that fits is never called trimmed".
    F.check("exact_fit: a payout that fits is not called trimmed", p > 0 and coins() == p and not saidAny("can't hold"), allSaid())
  end

  if wanted("last_then_b") then
    setCoins(10)
    talk("last_then_b", { "play:lastThenB", "quit" })
    boardChecks("last_then_b")
    local b = session.boards[1] or {}
    F.L("  last_then_b: prompt after the clearing flip: " .. tostring(b.promptAfterClear))
    F.check("last_then_b: the cleared board pays its product", coins() == 10 + (b.product or 0),
      "coins=" .. coins() .. " product=" .. tostring(b.product))
    F.check("last_then_b: a cleared board is called cleared", saidAny("Board cleared!") and saidAny("moves up to Lv. 2"), allSaid())
  end

  if wanted("voltorb_then_b") then
    setCoins(10)
    talk("voltorb_then_b", { "play:voltorbThenB", "quit" })
    boardChecks("voltorb_then_b")
    local b = session.boards[1] or {}
    F.L("  voltorb_then_b: prompt after the Voltorb: " .. tostring(b.promptAfterLoss))
    F.check("voltorb_then_b: a lost round is called lost", saidAny("A VOLTORB! The round's COINS"), allSaid())
    F.check("voltorb_then_b: a lost round pays nothing", coins() == 10, "coins=" .. coins())
  end

  -- Up the levels. The case is emptied at each menu so the cap never ends the climb. Clearing with
  -- eight or more cards flipped from Lv. 5 on builds the streak that opens Lv. 8; a Voltorb on the
  -- first flip there drops the table back to Lv. 1.
  if wanted("climb") then
    setCoins(0)
    local plan = {}
    for n = 1, 12 do plan[n] = "play:clear8" end
    plan[13] = "play:lose"; plan[14] = "play:clear"; plan[15] = "quit"
    talk("climb", plan, { emptyCaseAtMenu = true })
    boardChecks("climb")
    local levels, top = {}, 0
    for n, rec in ipairs(session.boards) do levels[n] = rec.level + 1; if n <= 12 and rec.level > top then top = rec.level end end
    F.L("  climb: levels played " .. table.concat(levels, ","))
    local stepOk = true
    for n = 2, 12 do
      local d = (levels[n] or 0) - (levels[n - 1] or 0)
      if d < 0 or d > 1 then stepOk = false end
    end
    F.check("climb: fourteen boards were dealt", #session.boards == 14, "boards=" .. #session.boards)
    F.check("climb: each clear moves up at most one level", stepOk and levels[1] == 1 and levels[7] == 7, table.concat(levels, ","))
    F.check("climb: the streak opens Lv. 8 and it is the top", top == 7 and saidAny("moves up to Lv. 8") and not saidAny("Lv. 9"),
      table.concat(levels, ","))
    F.check("climb: a Voltorb on the first flip at Lv. 8 drops the table to Lv. 1", levels[13] == 8 and levels[14] == 1
      and saidAny("drops to Lv. 1."), table.concat(levels, ","))
  end

  if wanted("mash") then
    for r = 1, ROUNDS do
      local tag = "mash" .. r
      local start = rnd(3) == 0 and (MAX_COINS - rnd(40)) or rnd(200)
      setCoins(start)
      local plan = {}
      for n = 1, 2 + rnd(4) do plan[n] = (rnd(4) == 0) and "play:clear" or "play:mash" end
      plan[#plan + 1] = "quit"
      F.L(string.format("  %s: start coins %d rng %d", tag, start, rngState))
      talk(tag, plan, { mash = (r % 2 == 0) })
      if crashed then break end
      boardChecks(tag)
      local okMono = true
      for n = 2, #session.coinsSeen do if session.coinsSeen[n] < session.coinsSeen[n - 1] then okMono = false end end
      F.check(tag .. ": coins never fall and never pass the cap", okMono and coins() <= MAX_COINS and coins() >= start,
        "coins seen " .. table.concat(session.coinsSeen, ","))
    end
  end

  -- Save beside the table, start a talk, and soft reset at a seeded moment: in the messages, the
  -- menu, the fade into the board or on the board with winnings pending. Continue must give back
  -- the saved coins, the Coin Case and a Lv. 1 table, with no board left allocated, and the table
  -- must then deal and pay as before.
  if wanted("reset") then
    for r = 1, 4 do
      local tag = "reset" .. r
      local start = (r == 4) and (MAX_COINS - 1) or (100 * r + rnd(50))
      setCoins(start)
      if not F.check(tag .. ": stand beside the table", warp(TABLE)) then break end
      F.face("Right")
      if not F.check(tag .. ": saved beside the table", driveSave() == "done") then break end
      local x0, y0 = F.pos()
      local cut = (r % 2 == 1) and (40 + rnd(500)) or nil
      press("A")
      local where, flips = "messages", 0
      for i = 1, 6000 do
        if boardInput() then
          where = "board"
          if not cut then
            local safe = cardsOf(function(c) return (c.value == V2 or c.value == V3) and not c.shown end)
            if #safe == 0 or flips >= 2 then break end
            flip(safe[1]); flips = flips + 1; idle(40)
          elseif i >= cut then break end
        elseif boardLive() then where = "fade"; if cut and i >= cut then break end; frame()
        elseif menuUp() then where = "menu"; if cut and i >= cut then break end; idle(20); press("A")
        else
          if cut and i >= cut then break end
          if i % 20 == 0 then press("A") else frame() end
        end
      end
      local _, pending = winnings()
      if not boardLive() then pending = 0 end
      F.L(string.format("  %s: reset in the %s after %s, %d flips, %d pending, coins %d", tag, where,
        tostring(cut or "the flips"), flips, pending, coins()))
      if not cut then F.check(tag .. ": winnings pending on the board", where == "board" and pending > 1, "pending " .. pending) end
      F.shot(tag .. "_before_reset")
      local ok = softResetContinue()
      F.check(tag .. ": continued with control", ok)
      if not ok then break end
      F.check(tag .. ": no crash screen", not F.crashScreen(), tostring(F.crashScreen()))
      local x1, y1 = F.pos()
      F.check(tag .. ": back beside the table", F.grp() == TABLE[1] and F.mapn() == TABLE[2] and x1 == x0 and y1 == y0,
        string.format("%d.%d (%d,%d)", F.grp(), F.mapn(), x1, y1))
      F.check(tag .. ": the saved coins", coins() == start, "coins=" .. coins() .. " want " .. start)
      F.check(tag .. ": still one Coin Case", F.itemCount(ITEM_COIN_CASE) == 1, "")
      F.check(tag .. ": no board allocated", F.r32(S.sVoltorbFlipState) == 0 and F.r32(S.sVflip) == 0, "")
      F.check(tag .. ": the table is at Lv. 1", level() == 0 and tempVar(7) == 0, "level var " .. level())
      F.shot(tag .. "_continued")
      talk(tag .. "_after", { "play:clear", "quit" })
      boardChecks(tag .. "_after")
      local b = session.boards[1] or {}
      local want = math.min(MAX_COINS, start + (b.product or 0))
      F.check(tag .. ": the table pays after the reset", b.flipOk and coins() == want, "coins=" .. coins() .. " want " .. want)
    end
  end

  -- Every deal is rejected: VoltorbFlipRetryBoardGen turns a board down when its free multipliers
  -- reach maxFreeTotal, and 0 is always reached. The retry loop must stop at its limit and keep the
  -- last deal. This runs last because the ROM image stays patched until it is put back.
  if wanted("retry") then
    local CONFIG_SIZE, MAX_FREE_TOTAL, N_CONFIGS = 8, 4, 8 * 10 -- five bytes, padded to 8 under -mabi=apcs-gnu
    local old = {}
    for n = 0, N_CONFIGS - 1 do
      local a = S.sBoardConfigs + n * CONFIG_SIZE + MAX_FREE_TOTAL
      old[n] = F.r8(a)
      memory.write_rom_u8(a, 0)
    end
    local patched = true
    for n = 0, N_CONFIGS - 1 do
      if F.r8(S.sBoardConfigs + n * CONFIG_SIZE + MAX_FREE_TOTAL) ~= 0 or old[n] < 2 or old[n] > 6 then patched = false end
    end
    F.check("retry: every layout now rejects every deal", patched, "first limit was " .. tostring(old[0]))
    setCoins(0)
    F.L("  retry: opening the table (a ROM without the retry limit never returns from this)")
    talk("retry", { "play:clear", "play:lose", "quit" })
    boardChecks("retry")
    local b1 = session.boards[1] or {}
    F.check("retry: two boards were dealt", #session.boards == 2, "boards=" .. #session.boards)
    F.check("retry: the fallback board clears and pays its product", b1.flipOk and (b1.product or 0) > 0 and coins() == b1.product,
      "coins=" .. coins() .. " product=" .. tostring(b1.product))
    for n = 0, N_CONFIGS - 1 do memory.write_rom_u8(S.sBoardConfigs + n * CONFIG_SIZE + MAX_FREE_TOTAL, old[n]) end
    F.check("retry: the layouts are put back", F.r8(S.sBoardConfigs + MAX_FREE_TOTAL) == old[0], "")
  end

  F.finish()
end)
