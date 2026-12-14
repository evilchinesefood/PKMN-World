-- The Start menu's Retire in the Bug-Catching Contest (#1188).
--
-- The three Safari Zones offer Retire on the Start menu and the contest did not, so ending early meant
-- walking back to an attendant at a gate. Retire now sits last on the contest's graphical Start menu
-- and just before Exit on the classic one (the menu of a PW_GRAPHICAL_START_MENU FALSE build). It
-- asks "Would you like to end the contest?" with no speaker. YES runs the attendants' own early end,
-- so it must never say "Time's up!" and must judge exactly as they do. NO does what the Safari Zones'
-- NO does: the graphical Start menu opens again, the player cannot walk under it, and B closes it.
-- The 8-minute clock keeps running throughout.
--
-- Scenarios (`PW_BCRETIRE_ONLY=<text>` runs those whose name contains it):
--   no_catch    - Retire is the last icon and appears once; YES with no catch must read the same lines
--                 as the south attendant's YES from the same savestate ("The contest is over!", the
--                 forfeit), with the team and the chosen follower back at the gate.
--   classic     - Start on the walked-into Relaxation Square sign's box opens the graphical menu with
--                 Retire last, as in the field (#1246). The classic Start menu, opened as the link rooms
--                 open it, lists Retire just before Exit. NO opens the graphical Start menu again, as
--                 the classic Safari menu's NO does; Retire chosen again, YES ends the contest at the gate.
--   judged      - a real catch, then a savestate: one branch retires at the south attendant, the other
--                 from the Start menu. From "The contest is over!" on, both must print the same lines,
--                 give the same prize, return the same team, and the chosen follower walks again.
--   last_second - NO opens the Start menu again; once B closes it, the field is free with contest mode
--                 and the clock on. The menu is opened again 120 frames before the limit and Retire
--                 answered after it has passed: YES ends the contest once with "The contest is over!"
--                 and never "Time's up!"; a branch answering NO instead gets the menu again and, once
--                 it is closed, "Time's up!" on its first step.
--
-- Setup gives a three-Pokemon party through the debug menu, the Johto eighth badge (the debug lead is
-- level 100 and would disobey without it) and warps to the gate. Follow, the attendant, the Start
-- menus, the walk, the battle, the throws and every message are real input. The catch holds the foe at
-- 1 HP asleep. The judge rolls for a catch of 41 to 47 max HP and draws the prize at random, so both
-- judged branches hold gRngValue's four words fixed from "Are you ready for this?" to the first
-- placing. The walk back to the attendant carries a Repel, set before the savestate.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/BugContestStartMenuRetire.lua <rom.gba>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "BugContestStartMenuRetire")

local ONLY = os.getenv("PW_BCRETIRE_ONLY")
local REGION_JOHTO = 2
local GATE_G, GATE_M = 83, 7
local CONTEST_G, CONTEST_M = 83, 5
local FLAG_SYS_POKEMON_GET, FLAG_SYS_POKEDEX_GET = 0x948, 0x949
local FLAG_SYS_BUG_CONTEST_MODE = 0x948 + 0x21
local FLAG_JOHTO_BADGE_8 = 0x63FF
local DAILY_CONTEST_BIT = 0xC1
local FOLLOWER = 0xFE
local OBJ_EVENT_MON = 0x4000
local USM_ICO_PARTY, USM_ICO_RETIRE = 1, 10
local MENU_ACTION_EXIT = 7
local MON = S.Pokemon.size
local B_OUTCOME_CAUGHT = 7
local TIME_LIMIT = 60 * 60 * 8
local MAIN_VBLANK_COUNTER1 = 0x20 -- struct Main.vblankCounter1 (include/main.h)
-- The four words of the SFC32 state (include/random.h struct Sfc32State).
local RNG_HOLD = { 0x1234ABCD, 0x0BADF00D, 0x5EED5EED, 7 }
local QUESTION = "Would you like to end the contest?"
local VAR_REPEL_STEP_COUNT = 0x4021
-- From the grass band back to the south exit.
local BACK = { { 9, 29 }, { 9, 30 }, { 11, 30 }, { 11, 32 }, { 15, 32 }, { 15, 34 }, { 18, 34 },
               { 18, 42 }, { 15, 42 }, { 15, 43 }, { 14, 43 }, { 14, 48 }, { 13, 48 } }

local function count() return F.r8(S.gPartiesCount) end
local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function inContest() return F.grp() == CONTEST_G and F.mapn() == CONTEST_M end
local function atGate() return F.grp() == GATE_G and F.mapn() == GATE_M end
local function sb1Flag(id, on)
  local a, m = F.sb1() + S.SaveBlock1.flags + (id // 8), 1 << (id % 8)
  if on == nil then return (F.r8(a) & m) ~= 0 end
  F.w8(a, on and (F.r8(a) | m) or (F.r8(a) & ~m & 0xFF))
end
local function contestMode() return sb1Flag(FLAG_SYS_BUG_CONTEST_MODE) end
local function johtoFlag(id, on)
  local a, m = F.sb3() + S.SaveBlock3.johtoFlags + (id - 0x6000) // 8, 1 << (id % 8)
  F.w8(a, on and (F.r8(a) | m) or (F.r8(a) & ~m & 0xFF))
end
local function setJohto()
  F.w32(S.gCurrentRegion, REGION_JOHTO)
  F.w8(F.sb2() + S.SaveBlock2.currentRegion, REGION_JOHTO)
end
local function setVar(id, v) F.w16(F.sb1() + S.SaveBlock1.vars + (id - 0x4000) * 2, v) end
local function followerSlot() return F.r8(F.sb2() + S.SaveBlock2.followerSlot) end
local function elapsed() return (F.r32(S.gMain + MAIN_VBLANK_COUNTER1) - F.r32(S.sBugContestStartTime)) & 0xFFFFFFFF end
local function timerOn() return F.r8(S.sBugContestTimerActive) ~= 0 end
local function inBattle() return (F.cb2() & ~1) == (S.BattleMainCB2 & ~1) end
local function hasControl() return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == 2 end

local function species(i)
  local a = S.gParties + i * MON
  local pers = F.r32(a)
  local s0 = F.r8(S.sSubstructOffsets + pers % 24) * 3
  return (F.r32(a + 32 + s0 * 4) ~ pers ~ F.r32(a + 4)) & 0x7FF
end
local function partyList()
  local t = {}
  for i = 0, count() - 1 do t[#t + 1] = string.format("%d:%08X", species(i), F.r32(S.gParties + i * MON)) end
  return table.concat(t, ",")
end
local function followerSpecies()
  for i = 0, 15 do
    local b = S.gObjectEvents + i * S.ObjectEvent.stride
    if (F.r8(b) & 1) == 1 and F.r8(b + S.ObjectEvent.localId) == FOLLOWER then
      local gfx = F.r16(b + S.ObjectEvent.graphicsId)
      if gfx & OBJ_EVENT_MON == 0 then return -1 end
      return gfx & 0x0FFF
    end
  end
  return -1
end

-- gStringVar4 as plain text (letters, digits, common punctuation; line breaks as spaces).
local CH = { [0x00] = " ", [0x1B] = "e", [0xAB] = "!", [0xAC] = "?", [0xAD] = ".", [0xAE] = "-", [0xB0] = "...",
             [0xB8] = ",", [0xB4] = "'", [0xF0] = ":", [0xFE] = " ", [0xFA] = " ", [0xFB] = " " }
for i = 0, 25 do CH[0xBB + i] = string.char(65 + i); CH[0xD5 + i] = string.char(97 + i) end
for i = 0, 9 do CH[0xA1 + i] = string.char(48 + i) end
local function decode(addr, max)
  local t = {}
  for i = 0, max or 400 do
    local c = F.r8(addr + i)
    if c == 0xFF then break end
    t[#t + 1] = CH[c] or "#"
  end
  return (table.concat(t):gsub("%s+", " "))
end
local function text() return decode(S.gStringVar4) end

local function tapDown(n) for _ = 1, n do F.press("Down", 3); F.idle(16) end end
local function drain(tries)
  for i = 1, tries or 40 do
    F.press("B", 3); F.idle(20)
    if i % 5 == 0 and F.ensureFree() then return true end
  end
  return F.ensureFree()
end
local function debugAction(path, tag)
  F.dbg(); F.idle(60)
  for i, row in ipairs(path) do
    tapDown(row); F.press("A", 3); F.idle(i == #path and 240 or 60)
  end
  if not drain(20) then F.L("  debug action " .. tag .. " did not return to the field") return false end
  return true
end
local function give(sp)
  F.dbg(); F.idle(60)
  tapDown(3); F.press("A", 3); F.idle(50)
  tapDown(1); F.press("A", 3); F.idle(40)
  F.press("Right", 2); F.idle(10)
  for _ = 1, (sp // 10) % 10 do F.press("Up", 2); F.idle(8) end
  F.press("Left", 2); F.idle(10)
  for _ = 1, sp % 10 - 1 do F.press("Up", 2); F.idle(8) end
  F.press("A", 3); F.idle(30)
  F.press("A", 3); F.idle(80)
  for _ = 1, 10 do F.press("B", 3); F.idle(20) end
  drain(20)
end

-- The graphical Start menu's live state (src/unbound_start_menu.c struct Usm_State).
local function usm()
  local p = F.r32(S.sUsmState)
  if F.r32(S.sUsmMemory) == 0 or p < 0x02000000 or p >= 0x02040000 then return nil end
  local st = { count = F.r8(p + 23), items = {} }
  for i = 0, math.min(st.count, 12) - 1 do st.items[#st.items + 1] = F.r8(p + 11 + i) end
  return st
end
local function openUsm()
  for _ = 1, 3 do
    F.press("Start", 2)
    for _ = 1, 60 do F.idle(2); if usm() then F.idle(30); return usm() end end
    F.idle(30)
  end
  return nil
end
local function menuMax() return F.rs8(S.sMenu + S.Menu.maxCursorPos) end
local function openParty()
  if not openUsm() then return false end
  if not F.selectStartIcon(USM_ICO_PARTY) then F.L("  party icon not found"); return false end
  F.press("A", 2); F.idle(90)
  return F.cb2() == (S.CB2_UpdatePartyMenu & ~1)
end
local function closeParty()
  for _ = 1, 4 do
    F.press("B", 2); F.idle(60)
    if F.ow() then break end
  end
  drain(20)
end
-- The field action list ends Follow, Nickname, Cancel (src/swsh_party_menu.c).
local function partyFollow(slot, tag)
  if not openParty() then return false end
  for _ = 1, slot do F.press("Down", 2); F.idle(12) end
  F.press("A", 2); F.idle(40)
  for _ = 1, menuMax() - 2 do F.press("Down", 2); F.idle(12) end
  F.press("A", 2); F.idle(60)
  F.press("A", 2); F.idle(40)
  closeParty()
  return true
end

local function yesNoLive() return F.taskLive(S.Task_HandleYesNoInput) end
-- Wait for the question's YES/NO box; returns the line and the box's starting cursor.
local function waitQuestion(tag)
  for _ = 1, 600 do
    if yesNoLive() then F.idle(10); return text(), F.mcur() end
    if F.reportCrash(tag .. "_question") then break end
    F.idle(2)
  end
  return text(), nil
end
local function answer(yes)
  if not yes then F.press("Down", 2); F.idle(12) end
  local cur = F.mcur()
  F.press("A", 2); F.idle(4)
  return cur
end

-- Page every message until the contest has handed the team back at the gate, answering the judging
-- party screen with the catch in slot 1. Frame by frame, so that while `hold` is on (from "Are you
-- ready for this?" to the first placing) gRngValue reads the same value on every frame. Returns the
-- lines printed after `before` and the prize the judge drew (VAR_0x8005 at the first placing).
local function pageToGate(tag, before)
  local lines, last, hold, prize = {}, before or text(), false, nil
  for i = 1, 60000 do
    if i % 120 == 0 and F.reportCrash(tag .. "_after") then break end
    local t = text()
    if t ~= last and t ~= "" then
      last = t; lines[#lines + 1] = t; F.L("  " .. tag .. " text: " .. t)
      if t:find("Are you ready for this") then hold = true end
      if t:find("^Placing") and hold then hold = false; prize = F.r16(S.gSpecialVar_0x8005) end
    end
    if hold then for k = 1, 4 do F.w32(S.gRngValue + (k - 1) * 4, RNG_HOLD[k]) end end
    if atGate() and not contestMode() and F.ow() then break end
    if not hold and F.cb2() == (S.CB2_UpdatePartyMenu & ~1) then
      F.idle(30); F.press("Down", 2); F.idle(20); F.press("A", 2); F.idle(40)
      if F.cb2() == (S.CB2_UpdatePartyMenu & ~1) then F.press("A", 2); F.idle(40) end
    else
      joypad.set((i % 14 < 2) and { A = true } or {}); emu.frameadvance()
    end
  end
  drain(30)
  return lines, prize
end
local function joined(lines) return table.concat(lines, " | ") end
-- The lines from the announcement on, the part both ends share.
local function fromAnnouncement(lines)
  local t, on = {}, false
  for _, l in ipairs(lines) do
    if l:find("Ding%-dong") then on = true end
    if on then t[#t + 1] = l end
  end
  return t
end
local function count_(lines, needle)
  local n = 0
  for _, l in ipairs(lines) do if l:find(needle, 1, true) then n = n + 1 end end
  return n
end

local A, B, C

local function enterContest()
  F.route({ { 4, 2 } }, "to_attendant"); F.face("Left"); F.press("A", 3); F.idle(40)
  for _ = 1, 400 do
    F.press("A", 2); F.idle(18)
    if inContest() and F.ow() then break end
  end
  drain(30)
  return inContest() and contestMode()
end
-- C, from the third slot, follows at the gate; then in through the south attendant.
local function enterWithChoice(tag)
  F.check(tag .. ": Follow chosen on the third Pokemon", (followerSlot() == 3 or partyFollow(2, tag))
    and followerSlot() == 3, "slot=" .. followerSlot())
  local ok = F.warpTo(0, 8, 3, 0, 0, 7, 0, 0, 0, GATE_G, GATE_M, "gate_" .. tag)
  setJohto()
  johtoFlag(0x6000 + DAILY_CONTEST_BIT, false)
  drain(10)
  if not F.check(tag .. ": warped to the National Park gate", ok, where()) then return false end
  F.check(tag .. ": the chosen third Pokemon follows at the gate", followerSpecies() == C,
    string.format("follower=%d want=%d", followerSpecies(), C))
  return F.check(tag .. ": the attendant lets the player in", enterContest(), where())
end
local function afterContest(tag)
  F.check(tag .. ": the contest ended at the gate with the team back",
    atGate() and not contestMode() and count() == 3, where() .. " party=" .. partyList())
  F.idle(60)
  F.shot(tag .. "_gate_after")
  F.check(tag .. ": the chosen Pokemon follows again after the contest", followerSpecies() == C,
    string.format("follower=%d want=%d slot=%d", followerSpecies(), C, followerSlot()))
end

-- Open the graphical Start menu, check Retire is its last icon, select it and press A.
local function chooseUsmRetire(tag, shoot)
  local st = openUsm()
  if not F.check(tag .. ": the Start menu opens", st ~= nil) then return false end
  local n = 0
  for _, it in ipairs(st.items) do if it == USM_ICO_RETIRE then n = n + 1 end end
  F.check(tag .. ": Retire is the last icon of the contest's Start menu, once",
    st.items[#st.items] == USM_ICO_RETIRE and n == 1, "items=" .. table.concat(st.items, ","))
  if not F.selectStartIcon(USM_ICO_RETIRE) then
    for _ = 1, 3 do F.press("B", 2); F.idle(30) end
    return false
  end
  F.idle(30)
  if shoot then F.shot(tag .. "_retire_selected") end
  F.press("A", 2); F.idle(4)
  return true
end
-- The question: worded as the owner chose, with no speaker, YES first.
local function checkQuestion(tag, shoot)
  local q, cur = waitQuestion(tag)
  if shoot then F.shot(tag .. "_question") end
  F.check(tag .. ": Retire asks \"" .. QUESTION .. "\"", q == QUESTION, q)
  F.check(tag .. ": the YES/NO box starts on YES", cur == 0, "cursor=" .. tostring(cur))
  return q == QUESTION
end
-- The rest of `path` from the player's tile: a wild battle can start anywhere on the corridor, so
-- walk back from the segment the player stands on (or from the start, out on the grass band).
local function pathFromHere(path)
  local x, y = F.pos()
  for i = #path - 1, 1, -1 do
    local a, b = path[i], path[i + 1]
    local onX = a[1] == b[1] and x == a[1] and y >= math.min(a[2], b[2]) and y <= math.max(a[2], b[2])
    local onY = a[2] == b[2] and y == a[2] and x >= math.min(a[1], b[1]) and x <= math.max(a[1], b[1])
    if onX or onY then
      local rest = {}
      for j = i + 1, #path do rest[#rest + 1] = path[j] end
      return rest
    end
  end
  return path
end
-- The south attendant's own question at the exit trigger.
local function attendantQuestion(tag, path)
  if path then F.route(pathFromHere(path), tag .. "_back") end
  F.leg(13, 48)
  F.step("Down")
  local q, cur = waitQuestion(tag)
  F.check(tag .. ": the attendant asks his question", q:find(QUESTION, 1, true) ~= nil and cur == 0, q)
end

local function scNoCatch()
  local tag = "no_catch"
  if not enterWithChoice(tag) then return end
  local ss = F.out .. "BugContestStartMenuRetire_nocatch.ss"
  client.savestate(ss)
  attendantQuestion(tag .. "_attendant")
  local before = text()
  answer(true)
  local att = fromAnnouncement((pageToGate(tag .. "_attendant", before)))
  client.loadstate(ss)
  F.idle(10)
  if not chooseUsmRetire(tag, true) then return end
  if not checkQuestion(tag, true) then return end
  before = text()
  answer(true)
  local lines = fromAnnouncement((pageToGate(tag, before)))
  F.check(tag .. ": YES says the contest is over", lines[1] ~= nil and lines[1]:find("contest is over", 1, true) ~= nil,
    joined(lines))
  F.check(tag .. ": YES never says \"Time's up!\"", count_(lines, "Time's up") == 0, joined(lines))
  F.check(tag .. ": with no catch the contest is forfeited", count_(lines, "forfeited") == 1, joined(lines))
  F.check(tag .. ": the lines match the attendant's early end", joined(lines) == joined(att),
    "retire=" .. joined(lines) .. " attendant=" .. joined(att))
  afterContest(tag)
end

-- The icon the graphical Start menu has selected.
local function usmSelected()
  local p = F.r32(S.sUsmState)
  if not usm() then return nil end
  local index = F.r8(p + 10) + F.r8(p + 5)
  return F.r8(p + 11 + index)
end
-- NO answers as the Safari Zones' NO does (SafariZone_EventScript_RetirePrompt): the graphical
-- Start menu opens again over a field the player cannot walk (a step toward `free`, an open tile,
-- must not move them), and B closes it. Returns the icon the reopened menu selects, or nil.
local function noReopensMenu(tag, cur, free)
  local st = nil
  for _ = 1, 300 do st = usm(); if st then break end; F.idle(2) end
  F.idle(30)
  F.shot(tag .. "_after_no")
  local sel = usmSelected()
  local x0, y0 = F.pos()
  local walked = F.step(free or "Up")
  local x1, y1 = F.pos()
  F.check(tag .. ": NO opens the Start menu again, as in the Safari Zones",
    cur == 1 and st ~= nil and usm() ~= nil and not walked and x1 == x0 and y1 == y0,
    string.format("cursor=%d menu=%s selected=%s walked=%s", cur, tostring(st ~= nil), tostring(sel), tostring(walked)))
  for _ = 1, 20 do
    if not usm() and hasControl() then break end
    F.press("B", 3); F.idle(30)
  end
  F.check(tag .. ": B closes the reopened Start menu", not usm() and hasControl(), where())
  return sel
end

-- From below the Relaxation Square sign: walk into it and press Start while its box is up, which opens
-- the field's graphical menu with Retire last (#1246); close it, open the classic menu as the link rooms
-- open it, check it lists Retire just before Exit, and choose Retire.
local function chooseClassicRetire(tag)
  F.press("Up", 6)
  local sign = false
  for _ = 1, 120 do if F.r8(S.gMsgBoxIsCancelable) ~= 0 then sign = true; break end; F.idle(1) end
  if not F.check(tag .. ": walking into the sign opens its box", sign) then return end
  F.idle(30)
  F.press("Start", 2)
  local st = nil
  for _ = 1, 240 do st = usm(); if st then break end; F.idle(1) end
  F.idle(30)
  F.shot(tag .. "_sign_start")
  F.check(tag .. ": Start on the sign's box opens the graphical Start menu with Retire last, as in the field",
    st ~= nil and st.items[#st.items] == USM_ICO_RETIRE, st and ("items=" .. table.concat(st.items, ",")) or "no graphical menu")
  for _ = 1, 10 do
    if not usm() and hasControl() then break end
    F.press("B", 3); F.idle(30)
  end
  F.w8(S.sNumStartMenuActions, 0)
  if not F.check(tag .. ": the classic Start menu opens as in a link room", F.openClassicStartMenu()) then return end
  local n = 0
  for _ = 1, 240 do n = F.r8(S.sNumStartMenuActions); if n > 0 then break end; F.idle(1) end
  F.idle(60)
  local acts, names = {}, {}
  for i = 0, n - 1 do
    local a = F.r8(S.sCurrentStartMenuActions + i)
    acts[#acts + 1] = a
    names[#names + 1] = decode(F.r32(S.sStartMenuItems + a * 8), 16)
  end
  F.shot(tag .. "_menu")
  local retireAt = nil
  for i, a in ipairs(acts) do if F.r32(S.sStartMenuItems + a * 8) == S.gText_MenuRetire then retireAt = i end end
  if not F.check(tag .. ": the classic contest menu lists Retire just before Exit",
    n >= 2 and retireAt == n - 1 and acts[n] == MENU_ACTION_EXIT, table.concat(names, ",")) then
    for _ = 1, 3 do F.press("B", 2); F.idle(30) end
    return
  end
  for _ = 1, 12 do
    if F.r8(S.sStartMenuCursorPos) == retireAt - 1 then break end
    F.press("Down", 2); F.idle(12)
  end
  F.shot(tag .. "_retire_row")
  F.press("A", 2); F.idle(4)
  return checkQuestion(tag, true)
end

local function scClassic()
  local tag = "classic"
  if not enterWithChoice(tag) then return end
  if not F.check(tag .. ": walked below the Relaxation Square sign",
    F.route({ { 14, 43 }, { 17, 43 }, { 17, 46 }, { 16, 46 } }, tag .. "_to_sign"), where()) then return end
  if not chooseClassicRetire(tag .. "_no") then return end
  noReopensMenu(tag .. "_no", answer(false), "Right")   -- back the way the player came
  F.check(tag .. ": NO keeps the contest and its clock running",
    contestMode() and timerOn() and inContest() and elapsed() < TIME_LIMIT, where())
  if not chooseClassicRetire(tag) then return end
  local before = text()
  answer(true)
  local lines = fromAnnouncement((pageToGate(tag, before)))
  F.check(tag .. ": YES says the contest is over and never \"Time's up!\"",
    lines[1] ~= nil and lines[1]:find("contest is over", 1, true) ~= nil and count_(lines, "Time's up") == 0, joined(lines))
  afterContest(tag)
end

-- Walk the y=29 grass band until a wild battle starts.
local CORRIDOR = { { 12, 43 }, { 15, 43 }, { 15, 42 }, { 18, 42 }, { 18, 34 },
                   { 15, 34 }, { 15, 32 }, { 11, 32 }, { 11, 30 }, { 9, 30 }, { 9, 29 } }
local function findBattle(tag, skipCorridor)
  if not skipCorridor then F.route(CORRIDOR, tag .. "_corridor") end
  local dir = "Right"
  for _ = 1, 400 do
    if inBattle() then return true end
    local x, y = F.pos()
    if y ~= 29 then F.leg(x, 29) end
    if dir == "Right" and x >= 31 then dir = "Left" elseif dir == "Left" and x <= 10 then dir = "Right" end
    if not F.step(dir) then
      for _ = 1, 60 do if inBattle() then return true end; emu.frameadvance() end
      if not inBattle() then dir = (dir == "Right") and "Left" or "Right"; F.press("B", 2); F.idle(20) end
    end
  end
  return inBattle()
end
local function isAction()
  local cb = F.r32(S.gBattlerControllerFuncs) & ~1
  for _, fn in ipairs(S.ActionInputFunctions) do if cb == (fn & ~1) then return true end end
  return false
end
-- Throw contest balls with the R shortcut at a foe held at 1 HP and asleep until it is caught; page
-- the rest with B (which declines the nickname). Returns the outcome.
local function throwBalls(tag)
  for _ = 1, 1500 do if F.battlers() >= 2 then break end; emu.frameadvance() end
  local outcome = 0
  for i = 1, 9000 do
    if F.outcome() ~= 0 then outcome = F.outcome() end
    if not inBattle() then break end
    if isAction() then
      F.idle(20)
      F.w16(S.gBattleMons + S.BattlePokemon.size + S.BattlePokemon.hp, 1)
      F.w32(S.gBattleMons + S.BattlePokemon.size + S.BattlePokemon.status1, 3)
      if F.r8(S.gLastUsedBallMenuPresent) ~= 0 then F.press("R", 2); F.idle(30) else F.idle(10) end
    elseif i % 15 == 0 then
      F.press("B", 2); joypad.set({})
    else
      emu.frameadvance()
    end
    if i % 120 == 0 and F.reportCrash(tag .. "_battle") then break end
  end
  for _ = 1, 900 do if F.ow() then break end; emu.frameadvance() end
  return outcome
end

-- A Repel stops new grass rolls but an already visible Pokemon can
-- still reach the player while the field settles. Keep the catch and
-- leave that extra encounter with Run before saving either branch.
local function backOnField(tag)
  local ran = false
  for i = 1, 3600 do
    if F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) ~= 0 then
      if ran then F.check(tag .. ": ran from the extra encounter", F.outcome() == 4, "outcome=" .. F.outcome()) end
      return true
    end
    if i % 20 == 0 then
      local key = F.wildRunKey()
      if key == "A" and not ran then
        F.shot(tag .. "_run")
        ran = true
      end
      F.press(key or "B", 2)
    else F.idle(1) end
  end
  return false
end

local function scJudged()
  local tag = "judged"
  if not enterWithChoice(tag) then return end
  local caught = false
  for n = 1, 4 do
    if not F.check(string.format("%s: a wild battle starts in the grass (%d)", tag, n), findBattle(tag .. n, n > 1), where()) then return end
    if throwBalls(tag .. n) == B_OUTCOME_CAUGHT then caught = true; break end
    drain(20)
  end
  if not F.check(tag .. ": a contest Pokemon was caught for real", caught and count() == 2, "party=" .. partyList()) then return end
  local catch = species(1)
  -- Both branches start from the same free field with a Repel and the same catch.
  setVar(VAR_REPEL_STEP_COUNT, 250)
  drain(20)
  if not F.check(tag .. ": back in the contest with the catch", backOnField(tag)
    and inContest() and contestMode() and count() == 2 and species(1) == catch, where()) then return end
  F.L(string.format("  %s: caught species %d, max HP %d", tag, catch, F.r16(S.gParties + MON + S.Pokemon.maxHP)))
  local ss = F.out .. "BugContestStartMenuRetire_judged.ss"
  client.savestate(ss)

  local function result(lines, prize)
    return { lines = fromAnnouncement(lines), prize = prize or -1,
             prizeCount = (prize and prize > 0) and F.itemCount(prize) or -1, party = partyList(), follower = followerSpecies() }
  end
  attendantQuestion(tag .. "_attendant", BACK)
  local before = text()
  answer(true)
  local att = result(pageToGate(tag .. "_attendant", before))
  F.shot(tag .. "_attendant_gate")

  client.loadstate(ss)
  F.idle(10)
  if not chooseUsmRetire(tag, false) then return end
  if not checkQuestion(tag, false) then return end
  before = text()
  answer(true)
  local ret = result(pageToGate(tag, before))
  F.check(tag .. ": the catch was judged", count_(ret.lines, "judge") >= 1 and count_(ret.lines, "Placing") == 2, joined(ret.lines))
  F.check(tag .. ": YES never says \"Time's up!\"", count_(ret.lines, "Time's up") == 0, joined(ret.lines))
  F.check(tag .. ": the judging lines match the attendant's early end", joined(ret.lines) == joined(att.lines),
    "retire=" .. joined(ret.lines) .. " attendant=" .. joined(att.lines))
  F.check(tag .. ": the same prize lands in the Bag", ret.prize > 0 and ret.prize == att.prize and ret.prizeCount == att.prizeCount,
    string.format("retire=%d x%d attendant=%d x%d", ret.prize, ret.prizeCount, att.prize, att.prizeCount))
  F.check(tag .. ": the same team comes back", ret.party == att.party, "retire=" .. ret.party .. " attendant=" .. att.party)
  F.check(tag .. ": the same follower walks", ret.follower == att.follower and ret.follower == C,
    string.format("retire=%d attendant=%d want=%d", ret.follower, att.follower, C))
  afterContest(tag)
end

local function scLastSecond()
  local tag = "last_second"
  if not enterWithChoice(tag) then return end
  if not chooseUsmRetire(tag, false) then return end
  if not checkQuestion(tag, false) then return end
  local cur = answer(false)
  local sel = noReopensMenu(tag, cur)
  F.check(tag .. ": the reopened Start menu selects Retire", sel == USM_ICO_RETIRE, "selected=" .. tostring(sel))
  F.check(tag .. ": the field is back with the contest and its clock running",
    contestMode() and timerOn() and inContest() and elapsed() < TIME_LIMIT,
    string.format("mode=%s timer=%s elapsed=%d", tostring(contestMode()), tostring(timerOn()), elapsed()))
  F.check(tag .. ": after NO the player walks", F.step("Up") and inContest(), where())

  while elapsed() < TIME_LIMIT - 120 do F.idle(30) end
  if not chooseUsmRetire(tag .. "_late", false) then return end
  local q = waitQuestion(tag)
  while elapsed() <= TIME_LIMIT do F.idle(1) end
  F.idle(10)
  F.L(string.format("  %s: answering with elapsed %d of %d", tag, elapsed(), TIME_LIMIT))
  F.check(tag .. ": the question is up after the limit", q == QUESTION and yesNoLive() and elapsed() > TIME_LIMIT, q)
  local ss = F.out .. "BugContestStartMenuRetire_last.ss"
  client.savestate(ss)

  local before = text()
  noReopensMenu(tag .. "_late", answer(false))
  F.step("Up")
  local nolines = fromAnnouncement((pageToGate(tag .. "_no", before)))
  F.check(tag .. ": NO past the limit gets \"Time's up!\" on the first step", nolines[1] ~= nil
    and nolines[1]:find("Time's up", 1, true) ~= nil, joined(nolines))

  client.loadstate(ss)
  F.idle(10)
  before = text()
  answer(true)
  local lines = fromAnnouncement((pageToGate(tag, before)))
  F.check(tag .. ": YES on the last second ends the contest once, never \"Time's up!\"",
    count_(lines, "Ding-dong") == 1 and count_(lines, "contest is over") == 1 and count_(lines, "Time's up") == 0, joined(lines))
  afterContest(tag)
end

local SCENARIOS = {
  { "no_catch", scNoCatch }, { "classic", scClassic }, { "judged", scJudged }, { "last_second", scLastSecond },
}

F.run(function()
  if not F.boot(100) then F.check("boot to the hub", false); F.finish(); return end
  setJohto()
  sb1Flag(FLAG_SYS_POKEMON_GET, true); sb1Flag(FLAG_SYS_POKEDEX_GET, true)
  johtoFlag(FLAG_JOHTO_BADGE_8, true)
  F.check("setup: debug Set Party ran", debugAction({ 2, 9 }, "set_party") and count() >= 1, "count=" .. count())
  for _, sp in ipairs({ 19, 21 }) do give(sp) end
  A, B, C = species(0), species(1), species(2)
  F.check("setup: three different species in the party", count() == 3 and A ~= B and B ~= C and A ~= C,
    "party=" .. partyList())
  local n = 0
  for _, sc in ipairs(SCENARIOS) do
    if not ONLY or sc[1]:find(ONLY, 1, true) then
      n = n + 1
      if n > 1 then F.warpTo(1, 0, 0, 0, 0, 0, 0, 0, 0, 100, 0, "hub" .. n) end
      sc[2]()
    end
  end
  F.L("frames used: " .. emu.framecount())
  F.check("no crash", not F.crashScreen())
  F.finish()
end)
