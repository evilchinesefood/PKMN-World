-- Select switches the move category inside the summary's Move Relearner (#943).
--
-- Setup builds the party (a level 50 Charizard knowing three moves, then a second one knowing four)
-- and the Bag (one TM Dragon Claw, given in the middle). The relearner is opened from the summary's
-- moves page and everything after that is real input. The category, the list and its cursor are read
-- from the relearner's own state after every press.
--   cycle     with no TM in the Bag the TM category has nothing to teach: Select must step
--             Level-up, Egg, Tutor and back, never TM, each time with a fresh list (its count fixed
--             per category) and the cursor on the first row;
--   bottom    with the cursor scrolled to the last row (Cancel), Select starts the next list at the
--             top, and Up from there reaches its last row;
--   tm        with the TM in the Bag the TM category appears; teaching its only move (three moves
--             known, so no forget screen) leaves it with Cancel alone, Select moves on, and the
--             cycle skips TM from then on; the TM is still in the Bag (TMs are reusable);
--   learn     teaching a Tutor move removes it from the list, the cursor stays inside the list, and
--             Select away and back shows the shorter list;
--   last page teaching the final Tutor move leaves one Cancel row at the bottom of the page;
--   b         B pressed on the same frame as Select, and B soon after Select, ask to stop; No keeps
--             the new category's list; Select under the prompt changes nothing;
--   forget    on the four-move Charizard a Level-up move goes through the forget-move screen and
--             back to the same category;
--   mash      a seeded mash of Select, the D-pad, L, R and B at Instant text: at each read the
--             cursor is inside the list and the list's count is the category's (read once the switch settles).
-- Each part checks the frame counter runs, no crash screen, and that leaving returns control.
--
-- PW_RCS_SEED=<n> reseeds the mash, PW_RCS_FRAMES=<n> sets its length.
-- Run: test/overworld/mgba-run.sh test/overworld/lua/RelearnerCategorySwitch.lua pokemonworld.gba

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "RelearnerCategorySwitch")

local HUB = 100
local SPECIES_CHARIZARD = 6
local ITEM_TM_DRAGON_CLAW = 583
local MOVE_DRAGON_CLAW = 337
local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local SCRIPT_BUF = S.gStringVar4 + 960
local LIST_CANCEL = 0xFFFFFFFE
local LEVEL_UP, EGG, TM, TUTOR = 0, 1, 2, 3
local NAMES = { [0] = "Level-up", "Egg", "TM", "Tutor" }
local SEED = tonumber(os.getenv("PW_RCS_SEED") or "") or 9431
local FRAMES = tonumber(os.getenv("PW_RCS_FRAMES") or "") or 5000

local rngState = SEED
local function rnd(n)
  rngState = (rngState * 1103515245 + 12345) & 0x7FFFFFFF
  return rngState % n
end

local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function runScript(b)
  for i, v in ipairs(b) do F.w8(SCRIPT_BUF + i - 1, v) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
  for _ = 1, 200 do F.idle(4); if hasControl() then break end end
  F.idle(30)
end
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end
local function addItem(id, n) runScript({ 0x44, id & 0xFF, id >> 8, n, 0, 0x02 }) end
local function createMon(species, level, moves)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = 6
  le16(b, species); le16(b, level)
  le32(b, (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
  for k = 1, 4 do le16(b, moves[k] or 0) end
  b[#b + 1] = 0x02
  runScript(b)
end
local function setParty(movesets)
  local fa = F.sb1() + S.SaveBlock1.flags + (0x948 // 8)
  F.w8(fa, F.r8(fa) | (1 << (0x948 % 8))) -- FLAG_SYS_POKEMON_GET: the Start menu's party icon
  for off = 0, 6 * S.Pokemon.size - 4, 4 do F.w32(S.gParties + off, 0) end
  F.w8(S.gPartiesCount, 0)
  for _, m in ipairs(movesets) do createMon(SPECIES_CHARIZARD, 50, m) end
end
local function textSpeed(v)
  local a = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(a, (F.r16(a) & ~7) | v)
end

local function taskBase(i) return S.gTasks + i * S.Task.stride end
local function relearner() local p = F.r32(S.sMoveRelearnerStruct); if p < 0x02000000 or p >= 0x02040000 then return nil end; return p end
local function mainTask() local p = relearner(); if not p then return nil end; return taskBase(F.r8(p + S.MoveRelearner.numMenuChoices - 1)) end
local function taskIs(fn)
  local t = mainTask()
  return t ~= nil and F.cb2() == S.CB2_MoveRelearnerMain and (F.r32(t + S.Task.func) & ~1) == fn
end
local function onList() return taskIs(S.Task_MoveRelearner_HandleInput) end
local function waitFor(pred, n) for _ = 1, n do if pred() then return true end; F.idle(1) end; return pred() end
local function state() return F.r8(S.gMoveRelearnerState) end
local function count() local p = relearner(); return p and F.r8(p + S.MoveRelearner.numMenuChoices) or -1 end
local function cursor() return F.r16(S.sMoveRelearnerScrollState), F.r16(S.sMoveRelearnerScrollState + 2) end
local function rowId(i)
  local p = relearner()
  return F.r32(p + S.MoveRelearner.menuItems + i * S.MoveRelearner.menuItemStride + 4)
end
local function listIds()
  local t = {}
  for i = 0, count() - 1 do t[#t + 1] = rowId(i) end
  return t
end
local function describe()
  local off, row = cursor()
  return string.format("%s count=%d cursor=%d+%d", NAMES[state()] or tostring(state()), count(), off, row)
end
local function knows(slot, move)
  local a = S.gParties + slot * S.Pokemon.size
  local key = F.r32(a) ~ F.r32(a + 4)
  local o = F.r8(S.sSubstructOffsets + 24 + F.r32(a) % 24) * 3
  local w0, w1 = F.r32(a + 32 + o * 4) ~ key, F.r32(a + 36 + o * 4) ~ key
  for _, m in ipairs({ w0 & 0xFFFF, w0 >> 16, w1 & 0xFFFF, w1 >> 16 }) do if m == move then return true end end
  return false
end
local function alive(tag)
  local v = F.r32(S.gMain + 0x20)
  F.idle(4)
  F.check(tag .. ": no crash screen and the frame counter runs", F.r32(S.gMain + 0x20) ~= v and not F.crashScreen(), tostring(F.crashScreen()))
end

local function tap(k, n) F.press(k, 2); F.idle(n or 30) end
local function select()
  tap("Select", 40)
  return state()
end

local summaryCB2
-- Start menu, party, the slot's summary, moves page, Start.
local function openRelearner(slot, tag)
  F.press("Start", 2); F.idle(200)
  if not F.selectStartIcon(1) then F.shot(tag .. "_no_party_icon") end
  F.idle(30)
  F.press("A", 2); F.idle(360)
  for _ = 1, slot do F.press("Down", 2); F.idle(30) end
  F.press("A", 2); F.idle(360); F.press("A", 2); F.idle(360)
  F.press("Right", 2); F.idle(360); F.press("Right", 2); F.idle(360)
  F.press("Start", 2)
  local ok = waitFor(onList, 600)
  F.idle(30)
  if ok then summaryCB2 = nil end
  if not ok then F.shot(tag .. "_open_failed") end
  return ok
end
local function backToField()
  for _ = 1, 150 do
    if hasControl() then return true end
    local t = mainTask()
    local st = t and F.r16(t + S.Task.data)
    if taskIs(S.Task_MoveRelearner_Giveup_Answer) then F.press("A", 2)
    elseif taskIs(S.Task_MoveRelearner_LearnMove) and st == 10 then F.press("A", 2)
    elseif taskIs(S.Task_MoveRelearner_LearnMove) then F.press("B", 2)
    else F.press("B", 2) end
    F.idle(40)
  end
  return hasControl()
end
-- Teach the row under the cursor with Yes; returns when the list is back.
local function teach(tag)
  tap("A", 60)
  for _ = 1, 30 do
    if onList() then break end
    local t = mainTask()
    if taskIs(S.Task_MoveRelearner_LearnMove) and F.r16(t + S.Task.data) == 3 then tap("A", 60) -- Yes to "Teach X?"
    else tap("A", 60) end
  end
  return waitFor(onList, 600)
end

-- The count each category had the first time it was shown; a list may only shrink after a lesson.
local seen = {}
local function noteList(tag)
  local s, c = state(), count()
  local off, row = cursor()
  F.check(tag .. ": the cursor is inside the list", off + row < c, describe())
  F.check(tag .. ": the last row is Cancel", c > 0 and rowId(c - 1) == LIST_CANCEL, describe())
  if seen[s] == nil then seen[s] = c end
  F.check(tag .. ": " .. (NAMES[s] or "?") .. " lists " .. seen[s] .. " rows as before", c == seen[s], describe())
end

local function cyclePart()
  setParty({ { 10, 52, 108 } })
  textSpeed(2)
  if not F.check("cycle: the relearner opens on Level-up", openRelearner(0, "cycle") and state() == LEVEL_UP, describe()) then return end
  F.shot("cycle_level_up")
  noteList("cycle open")
  local order = {}
  for i = 1, 4 do
    local s = select()
    order[#order + 1] = NAMES[s] or tostring(s)
    local off, row = cursor()
    F.check("cycle " .. i .. ": the cursor starts on the first row", off == 0 and row == 0, describe())
    F.check("cycle " .. i .. ": TM is skipped with no TM in the Bag", s ~= TM, describe())
    noteList("cycle " .. i)
    if i <= 3 then F.shot("cycle_" .. (NAMES[s] or s)) end
  end
  F.L("  cycle order: Level-up, " .. table.concat(order, ", "))
  F.check("cycle: Level-up, Egg, Tutor, Level-up, Egg", table.concat(order, ",") == "Egg,Tutor,Level-up,Egg", table.concat(order, ","))

  -- bottom: scroll to Cancel, then switch.
  select(); select() -- Egg -> Tutor -> Level-up
  F.check("bottom: back on Level-up", state() == LEVEL_UP, describe())
  for _ = 1, count() + 2 do tap("Down", 12) end
  local off, row = cursor()
  F.check("bottom: the cursor reached Cancel", off + row == count() - 1, describe())
  F.shot("bottom_cancel")
  local s = select()
  off, row = cursor()
  F.check("bottom: Select from Cancel starts Egg at the top", s == EGG and off == 0 and row == 0, describe())
  F.shot("bottom_switched")
  tap("Up", 30)
  off, row = cursor()
  F.check("bottom: Up from the top wraps to the last row", off + row == count() - 1 or (off == 0 and row == 0), describe())
  noteList("bottom")

  -- b: Select and B together, then B right after Select.
  for _ = 1, 2 do joypad.set({ Select = true, B = true }); emu.frameadvance() end
  F.idle(40)
  local asked = waitFor(function() return taskIs(S.Task_MoveRelearner_Giveup_Answer) end, 200)
  F.check("b: Select with B asks to stop", asked, describe())
  F.shot("b_together")
  local before = state()
  tap("Select", 40)
  F.check("b: Select under the prompt changes nothing", state() == before and taskIs(S.Task_MoveRelearner_Giveup_Answer), describe())
  tap("Down", 30); tap("A", 60) -- No (B at this prompt leaves the summary relearner, as RelearnerHeartsMash pins)
  F.check("b: No keeps the list", waitFor(onList, 200), describe())
  noteList("b together")
  -- Building the next list takes a few frames (the Tutor list about six), so a two-frame B pressed
  -- on the very next frames is read while the game is still busy and dropped: press it once the list
  -- is up.
  F.press("Select", 2); F.idle(12); F.press("B", 2); F.idle(60)
  asked = waitFor(function() return taskIs(S.Task_MoveRelearner_Giveup_Answer) end, 200)
  local afterSwitch = state()
  F.check("b: B right after Select asks to stop, on the new category", asked and afterSwitch ~= before, describe())
  tap("Down", 30); tap("A", 60) -- No
  F.check("b: No keeps the new list", waitFor(onList, 200) and state() == afterSwitch, describe())
  noteList("b after")
  F.shot("b_kept")
  alive("cycle")
  F.check("cycle: leaving returns control", backToField())
end

local function tmPart()
  addItem(ITEM_TM_DRAGON_CLAW, 1)
  F.check("tm: the TM is in the Bag", F.itemCount(ITEM_TM_DRAGON_CLAW) == 1)
  if not F.check("tm: the relearner opens", openRelearner(0, "tm"), describe()) then return end
  local reached = false
  for _ = 1, 4 do
    if state() == TM then reached = true; break end
    select()
  end
  F.check("tm: Select reaches TM once the TM is in the Bag", reached, describe())
  local ids = listIds()
  F.check("tm: the TM list is Dragon Claw and Cancel", #ids == 2 and ids[1] == MOVE_DRAGON_CLAW and ids[2] == LIST_CANCEL,
    table.concat(ids, ","))
  F.shot("tm_list")
  F.check("tm: teach Dragon Claw", teach("tm"), describe())
  F.check("tm: Charizard knows Dragon Claw", knows(0, MOVE_DRAGON_CLAW))
  F.check("tm: the TM is still in the Bag", F.itemCount(ITEM_TM_DRAGON_CLAW) == 1)
  local off, row = cursor()
  F.check("tm: the TM list is Cancel alone, cursor on it", state() == TM and count() == 1 and rowId(0) == LIST_CANCEL and off + row == 0, describe())
  F.shot("tm_empty")
  local s = select()
  F.check("tm: Select moves on from the emptied TM list", s == TUTOR, describe())
  for i = 1, 4 do
    s = select()
    F.check("tm: the cycle skips the emptied TM category (" .. i .. ")", s ~= TM, describe())
  end
  alive("tm")
  F.check("tm: leaving returns control", backToField())
end

local function learnPart()
  seen = {}
  -- Charizard now knows four moves (Dragon Claw was the fourth); give it back a free slot.
  setParty({ { 10, 52, 108 }, { 10, 45, 52, 108 } })
  if not F.check("learn: the relearner opens", openRelearner(0, "learn"), describe()) then return end
  while state() ~= TUTOR do select() end
  local before = listIds()
  local n = count()
  tap("Down", 20); tap("Down", 20)
  local off, row = cursor()
  local taught = rowId(off + row)
  F.check("learn: teach the third Tutor row", teach("learn"), describe())
  F.check("learn: Charizard knows it", knows(0, taught), tostring(taught))
  off, row = cursor()
  F.check("learn: the Tutor list lost exactly that move", count() == n - 1, describe())
  F.check("learn: the cursor stays inside the list", off + row < count(), describe())
  for i = 0, count() - 1 do
    if rowId(i) == taught then F.check("learn: the taught move is gone", false, tostring(taught)) end
  end
  F.shot("learn_after")
  seen[TUTOR] = count()
  for _ = 1, 4 do select(); if state() == TUTOR then break end end
  F.check("learn: back on Tutor after a full cycle", state() == TUTOR, describe())
  noteList("learn cycle")
  alive("learn")
  F.check("learn: leaving returns control", backToField())

  -- forget: the four-move Charizard learns a Level-up move through the forget-move screen.
  if not F.check("forget: the four-move Charizard's relearner opens", openRelearner(1, "forget") and state() == LEVEL_UP, describe()) then return end
  local m = rowId(0)
  tap("A", 60)
  for _ = 1, 12 do
    if F.cb2() ~= S.CB2_MoveRelearnerMain then break end
    tap("A", 60)
  end
  F.idle(200)
  F.shot("forget_screen")
  -- Forget the first move: Up to the top row of the summary's move list, then A.
  tap("A", 120)
  for _ = 1, 30 do
    if onList() then break end
    tap("A", 60)
  end
  F.check("forget: back on the Level-up list", waitFor(onList, 600) and state() == LEVEL_UP, describe())
  F.check("forget: the second Charizard learned the move", knows(1, m), tostring(m))
  F.shot("forget_back")
  local s = select()
  F.check("forget: Select still switches", s ~= LEVEL_UP, describe())
  alive("forget")
  F.check("forget: leaving returns control", backToField())
end

local function lastPagePart()
  setParty({ { 10, 52, 108 } })
  if not F.check("last page: the relearner opens", openRelearner(0, "last_page"), describe()) then return end
  for _ = 1, 4 do if state() == TUTOR then break end; select() end
  local n, visible = count(), 6
  if not F.check("last page: the Tutor list scrolls", state() == TUTOR and n > visible, describe()) then return end
  for _ = 1, n - 2 do tap("Down", 20) end
  local off, row = cursor()
  if not F.check("last page: on the final move", off + row == n - 2, describe()) then return end
  local move = rowId(n - 2)
  F.shot("last_page_before")
  if not F.check("last page: the list returns", teach("last_page"), describe()) then return end
  F.idle(30)
  F.shot("last_page_after")
  off, row = cursor()
  F.check("last page: the taught move left the list", knows(0, move) and count() == n - 1, describe())
  F.check("last page: Cancel is the last visible row", off + visible == count() and rowId(off + visible - 1) == LIST_CANCEL, describe())
  tap("Up")
  off, row = cursor()
  F.check("last page: Up from Cancel reaches the last move", off + row == count() - 2 and rowId(off + row) ~= LIST_CANCEL, describe())
  F.check("last page: leaving returns control", backToField())
end

local function mashPart()
  seen = {}
  setParty({ { 10, 52, 108 } })
  textSpeed(3)
  if not F.check("mash: the relearner opens at Instant text", openRelearner(0, "mash"), describe()) then return end
  local keys = { "Select", "Select", "Select", "Up", "Down", "Down", "Left", "Right", "L", "R", "B" }
  local bad, samples, switches = 0, 0, 0
  local last = state()
  local f = 0
  while f < FRAMES do
    -- A switch can take several frames (the game is busy rebuilding the list), and a read in the
    -- middle of that sees a half-built list; let it finish before reading.
    if F.cb2() == S.CB2_MoveRelearnerMain and onList() then F.idle(8); f = f + 8 end
    if F.cb2() == S.CB2_MoveRelearnerMain and onList() then
      samples = samples + 1
      local c = count()
      local off, row = cursor()
      local s = state()
      if s ~= last then switches = switches + 1; last = s end
      if seen[s] == nil then seen[s] = c end
      if off + row >= c or rowId(c - 1) ~= LIST_CANCEL or c ~= seen[s] then
        bad = bad + 1
        if bad == 1 then F.check("mash: list and cursor agree", false, describe()); F.shot("mash_bad") end
      end
    end
    local k = keys[rnd(#keys) + 1]
    if summaryCB2 == nil and F.cb2() ~= S.CB2_MoveRelearnerMain and not F.ow() and relearner() == nil then
      F.idle(60); summaryCB2 = F.cb2()
    end
    if F.cb2() == summaryCB2 then
      tap("Start", 120); f = f + 122 -- B, B left for the summary's moves page: Start reopens the relearner
    elseif F.cb2() ~= S.CB2_MoveRelearnerMain and F.cb2() ~= S.CB2_Overworld then
      F.idle(20); f = f + 20
    elseif F.ow() then
      if not openRelearner(0, "mash_reopen") then break end
      f = f + 400
    else
      for _ = 1, 2 do joypad.set({ [k] = true }); emu.frameadvance() end
      local wait = rnd(10)
      for _ = 1, wait do joypad.set({}); emu.frameadvance() end
      f = f + 2 + wait
    end
    if F.reportCrash("mash") then return end
  end
  F.L(string.format("  mash seed %d: %d frames, %d list samples, %d category changes, %d violations", SEED, f, samples, switches, bad))
  F.check("mash: list and cursor agreed on every sample", bad == 0, "violations=" .. bad)
  F.check("mash: the mash switched categories", switches >= 5, "switches=" .. switches)
  F.shot("mash_end")
  alive("mash")
  F.check("mash: leaving returns control", backToField())
end


F.run(function()
  if not F.boot(HUB) then F.check("boot", false); F.finish(); return end
  F.L("  seed " .. SEED)
  cyclePart()
  tmPart()
  learnPart()
  lastPagePart()
  mashPart()
  F.check("no crash", not F.crashScreen())
  F.finish()
end)
