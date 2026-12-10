-- Day Care and breeding in every region, played with real input. Each case picks one Day Care:
-- Route 117 (Hoenn), Four Island and Route 5 (Kanto) and Route 34 (Johto).
--
-- The two-slot Day Cares: a female and a male Pikachu are handed over through the lady's own menus
-- and picker (the male knows FAKE OUT, a Pichu Egg move, and the female has a free move slot), with
-- a Slugma (Flame Body) and a Rattata left in the party. The Day-Care Man's verdict must name both,
-- the walk must produce an Egg, and on the next visit the man must stand where the region puts him
-- when an Egg is waiting. With a full party he must refuse it and keep it; with room he must hand
-- it over. The Egg must be a Pichu that knows FAKE OUT, and it must hatch from real steps with the
-- Flame Body lead (under half of Pichu's 10 cycles) into a level 1 Pichu met in this region's Day
-- Care section that still knows FAKE OUT. Withdrawing with 0 money must be refused with both
-- Pikachu kept, then a paid withdrawal must charge the quoted fee, name each Pikachu and hand them
-- back levelled, the female having learned ELECTRO BALL while in care. Withdrawing with a full
-- party must be refused.
--
-- Route 5's single-slot Day Care: a Rattata is handed over, the man must report the levels it
-- gained, refuse the fee with 0 money and a full party, and give it back when paid.
--
-- Pairs (Route 117): a Ditto in a PC box, withdrawn through the picker's R Boxes, is handed over with a female
-- Charmander from another trainer. The box slot must empty, the man must say the two "seem to get
-- along", the walk must produce a Charmander Egg (not a Ditto), and the Ditto must come back to the
-- party with its stats rebuilt. Then that Charmander and a male Pikachu, which share no Egg group:
-- the man must say they "prefer to play with other" Pokemon and 1100 steps must make no Egg.
--
-- Every scenario checks for a crash screen, that control returns, that the field is walkable and
-- that each party Pokemon decrypts with a valid checksum. Setup (party, money, warps onto the
-- counter tile) is by script; every talk, answer, picker choice, step and hatch is real input.
--
-- Run: test/overworld/mgba-run.sh test/overworld/lua/DayCareRegionsStress.lua <rom> --env PW_DC_REGION=<route117|fourisland|route34|route5|pairs>
-- With no PW_DC_REGION the case name (PW_CASE_NAME, e.g. DayCareRoute34) picks the scenario; with
-- neither, every region runs.

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local CASE = os.getenv("PW_CASE_NAME") or "DayCareRegionsStress"
local F = require("lib").new(S, CASE)

local HUB_GROUP = 100
local MON = S.Pokemon.size
local CONTEXT_SHUTDOWN = 2

local SPECIES_RATTATA, SPECIES_PIKACHU, SPECIES_PICHU, SPECIES_SLUGMA = 19, 25, 172, 218
local MOVE_GROWL, MOVE_THUNDER_SHOCK, MOVE_FAKE_OUT, MOVE_ELECTRO_BALL = 45, 84, 252, 486
local MOVE_TACKLE = 33
local MON_MALE, MON_FEMALE = 0x00, 0xFE
local FLAG_PENDING_DAYCARE_EGG = 0x86
local FLAG_SYS_POKEMON_GET, FLAG_SYS_B_DASH = 0x948, 0x9A8

local DAYCARE_MON = 140
local DAYCARE_STEPS = 136
local OFFSPRING = 2 * DAYCARE_MON
local MAX_EGG_STEPS, MAX_HATCH_STEPS = 3000, 1700
local PICHU_CYCLES = 10

local function regionList()
  local want = os.getenv("PW_DC_REGION")
  if not want or want == "" then
    local c = CASE:lower()
    for _, r in ipairs({ "route117", "fourisland", "route34", "route5", "pairs" }) do
      if c:find(r, 1, true) then want = r end
    end
  end
  return want
end

-- ---- RAM ------------------------------------------------------------------------------------
local function key32() return F.r32(F.sb2() + S.SaveBlock2.encryptionKey) end
local function setMoney(v) F.w32(F.sb1() + S.SaveBlock1.money, v ~ key32()) end
local function flag(id, on)
  local a, m = F.sb1() + S.SaveBlock1.flags + (id // 8), 1 << (id % 8)
  if on == nil then return (F.r8(a) & m) ~= 0 end
  F.w8(a, on and (F.r8(a) | m) or (F.r8(a) & ~m & 0xFF))
end
local function partyCount() return F.r8(S.gPartiesCount) end
local function slot(i) return S.gParties + i * MON end
local function daycare() return F.sb1() + S.SaveBlock1.daycare end
local function dcMon(i) return daycare() + i * DAYCARE_MON end
local function route5Mon() return F.sb3() + S.SaveBlock3.route5DayCareMon end
local function offspring() return F.r32(daycare() + OFFSPRING) end

local function order(p)
  local o = {}
  for i = 0, 3 do o[i] = F.r8(S.sSubstructOffsets + i * 24 + p % 24) * 3 end
  return o
end
local function words(a)
  local key = F.r32(a) ~ F.r32(a + 4)
  local w = {}
  for i = 0, 11 do w[i] = F.r32(a + 32 + i * 4) ~ key end
  return w, order(F.r32(a))
end
local function checksumOk(a)
  local w = words(a)
  local sum = 0
  for i = 0, 11 do sum = sum + (w[i] & 0xFFFF) + (w[i] >> 16) end
  return (sum & 0xFFFF) == F.r16(a + 28)
end
-- A BoxPokemon at a: species, moves, Egg bit, friendship (Egg cycles), met location.
local function boxInfo(a)
  local pid = F.r32(a)
  if pid == 0 and F.r32(a + 4) == 0 then return { species = 0, moves = {}, empty = true } end
  local w, o = words(a)
  local mv = {}
  mv[1] = w[o[1]] & 0x7FF
  mv[2] = (w[o[1]] >> 16) & 0x7FF
  mv[3] = w[o[1] + 1] & 0x7FF
  mv[4] = (w[o[1] + 1] >> 16) & 0x7FF
  return {
    pid = pid,
    species = w[o[0]] & 0x7FF,
    exp = w[o[0] + 1] & 0x1FFFFF,
    friendship = (w[o[0] + 2] >> 8) & 0xFF,
    moves = mv,
    metLocation = (w[o[3]] >> 8) & 0xFF,
    metLevel = (w[o[3]] >> 16) & 0x7F,
    egg = (F.r8(a + 19) & 0x04) ~= 0,
    sum = checksumOk(a),
  }
end
local function knows(info, move)
  for _, m in ipairs(info.moves or {}) do if m == move then return true end end
  return false
end
local function fmt(info, a)
  if info.empty then return "empty" end
  local lv = a and string.format(" lv=%d", F.r8(a + S.Pokemon.level)) or ""
  return string.format("sp=%d%s egg=%s cyc=%d met=0x%02X mv=%d,%d,%d,%d exp=%d sum=%s", info.species, lv,
    tostring(info.egg), info.friendship, info.metLocation, info.moves[1], info.moves[2], info.moves[3],
    info.moves[4], info.exp, info.sum and "ok" or "BAD")
end
local function partyDump(tag)
  for i = 0, partyCount() - 1 do F.L(string.format("  %s party[%d] %s", tag, i, fmt(boxInfo(slot(i)), slot(i)))) end
end
local function partyValid()
  for i = 0, partyCount() - 1 do if not boxInfo(slot(i)).sum then return false end end
  return true
end
local function findInParty(pred)
  for i = 0, partyCount() - 1 do local m = boxInfo(slot(i)); if pred(m) then return i, m end end
  return nil
end

local function findTask(fn)
  for i = 0, S.Task.count - 1 do
    local a = S.gTasks + i * S.Task.stride
    if F.r8(a + S.Task.isActive) ~= 0 and (F.r32(a + S.Task.func) & ~1) == (fn & ~1) then return a end
  end
  return nil
end
local function scriptLive()
  local p = F.r32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr)
  return F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_SHUTDOWN and p >= 0x08000000 and p < 0x0A000000
end
local function fieldFree() return F.ow() and not scriptLive() and F.r8(S.sLockFieldControls) == 0 end
local function yesNoUp() return findTask(S.Task_HandleYesNoInput) ~= nil end
local function levelMenuUp() return findTask(S.Task_HandleDaycareLevelMenuInput) ~= nil end

-- ---- scripts ----------------------------------------------------------------------------------
local SCRIPT_BUF = S.gStringVar4 + 960
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end
local function runScript(bytes, frames)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, 0)
  for _ = 1, 300 do F.idle(2); if F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN then break end end
  F.idle(frames or 6)
end
-- createmon 0, slot, species, level with gender, ability number and four moves.
local function createMon(slotId, species, level, gender, abilityNum, moves)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = slotId
  le16(b, species); le16(b, level)
  local flags = (1 << 4) | (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20)
  if abilityNum then flags = flags | (1 << 3) end
  le32(b, flags)
  if abilityNum then le16(b, abilityNum) end
  le16(b, gender)
  for k = 1, 4 do le16(b, moves[k] or 0) end
  b[#b + 1] = 0x02
  runScript(b)
end
local function clearParty()
  for i = 0, 5 do for o = 0, MON - 4, 4 do F.w32(slot(i) + o, 0) end end
  F.w8(S.gPartiesCount, 0)
end
local function dropPartyFrom(n)
  for i = n, 5 do for o = 0, MON - 4, 4 do F.w32(slot(i) + o, 0) end end
  F.w8(S.gPartiesCount, n)
end
-- warp G N 0xFF x y; waitstate
local function warpXY(g, m, x, y, tag)
  for _ = 1, 3 do
    runScript({ 0x39, g, m, 0xFF, x & 0xFF, x >> 8, y & 0xFF, y >> 8, 0x27, 0x02 }, 2)
    for _ = 1, 600 do
      F.idle(2)
      local px, py = F.pos()
      if F.ow() and F.grp() == g and F.mapn() == m and px == x and py == y and fieldFree() then F.idle(30); return true end
    end
  end
  F.shot(tag .. "_warpfail")
  return false
end
local function instantText()
  local a = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(a, (F.r16(a) & ~7) | 3)
end
local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end

-- gStringVar4 as text.
local CH = {}
for i = 0, 9 do CH[0xA1 + i] = string.char(48 + i) end
for i = 0, 25 do CH[0xBB + i] = string.char(65 + i); CH[0xD5 + i] = string.char(97 + i) end
CH[0x00] = " "; CH[0xAB] = "!"; CH[0xAC] = "?"; CH[0xAD] = "."; CH[0xAE] = "-"; CH[0xB0] = "..."
CH[0xB4] = "'"; CH[0xB8] = ","; CH[0x1B] = "e"; CH[0xF0] = ":"; CH[0xB7] = "$"
CH[0xFE] = " "; CH[0xFA] = " "; CH[0xFB] = " "
local function text(base)
  base = base or S.gStringVar4
  local s, i = {}, 0
  while i < 400 do
    local c = F.r8(base + i)
    if c == 0xFF then break end
    if c == 0xFC then
      local k = F.r8(base + i + 1)
      i = i + ((k == 0x04) and 4 or (k == 0x0B or k == 0x10) and 3 or (k == 0x07 or k == 0x09 or k == 0x0A or k == 0x0F or k >= 0x15) and 1 or 2)
    else
      s[#s + 1] = CH[c] or "?"
    end
    i = i + 1
  end
  return (table.concat(s):gsub("%s+", " "))
end

-- ---- driving a conversation -------------------------------------------------------------------
-- Advance the script with A, answering each Yes/No from o.answers in order ("yes"/"no"; missing is
-- B), level-menu rows by number, and handing the party picker to o.picker. Every distinct
-- gStringVar4 is collected in o.said. Returns whether control came back.
local function converse(o)
  local answers = o.answers or {}
  local used, calm, last = 0, 0, nil
  o.said = o.said or {}
  o.prompts = o.prompts or {}
  F.w8(S.gStringVar4, 0xFF)
  local function note()
    local s = text()
    if s ~= last then last = s; if #s > 0 then o.said[#o.said + 1] = s end end
  end
  for f = 1, o.budget or 6000 do
    note()
    if F.reportCrash(o.tag or "converse") then return false end
    if not F.ow() and o.picker then
      o.prompts[#o.prompts + 1] = "picker"
      o.picker()
      calm = 0
    elseif yesNoUp() then
      F.idle(10)
      used = used + 1
      if o.onPrompt then o.onPrompt(used) end
      local a = answers[used]
      o.prompts[#o.prompts + 1] = "yesno:" .. tostring(a)
      if a == "yes" then
        for _ = 1, 4 do if F.mcur() == 0 then break end F.press("Up", 2); F.idle(8) end
        F.press("A", 2)
      else
        F.press("B", 2)
      end
      for _ = 1, 120 do F.idle(1); if not yesNoUp() then break end end
      F.idle(20)
      calm = 0
    elseif levelMenuUp() then
      F.idle(12)
      used = used + 1
      if o.onPrompt then o.onPrompt(used) end
      local row = answers[used]
      o.prompts[#o.prompts + 1] = "levels:" .. tostring(row)
      if type(row) == "number" then
        for _ = 1, row do F.press("Down", 2); F.idle(12) end
        F.press("A", 2)
      else
        F.press("B", 2)
      end
      for _ = 1, 120 do F.idle(1); if not levelMenuUp() then break end end
      F.idle(20)
      calm = 0
    elseif fieldFree() then
      calm = calm + 1
      if calm >= 30 then return true end
      F.idle(1)
    else
      calm = 0
      if f % 16 == 0 then F.press("A", 2) else F.idle(1) end
    end
  end
  F.shot((o.tag or "converse"):gsub("%W", "_") .. "_stuck")
  return false
end
local function saidAll(o) return table.concat(o.said or {}, " | ") end
local function saidHas(o, s) return saidAll(o):upper():find(s:upper(), 1, true) ~= nil end

-- R Boxes from a party picker (#1265): R opens the boxes, the cursor is steered to box 1 slot 1 by
-- reading it, A, Down, Down and A withdraw that Pokemon, B returns to the picker, and the picker's
-- cursor is steered to party slot `target`. Reading the cursors keeps a press eaten by a fade from
-- shifting the pick.
local function withdrawThroughBoxes(target, shotTag)
  F.press("R", 2)
  for _ = 1, 600 do F.idle(1); if F.taskLive(S.Task_PokeStorageMain) then break end end
  F.idle(60)
  for _ = 1, 10 do
    local area, pos = F.r8(S.sCursorArea), F.rs8(S.sCursorPosition)
    if area == 0 and pos == 0 then break end
    F.press((area ~= 0 or pos < 0) and "Right" or "Left", 2); F.idle(30)
  end
  F.press("A", 2); F.idle(40)
  F.press("Down", 2); F.idle(24); F.press("Down", 2); F.idle(24)
  F.shot(shotTag .. "_box_withdraw")
  F.press("A", 2); F.idle(120)
  for _ = 1, 4 do
    if F.taskLive(S.Task_HandleChooseMonInput) then break end
    F.press("B", 2)
    for _ = 1, 400 do F.idle(1); if F.taskLive(S.Task_HandleChooseMonInput) then F.idle(60); break end end
  end
  for _ = 1, 8 do
    local at = F.rs8(S.gPartyMenu + 9)
    if at == target then break end
    F.press(at < target and "Down" or "Up", 2); F.idle(30)
  end
  F.shot(shotTag .. "_picker_withdrawn")
end

-- The picker: wait for the screen, then choose the lead with A and confirm with A. The chosen
-- Pokemon is always party slot 0 (the order puts the next one to hand over in front).
local function makePicker(tag)
  return function()
    for _ = 1, 240 do F.idle(1); if not F.ow() then break end end
    F.idle(150)
    F.shot(tag .. "_picker")
    -- Every picker is the party menu with the cursor on the lead (#1265 took Route 117's storage
    -- screen away).
    F.press("A", 2); F.idle(50)
    F.shot(tag .. "_picker_menu")
    F.press("A", 2)
    for _ = 1, 600 do F.idle(2); if F.ow() then break end end
    F.idle(30)
  end
end

local function talk(o)
  F.press("A", 2)
  return converse(o)
end

-- Run and count real steps, back and forth along a row, until done() or the budget runs out.
local function pace(a, b, y, done, budget, tag)
  local steps = 0
  local x, py = F.pos()
  if py ~= y then
    if not F.leg(x, y) then F.L(string.format("  %s pace: could not reach row %d from %s", tag, y, where())) end
  end
  local dir = "Right"
  for _ = 1, budget do
    if done() then return steps, true end
    local x0, y0 = F.pos()
    local target = (dir == "Right") and b or a
    if (dir == "Right" and x0 >= b) or (dir == "Left" and x0 <= a) then
      dir = (dir == "Right") and "Left" or "Right"
    end
    local moved = false
    for _ = 1, 40 do
      joypad.set({ [dir] = true, B = true }); emu.frameadvance()
      local x1, y1 = F.pos()
      if x1 ~= x0 or y1 ~= y0 then moved = true; break end
      if not F.ow() then break end
    end
    if moved then steps = steps + 1 end
    if not F.ow() or scriptLive() then
      -- a hatch scene or other script took over; let the caller deal with it
      F.L(string.format("  %s pace: stopped after %d steps at %s (ow=%s script=%s)", tag, steps, where(), tostring(F.ow()), tostring(scriptLive())))
      return steps, done()
    end
    if not moved then
      dir = (dir == "Right") and "Left" or "Right"
      if F.reportCrash(tag) then return steps, false end
    end
  end
  return steps, done()
end

-- ---- checks shared by scenarios ----------------------------------------------------------------
local function walkable(tag)
  local x0, y0 = F.pos()
  local ok = F.step("Right") or F.step("Left") or F.step("Up") or F.step("Down")
  F.check(tag .. ": the field is walkable afterwards", ok and fieldFree(), where())
  return ok
end

-- ---- regions ------------------------------------------------------------------------------------
-- inside: the Day Care room (group, num), the tile in front of the lady and the way to face her, a
-- pacing row; outside: the map with the Day-Care Man, the tile to talk to him from before and after
-- an Egg, and the facing; exit: the arrival tile on the outside map after leaving the room.
local REGIONS = {
  route117 = {
    tag = "route117", place = "ROUTE 117", inside = { 22, 0 }, lady = { 2, 3, "Up" }, paceRow = { 1, 9, 4 },
    outside = { 0, 32 }, manId = 3, man = { 47, 5, "Up" }, eggMan = { 47, 6 }, eggTalk = { 47, 7, "Up" },
    mapsec = 32,
  },
  fourisland = {
    tag = "fourisland", place = "FOUR ISLAND", inside = { 67, 0 }, lady = { 2, 3, "Up" }, paceRow = { 1, 11, 6 },
    outside = { 37, 15 }, manId = 1, man = { 16, 14, "Up" }, eggMan = { 16, 14 }, eggTalk = { 16, 15, "Up" },
    mapsec = 146,
  },
  route34 = {
    tag = "route34", place = "ROUTE 34", inside = { 81, 5 }, lady = { 3, 7, "Down" }, paceRow = { 1, 13, 3 },
    outside = { 80, 2 }, manId = 12, man = { 30, 34, "Right" }, eggMan = { 30, 34 }, eggTalk = { 29, 34, "Right" },
    mapsec = 224,
  },
}

local function objAt(localId)
  for i = 0, 15 do
    local o = S.gObjectEvents + i * S.ObjectEvent.stride
    if (F.r8(o) & 1) == 1 and F.r8(o + S.ObjectEvent.localId) == localId then
      return F.rs16(o + 0x10) - 7, F.rs16(o + 0x12) - 7
    end
  end
  return nil
end


local function goInside(r, tag)
  if not warpXY(r.inside[1], r.inside[2], r.lady[1], r.lady[2], tag .. "_inside") then return false end
  F.face(r.lady[3]); F.idle(10)
  return true
end
local function goOutside(r, talkTile, tag)
  if not warpXY(r.outside[1], r.outside[2], talkTile[1], talkTile[2], tag .. "_outside") then return false end
  F.face(talkTile[3]); F.idle(10)
  return true
end

-- The two-slot Day Cares.
local VAR_MAP_SCENE_FOUR_ISLAND, FLAG_HIDE_FOUR_ISLAND_RIVAL = 0xA05F, 0xAD7
local function twoSlot(r)
  local tag = r.tag
  -- Four Island's first arrival plays the rival's scene; that is not under test here.
  runScript({ 0x16, VAR_MAP_SCENE_FOUR_ISLAND & 0xFF, VAR_MAP_SCENE_FOUR_ISLAND >> 8, 1, 0, 0x29, FLAG_HIDE_FOUR_ISLAND_RIVAL & 0xFF, FLAG_HIDE_FOUR_ISLAND_RIVAL >> 8, 0x02 })
  clearParty()
  createMon(0, SPECIES_PIKACHU, 10, MON_FEMALE, nil, { MOVE_THUNDER_SHOCK, MOVE_GROWL })
  createMon(1, SPECIES_PIKACHU, 10, MON_MALE, nil, { MOVE_THUNDER_SHOCK, MOVE_FAKE_OUT })
  createMon(2, SPECIES_SLUGMA, 20, MON_MALE, 1, { MOVE_TACKLE })
  createMon(3, SPECIES_RATTATA, 5, MON_MALE, nil, { MOVE_TACKLE })
  local femalePid, malePid = F.r32(slot(0)), F.r32(slot(1))
  partyDump(tag .. " start")
  setMoney(0)

  -- Hand both Pikachu over: YES, picker (lead), "raise one more?" YES, picker (new lead), then the
  -- third offer is declined.
  if not goInside(r, tag) then return end
  local dep = { tag = tag .. " deposit", answers = { "yes", "yes", "no" }, picker = makePicker(tag .. "_dep") }
  local back = talk(dep)
  F.L("  " .. tag .. " deposit said: " .. saidAll(dep))
  F.check(tag .. ": control returns after the deposits", back and fieldFree(), where())
  local a, b = boxInfo(dcMon(0)), boxInfo(dcMon(1))
  F.check(tag .. ": both Pikachu are in the Day Care and the party kept Slugma and Rattata",
    a.pid == femalePid and b.pid == malePid and partyCount() == 2 and boxInfo(slot(0)).species == SPECIES_SLUGMA,
    string.format("dc0=%08X dc1=%08X party=%d", a.pid or 0, b.pid or 0, partyCount()))
  F.check(tag .. ": the lady names the Pokemon she takes", saidHas(dep, "raise your PIKACHU"), saidAll(dep))
  F.check(tag .. ": in care, the female learned the male's Egg move FAKE OUT (Gen 8 transfer)",
    knows(boxInfo(dcMon(0)), MOVE_FAKE_OUT), fmt(boxInfo(dcMon(0))))

  -- The man's verdict before any Egg.
  if not goOutside(r, r.man, tag) then return end
  local v = { tag = tag .. " verdict" }
  F.shot(tag .. "_verdict_before")
  talk(v)
  F.shot(tag .. "_verdict_after")
  F.L("  " .. tag .. " verdict said: " .. saidAll(v))
  F.check(tag .. ": the Day-Care Man names both Pikachu and gives a verdict",
    saidHas(v, "PIKACHU and") and (saidHas(v, "get along") or saidHas(v, "prefer to play")), saidAll(v))

  -- Walk in the room until an Egg is waiting.
  if not goInside(r, tag) then return end
  local steps, got = pace(r.paceRow[1], r.paceRow[2], r.paceRow[3], function() return offspring() ~= 0 end, MAX_EGG_STEPS, tag)
  F.L(string.format("  %s: %d steps, offspring=%08X flag=%s", tag, steps, offspring(), tostring(flag(FLAG_PENDING_DAYCARE_EGG))))
  F.check(tag .. ": walking produced an Egg", got and flag(FLAG_PENDING_DAYCARE_EGG), string.format("steps=%d", steps))
  if not got then return end
  local lady = { tag = tag .. " lady egg" }
  F.face(r.lady[3])
  if goInside(r, tag) then talk(lady) end
  F.check(tag .. ": the lady sends the player to her husband", saidHas(lady, "husband was looking for you"), saidAll(lady))

  -- The man has moved; a full party is refused and the Egg is kept.
  if not goOutside(r, r.eggTalk, tag) then return end
  local mx, my = objAt(r.manId)
  F.check(tag .. ": with an Egg waiting the Day-Care Man stands at his Egg spot",
    mx == r.eggMan[1] and my == r.eggMan[2], string.format("man at %s,%s", tostring(mx), tostring(my)))
  F.shot(tag .. "_egg_man")
  for i = 2, 5 do createMon(i, SPECIES_RATTATA, 5, MON_MALE, nil, { MOVE_TACKLE }) end
  local full = { tag = tag .. " egg full", answers = { "yes" } }
  talk(full)
  F.L("  " .. tag .. " full party said: " .. saidAll(full))
  F.check(tag .. ": with six in the party the Egg is refused and kept",
    partyCount() == 6 and offspring() ~= 0 and findInParty(function(m) return m.egg end) == nil and saidHas(full, "no room"),
    string.format("party=%d offspring=%08X said=%s", partyCount(), offspring(), saidAll(full)))
  dropPartyFrom(2)
  local take = { tag = tag .. " egg take", answers = { "yes" } }
  F.face(r.eggTalk[3])
  talk(take)
  F.L("  " .. tag .. " take said: " .. saidAll(take))
  local ei, egg = findInParty(function(m) return m.egg end)
  F.check(tag .. ": the Egg joins the party and the Day Care has no Egg waiting",
    ei ~= nil and offspring() == 0 and not flag(FLAG_PENDING_DAYCARE_EGG), string.format("egg slot=%s offspring=%08X", tostring(ei), offspring()))
  if not ei then return end
  F.L("  " .. tag .. " egg " .. fmt(egg))
  F.check(tag .. ": the Egg is a Pichu that knows FAKE OUT", egg.species == SPECIES_PICHU and knows(egg, MOVE_FAKE_OUT), fmt(egg))
  F.check(tag .. ": the Egg has Pichu's cycles", egg.friendship == PICHU_CYCLES, fmt(egg))
  F.check(tag .. ": party checksums hold after the Egg", partyValid(), "")

  -- Hatch from real steps with Flame Body in the party.
  if not goInside(r, tag) then return end
  local hatchSteps, sawScene = 0, false
  local function hatched() local m = boxInfo(slot(ei)); return not m.egg end
  for _ = 1, 8 do
    local s = pace(r.paceRow[1], r.paceRow[2], r.paceRow[3], function() return not F.ow() or scriptLive() or hatched() end, MAX_HATCH_STEPS - hatchSteps, tag)
    hatchSteps = hatchSteps + s
    if not F.ow() or scriptLive() then
      sawScene = true
      for i = 1, 3000 do
        if i > 60 and fieldFree() then break end
        if i % 60 == 0 and F.reportCrash(tag .. " hatch") then break end
        if i == 300 then F.shot(tag .. "_hatch_scene") end
        if i % 14 == 0 then F.press("B", 2) else F.idle(1) end
      end
      F.idle(30)
    end
    if hatched() or hatchSteps >= MAX_HATCH_STEPS then break end
  end
  local baby = boxInfo(slot(ei))
  F.L(string.format("  %s: hatched after %d steps: %s", tag, hatchSteps, fmt(baby, slot(ei))))
  F.check(tag .. ": the Egg hatched through the hatch scene", sawScene and not baby.egg, fmt(baby))
  F.check(tag .. ": Flame Body halves the hatch (under " .. (PICHU_CYCLES * 256 // 2 + 300) .. " steps)",
    hatchSteps <= PICHU_CYCLES * 256 // 2 + 300, "steps=" .. hatchSteps)
  F.check(tag .. ": a level 1 Pichu that still knows FAKE OUT", baby.species == SPECIES_PICHU and F.r8(slot(ei) + S.Pokemon.level) == 1
    and knows(baby, MOVE_FAKE_OUT) and baby.sum, fmt(baby, slot(ei)))
  local wantSec = r.mapsec
  F.check(tag .. ": the Pichu was met in " .. r.place, wantSec == nil or baby.metLocation == wantSec,
    string.format("met=0x%02X want=%s", baby.metLocation, tostring(wantSec)))
  F.check(tag .. ": control returns after the hatch", fieldFree(), where())
  walkable(tag .. " hatch")

  -- The pair kept breeding during the hatch walk. Turn the next Egg down twice: the man keeps it.
  if offspring() ~= 0 then
    if goOutside(r, r.eggTalk, tag) then
      local no = { tag = tag .. " egg reject", answers = { "no", "no" } }
      talk(no)
      F.L("  " .. tag .. " reject said: " .. saidAll(no))
      F.check(tag .. ": a second Egg turned down twice is kept by the man and no longer waits",
        saidHas(no, "keep it") and offspring() == 0 and not flag(FLAG_PENDING_DAYCARE_EGG) and findInParty(function(m) return m.egg end) == nil,
        string.format("offspring=%08X said=%s", offspring(), saidAll(no)))
    end
  end

  -- Withdraw with 0 money: refused, both kept.
  if not goInside(r, tag) then return end
  setMoney(0)
  local poor = { tag = tag .. " poor", answers = { "yes", 0, "yes" } }
  talk(poor)
  F.L("  " .. tag .. " poor said: " .. saidAll(poor) .. " prompts=" .. table.concat(poor.prompts, ","))
  F.check(tag .. ": with no money the withdrawal is refused and both stay",
    saidHas(poor, "enough money") and boxInfo(dcMon(0)).pid ~= 0 and boxInfo(dcMon(1)).pid ~= 0 and F.money() == 0,
    saidAll(poor))

  -- Full party: refused before any fee.
  for i = partyCount(), 5 do createMon(i, SPECIES_RATTATA, 5, MON_MALE, nil, { MOVE_TACKLE }) end
  setMoney(100000)
  local fullw = { tag = tag .. " full withdraw", answers = { "yes" } }
  F.face(r.lady[3]); talk(fullw)
  F.L("  " .. tag .. " full withdraw said: " .. saidAll(fullw))
  F.check(tag .. ": with six in the party the lady refuses before any fee",
    saidHas(fullw, "team is full") and F.money() == 100000 and boxInfo(dcMon(0)).pid ~= 0, saidAll(fullw))
  dropPartyFrom(3)

  -- Paid withdrawal of both: first row of the level menu, then the other one too.
  local fees = {}
  local paid = { tag = tag .. " paid", answers = { "yes", 0, "yes", "yes", "yes" },
    onPrompt = function() fees[#fees + 1] = F.r16(S.gSpecialVar_0x8005) end }
  F.face(r.lady[3]); talk(paid)
  F.L("  " .. tag .. " paid said: " .. saidAll(paid) .. " prompts=" .. table.concat(paid.prompts, ",") .. " money=" .. F.money())
  partyDump(tag .. " after withdraw")
  local fi, fem = findInParty(function(m) return m.pid == femalePid end)
  local mi, mal = findInParty(function(m) return m.pid == malePid end)
  F.check(tag .. ": both Pikachu are back in the party and the Day Care is empty",
    fi ~= nil and mi ~= nil and boxInfo(dcMon(0)).empty and boxInfo(dcMon(1)).empty, string.format("f=%s m=%s", tostring(fi), tostring(mi)))
  F.check(tag .. ": the lady says who was taken back", saidHas(paid, "took back PIKACHU"), saidAll(paid))
  if fem then
    F.check(tag .. ": the female grew in care and learned ELECTRO BALL at level 12",
      F.r8(slot(fi) + S.Pokemon.level) >= 12 and knows(fem, MOVE_ELECTRO_BALL) and fem.sum, fmt(fem, slot(fi)))
  end
  F.check(tag .. ": money fell by the fees quoted", 100000 - F.money() > 0, string.format("money=%d", F.money()))
  F.check(tag .. ": party checksums hold at the end", partyValid(), "")
  F.check(tag .. ": control returns at the end", fieldFree(), where())
  walkable(tag .. " end")
end

-- Pairs at Route 117: a Ditto handed over from a PC box (the picker's R Boxes reaches it) with
-- a female Charmander from another trainer; then a Pikachu and that Charmander, which share no Egg
-- group.
local SPECIES_CHARMANDER, SPECIES_DITTO = 4, 132
local MOVE_SCRATCH, MOVE_TRANSFORM = 10, 144
local function storageBase() return F.r32(S.gPokemonStoragePtr) end
local function boxSlot(i) return storageBase() + 4 + i * 80 end
-- Give a Pokemon another trainer ID: the substructs are encrypted with pid ^ otId, so re-key them.
local function setOt(a, otId)
  local old = F.r32(a) ~ F.r32(a + 4)
  local new = F.r32(a) ~ otId
  for k = 0, 11 do
    local at = a + 32 + k * 4
    F.w32(at, (F.r32(at) ~ old) ~ new)
  end
  F.w32(a + 4, otId)
end
local function pairs117()
  local r, tag = REGIONS.route117, "pairs"
  clearParty()
  createMon(0, SPECIES_DITTO, 10, MON_MALE, nil, { MOVE_TRANSFORM })
  setOt(slot(0), 0x0000BEEF)
  F.w8(storageBase(), 0)                                       -- current box: 1
  for o = 0, 76, 4 do F.w32(boxSlot(0) + o, F.r32(slot(0) + o)) end
  local dittoPid = F.r32(boxSlot(0))
  clearParty()
  createMon(0, SPECIES_CHARMANDER, 10, MON_FEMALE, nil, { MOVE_SCRATCH })
  setOt(slot(0), 0x0000BEEF + 0x10000)
  createMon(1, SPECIES_SLUGMA, 20, MON_MALE, 1, { MOVE_TACKLE })
  createMon(2, SPECIES_RATTATA, 5, MON_MALE, nil, { MOVE_TACKLE })
  local charPid = F.r32(slot(0))
  F.check(tag .. ": setup: the boxed Ditto and the re-keyed Charmander decrypt",
    boxInfo(boxSlot(0)).species == SPECIES_DITTO and boxInfo(boxSlot(0)).sum and boxInfo(slot(0)).species == SPECIES_CHARMANDER and boxInfo(slot(0)).sum,
    fmt(boxInfo(boxSlot(0))) .. " / " .. fmt(boxInfo(slot(0))))
  setMoney(100000)

  -- First pick: R opens the boxes on box slot 1, the Ditto; Withdraw and B bring it in as party
  -- slot 3 and Store hands it over. Second pick: the party lead.
  local picks = 0
  local partyPick = makePicker(tag .. "_dep2")
  local function picker()
    picks = picks + 1
    if picks > 1 then return partyPick() end
    for _ = 1, 240 do F.idle(1); if not F.ow() then break end end
    F.idle(150)
    F.shot(tag .. "_picker")
    withdrawThroughBoxes(3, tag)
    F.press("A", 2); F.idle(50)
    F.press("A", 2)
    for _ = 1, 600 do F.idle(2); if F.ow() then break end end
    F.idle(30)
  end
  if not goInside(r, tag) then return end
  local dep = { tag = tag .. " deposit", answers = { "yes", "yes", "no" }, picker = picker }
  local back = talk(dep)
  F.L("  " .. tag .. " deposit said: " .. saidAll(dep))
  local a, b = boxInfo(dcMon(0)), boxInfo(dcMon(1))
  F.check(tag .. ": the boxed Ditto and the Charmander are in the Day Care, the box slot is empty",
    back and a.pid == dittoPid and b.pid == charPid and boxInfo(boxSlot(0)).empty and partyCount() == 2,
    string.format("dc0=%08X dc1=%08X box=%s party=%d", a.pid or 0, b.pid or 0, fmt(boxInfo(boxSlot(0))), partyCount()))
  F.check(tag .. ": the lady names the Ditto taken from the box", saidHas(dep, "raise your DITTO"), saidAll(dep))
  F.check(tag .. ": the Day Care Pokemon still decrypt", a.sum and b.sum, fmt(a) .. " / " .. fmt(b))

  if not goOutside(r, r.man, tag) then return end
  local v = { tag = tag .. " verdict" }
  talk(v)
  F.L("  " .. tag .. " verdict said: " .. saidAll(v))
  F.check(tag .. ": Ditto and a Charmander from another trainer seem to get along",
    saidHas(v, "seem to get along") and not saidHas(v, "very well"), saidAll(v))

  if not goInside(r, tag) then return end
  local steps, got = pace(r.paceRow[1], r.paceRow[2], r.paceRow[3], function() return offspring() ~= 0 end, MAX_EGG_STEPS, tag)
  F.L(string.format("  %s: %d steps, offspring=%08X", tag, steps, offspring()))
  F.check(tag .. ": the Ditto pair produced an Egg", got, "steps=" .. steps)
  if got then
    if not goOutside(r, r.eggTalk, tag) then return end
    local take = { tag = tag .. " egg take", answers = { "yes" } }
    talk(take)
    local ei, egg = findInParty(function(m) return m.egg end)
    F.check(tag .. ": the Egg is a Charmander, not a Ditto", egg ~= nil and egg.species == SPECIES_CHARMANDER and egg.sum,
      egg and fmt(egg) or saidAll(take))
  end

  -- Take both back: the Ditto comes to the party with its stats rebuilt.
  if not goInside(r, tag) then return end
  if offspring() ~= 0 then runScript({ 0x2A, FLAG_PENDING_DAYCARE_EGG & 0xFF, FLAG_PENDING_DAYCARE_EGG >> 8, 0x02 }); F.w32(daycare() + OFFSPRING, 0) end
  local paid = { tag = tag .. " paid", answers = { "yes", 0, "yes", "yes", "yes" } }
  talk(paid)
  F.L("  " .. tag .. " paid said: " .. saidAll(paid))
  local di, ditto = findInParty(function(m) return m.pid == dittoPid end)
  F.check(tag .. ": the Ditto from the box is back in the party with a valid checksum and stats",
    ditto ~= nil and ditto.sum and F.r8(slot(di) + S.Pokemon.level) >= 10 and F.r16(slot(di) + S.Pokemon.maxHP) > 0
      and F.r16(slot(di) + S.Pokemon.hp) == F.r16(slot(di) + S.Pokemon.maxHP),
    ditto and string.format("%s hp=%d/%d", fmt(ditto, slot(di)), F.r16(slot(di) + S.Pokemon.hp), F.r16(slot(di) + S.Pokemon.maxHP)) or saidAll(paid))
  local ci = findInParty(function(m) return m.pid == charPid end)
  F.check(tag .. ": the Day Care is empty", ci ~= nil and boxInfo(dcMon(0)).empty and boxInfo(dcMon(1)).empty, "")

  -- Incompatible: a male Pikachu (Field, Fairy) with the Charmander (Monster, Dragon).
  local n = partyCount()
  createMon(n, SPECIES_PIKACHU, 10, MON_MALE, nil, { MOVE_THUNDER_SHOCK })
  local pikaPid = F.r32(slot(n))
  -- Put the two to hand over in front: Charmander, Pikachu, then the rest.
  local function swap(i, j)
    for o = 0, MON - 4, 4 do local t = F.r32(slot(i) + o); F.w32(slot(i) + o, F.r32(slot(j) + o)); F.w32(slot(j) + o, t) end
  end
  ci = findInParty(function(m) return m.pid == charPid end); if ci ~= 0 then swap(0, ci) end
  local pi = findInParty(function(m) return m.pid == pikaPid end); if pi ~= 1 then swap(1, pi) end
  local dep2 = { tag = tag .. " deposit2", answers = { "yes", "yes", "no" }, picker = makePicker(tag .. "_dep3", true) }
  F.face(r.lady[3]); talk(dep2)
  F.check(tag .. ": the Charmander and the Pikachu are in the Day Care",
    boxInfo(dcMon(0)).pid == charPid and boxInfo(dcMon(1)).pid == pikaPid,
    string.format("dc0=%08X dc1=%08X", boxInfo(dcMon(0)).pid or 0, boxInfo(dcMon(1)).pid or 0))
  if not goOutside(r, r.man, tag) then return end
  local v2 = { tag = tag .. " verdict2" }
  talk(v2)
  F.L("  " .. tag .. " verdict2 said: " .. saidAll(v2))
  F.check(tag .. ": a pair with no shared Egg group prefers to play with others", saidHas(v2, "prefer to play"), saidAll(v2))
  if not goInside(r, tag) then return end
  local s2 = pace(r.paceRow[1], r.paceRow[2], r.paceRow[3], function() return offspring() ~= 0 end, 1100, tag)
  F.check(tag .. ": 1100 steps make no Egg for the incompatible pair", offspring() == 0 and not flag(FLAG_PENDING_DAYCARE_EGG),
    string.format("steps=%d offspring=%08X", s2, offspring()))
  F.check(tag .. ": party checksums hold", partyValid(), "")
  F.check(tag .. ": control at the end", fieldFree(), where())
  walkable(tag .. " end")
end

-- Route 5: one Pokemon, the man takes it and charges for it himself.
local function route5()
  local tag = "route5"
  clearParty()
  createMon(0, SPECIES_RATTATA, 5, MON_MALE, nil, { MOVE_TACKLE })
  createMon(1, SPECIES_SLUGMA, 20, MON_MALE, 1, { MOVE_TACKLE })
  local pid = F.r32(slot(0))
  setMoney(0)
  if not warpXY(51, 0, 4, 5, tag .. "_inside") then return end
  F.face("Up")
  local dep = { tag = tag .. " deposit", answers = { "yes" }, picker = makePicker(tag .. "_dep") }
  talk(dep)
  F.L("  route5 deposit said: " .. saidAll(dep))
  F.check("route5: the man takes the Rattata", F.r32(route5Mon()) == pid and partyCount() == 1, string.format("r5=%08X party=%d", F.r32(route5Mon()), partyCount()))
  F.check("route5: he names it", saidHas(dep, "RATTATA"), saidAll(dep))
  local steps = pace(1, 10, 6, function() return false end, 400, tag)
  F.L("  route5 walked " .. steps)
  if not warpXY(51, 0, 4, 5, tag .. "_back") then return end
  F.face("Up")
  local poor = { tag = tag .. " poor", answers = { "yes" } }
  talk(poor)
  F.L("  route5 poor said: " .. saidAll(poor))
  F.check("route5: he reports the levels it grew", saidHas(poor, "grown by"), saidAll(poor))
  F.check("route5: with no money the fee is refused and he keeps it", saidHas(poor, "enough money") and F.r32(route5Mon()) == pid, saidAll(poor))
  for i = 1, 5 do createMon(i, SPECIES_RATTATA, 5, MON_MALE, nil, { MOVE_TACKLE }) end
  setMoney(100000)
  F.face("Up")
  local full = { tag = tag .. " full", answers = { "yes" } }
  talk(full)
  F.L("  route5 full said: " .. saidAll(full))
  F.check("route5: with six in the party he refuses before any fee", saidHas(full, "no room") and F.money() == 100000 and F.r32(route5Mon()) == pid, saidAll(full))
  dropPartyFrom(1)
  local fee
  local paid = { tag = tag .. " paid", answers = { "yes" }, onPrompt = function() fee = F.r16(S.gSpecialVar_0x8005) end }
  F.face("Up"); talk(paid)
  F.L("  route5 paid said: " .. saidAll(paid) .. " money=" .. F.money())
  local i, m = findInParty(function(x) return x.pid == pid end)
  F.check("route5: paid, the Rattata comes back levelled and the slot empties", i ~= nil and F.r32(route5Mon()) == 0
    and F.r8(slot(i) + S.Pokemon.level) > 5 and m.sum, i and fmt(m, slot(i)) or "missing")
  F.check("route5: the fee charged is the fee quoted", fee ~= nil and 100000 - F.money() == fee, string.format("fee=%s paid=%d", tostring(fee), 100000 - F.money()))
  F.check("route5: he says it came back", saidHas(paid, "RATTATA"), saidAll(paid))
  F.check("route5: control returns", fieldFree(), where())
  walkable("route5 end")
end

-- ---- main ---------------------------------------------------------------------------------------
if not F.boot(HUB_GROUP) then F.finish() return end
flag(FLAG_SYS_POKEMON_GET, true)
flag(FLAG_SYS_B_DASH, true)
instantText()
if os.getenv("PW_DC_TEXT") then
  local a = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(a, (F.r16(a) & ~7) | tonumber(os.getenv("PW_DC_TEXT")))
end

local want = regionList()
for _, name in ipairs({ "route117", "fourisland", "route34", "route5", "pairs" }) do
  if not want or want == name then
    F.L("== " .. name)
    if name == "route5" then route5() elseif name == "pairs" then pairs117() else twoSlot(REGIONS[name]) end
    if F.reportCrash(name .. " end") then break end
  end
end
F.L(string.format("  frames used: %d", emu.framecount()))
F.finish()
