-- The Day Cares across the World Transit hub, at the wallet's edges and with two in use at once.
--
-- Route 117, Four Island and Route 34 share one Day Care in the save; Route 5's single slot is
-- separate. DayCareRegionsStress, DaycareFullWithdraw and MoneySinkEdges play each Day Care alone
-- inside its own region. This suite plays what they do not:
--
--   hub: a Rattata with four moves (three of them carrying PP Ups, all with spent PP) goes in at
--     Route 34 in Johto through the lady's party menu. The player leaves Johto with the Hub Pass and
--     crosses the hub gate to Hoenn, then walks real steps in the Route 117 Day Care until the Rattata
--     has grown from level 9 to 13 (BITE at 10 and LASER FOCUS at 13, both past four known moves).
--     With $999,999, a full party is refused with the money unchanged; with room, the lady must quote
--     and charge 100 plus 100 per level, the Rattata must come back at level 13 knowing QUICK ATTACK,
--     FOCUS ENERGY, BITE and LASER FOCUS, the two kept moves with their spent PP and their PP Ups,
--     the two new ones with full PP and none, and it must leave the Day Care empty.
--   two: a Pidgey at Route 5 and a Rattata at Four Island at once. Real steps in the Four Island Day
--     Care must count once for each. Four Island is paid with $0 (refused) and then the exact fee
--     (leaving $0); Route 5 with the exact fee. Each comes back with its Exp. plus the steps walked.
--
-- Every scenario checks the census (each Pokemon exactly once across the party, the PC and both Day
-- Cares), valid checksums, no crash screen, control back and a walkable field. Setup is debug-side
-- (party, PP and PP Ups, money, flags, warps onto a counter tile); every talk, answer, picker
-- choice, Hub Pass use, gate menu and step is real input.
--
-- `PW_DCX_ONLY=<hub|two>` runs one scenario.
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "DayCareAcrossRegions")

local HUB = { 100, 0 }
local MON = S.Pokemon.size
local SLOTS = 14 * 30
local KANTO, JOHTO, HOENN = 1, 2, 3
local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local SPECIES_PIDGEY, SPECIES_RATTATA, SPECIES_LAPRAS, SPECIES_SLUGMA = 16, 19, 131, 218
local MOVE_TACKLE, MOVE_TAIL_WHIP, MOVE_BITE, MOVE_QUICK_ATTACK, MOVE_FOCUS_ENERGY = 33, 39, 44, 98, 116
local MOVE_SURF, MOVE_GUST, MOVE_LASER_FOCUS = 57, 16, 636
local MON_MALE = 0x00
local ITEM_HUB_PASS = 893
local FLAG_SYS_B_DASH = 0x9A8
local DAYCARE_MON, DAYCARE_STEPS = 140, 136
local ONLY = os.getenv("PW_DCX_ONLY") or ""

local gates = {
  [JOHTO] = { attendant = 16, g = 84, m = 23 },  -- Goldenrod station
  [HOENN] = { attendant = 21, g = 9, m = 9 },    -- Slateport harbor
}

-- ---- RAM ----------------------------------------------------------------------------------------
local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function mapIs(g, m) return F.grp() == g and F.mapn() == m end
local function key32() return F.r32(F.sb2() + S.SaveBlock2.encryptionKey) end
local function setMoney(v) F.w32(F.sb1() + S.SaveBlock1.money, v ~ key32()) end
local function flag(id, value)
  local base, offset
  if id >= 0x6000 and id < 0x6400 then base = F.sb3() + S.SaveBlock3.johtoFlags; offset = id - 0x6000
  else base = F.sb1() + S.SaveBlock1.flags; offset = id end
  local a = base + offset // 8
  local bit = 1 << (offset % 8)
  F.w8(a, value and (F.r8(a) | bit) or (F.r8(a) & (~bit & 255)))
end
local function partyCount() return F.r8(S.gPartiesCount) end
local function slot(i) return S.gParties + i * MON end
local function dcMon(i) return F.sb1() + S.SaveBlock1.daycare + i * DAYCARE_MON end
local function route5Mon() return F.sb3() + S.SaveBlock3.route5DayCareMon end
local function steps(dc) return F.r32(dc + DAYCARE_STEPS) end
local function boxSlot(i) return F.r32(S.gPokemonStoragePtr) + 4 + i * 80 end
local function present(a) return (F.r8(a + 19) & 2) ~= 0 end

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
local function writeWord(a, idx, v)
  local key = F.r32(a) ~ F.r32(a + 4)
  local old = F.r32(a + 32 + idx * 4) ~ key
  F.w32(a + 32 + idx * 4, v ~ key)
  local d = (v & 0xFFFF) + (v >> 16) - (old & 0xFFFF) - (old >> 16)
  F.w16(a + 28, (F.r16(a + 28) + d) & 0xFFFF)
end
local function info(a)
  local w, o = words(a)
  local sum = 0
  for k = 0, 11 do sum = sum + (w[k] & 0xFFFF) + (w[k] >> 16) end
  local pp = w[o[1] + 2]
  return {
    pid = F.r32(a),
    species = w[o[0]] & 0x7FF,
    exp = w[o[0] + 1] & 0x1FFFFF,
    ppBonuses = w[o[0] + 2] & 0xFF,
    moves = { w[o[1]] & 0xFFFF, w[o[1]] >> 16, w[o[1] + 1] & 0xFFFF, w[o[1] + 1] >> 16 },
    pp = { pp & 0xFF, (pp >> 8) & 0xFF, (pp >> 16) & 0xFF, pp >> 24 },
    sum = (sum & 0xFFFF) == F.r16(a + 28),
  }
end
local function fmt(m, a)
  local lv = a and string.format(" lv=%d", F.r8(a + S.Pokemon.level)) or ""
  return string.format("sp=%d%s exp=%d mv=%d,%d,%d,%d pp=%d,%d,%d,%d ups=%02X sum=%s", m.species, lv, m.exp,
    m.moves[1], m.moves[2], m.moves[3], m.moves[4], m.pp[1], m.pp[2], m.pp[3], m.pp[4], m.ppBonuses, m.sum and "ok" or "BAD")
end
-- PP Ups and the current PP of a party Pokemon, written into its encrypted substructures.
local function setPp(i, ppBonuses, pps)
  local a = slot(i)
  local w, o = words(a)
  writeWord(a, o[0] + 2, (w[o[0] + 2] & ~0xFF) | ppBonuses)
  writeWord(a, o[1] + 2, pps[1] | (pps[2] << 8) | (pps[3] << 16) | (pps[4] << 24))
end
local function findInParty(pid)
  for i = 0, partyCount() - 1 do if F.r32(slot(i)) == pid then return i end end
  return nil
end

-- Every Pokemon by personality across the party, the PC and both Day Cares.
local function census()
  local seen = {}
  local function add(a) if present(a) then local p = F.r32(a); seen[p] = (seen[p] or 0) + 1 end end
  for i = 0, partyCount() - 1 do add(slot(i)) end
  for i = 0, SLOTS - 1 do add(boxSlot(i)) end
  add(dcMon(0)); add(dcMon(1)); add(route5Mon())
  return seen
end
local function onceEach(tag, pids)
  local c, bad = census(), ""
  for _, p in ipairs(pids) do if c[p] ~= 1 then bad = bad .. string.format(" %08X x%d", p, c[p] or 0) end end
  return F.check(tag .. ": each Pokemon exactly once across party, PC and Day Cares", bad == "", bad)
end

-- ---- scripts (setup only) -----------------------------------------------------------------------
local SCRIPT_BUF = S.gStringVar4 + 960
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end
local function runScript(bytes)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
  for _ = 1, 300 do F.idle(2); if F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN then break end end
  F.idle(6)
end
local function createMon(slotId, species, level, moves)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = slotId
  le16(b, species); le16(b, level)
  le32(b, (1 << 4) | (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
  le16(b, MON_MALE)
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

-- ---- field --------------------------------------------------------------------------------------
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
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_RUNNING
end
local function awaitControl(budget)
  for i = 1, budget or 600 do
    if hasControl() then return true end
    if i % 30 == 0 then F.press("B", 2) else F.idle(1) end
  end
  return hasControl()
end
local function drain()
  for _ = 1, 30 do
    F.press("B", 2); F.idle(16)
    if F.ensureFree() then return true end
  end
  return false
end
local function yesNoUp() return findTask(S.Task_HandleYesNoInput) ~= nil end
local function levelMenuUp() return findTask(S.Task_HandleDaycareLevelMenuInput) ~= nil end
local function warpXY(g, m, x, y, tag)
  for _ = 1, 3 do
    runScript({ 0x39, g, m, 0xFF, x & 0xFF, x >> 8, y & 0xFF, y >> 8, 0x27, 0x02 })
    for _ = 1, 600 do
      F.idle(2)
      local px, py = F.pos()
      if F.ow() and mapIs(g, m) and px == x and py == y and fieldFree() then F.idle(30); return true end
    end
  end
  F.shot(tag .. "_warpfail")
  return false
end
local function walkable(tag)
  local ok = F.step("Right") or F.step("Left") or F.step("Up") or F.step("Down")
  F.check(tag .. ": the field is walkable afterwards", ok and fieldFree(), where())
end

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

-- Advance a conversation with A, answering each Yes/No from o.answers in order ("yes"/"no"; a
-- missing answer is B), and handing the party picker to o.picker. Every distinct gStringVar4 is
-- collected in o.said. o.onPrompt(n) runs as the n-th prompt comes up. Returns whether control came
-- back.
local function converse(o)
  local answers = o.answers or {}
  local used, calm, last = 0, 0, nil
  o.said = {}
  F.w8(S.gStringVar4, 0xFF)
  local function note()
    local s = text()
    if s ~= last then last = s; if #s > 0 then o.said[#o.said + 1] = s end end
  end
  F.press("A", 2)
  for f = 1, o.budget or 6000 do
    note()
    if F.reportCrash(o.tag) then return false end
    if not F.ow() and o.picker then
      o.picker()
      calm = 0
    elseif yesNoUp() or levelMenuUp() then
      F.idle(10)
      used = used + 1
      if o.onPrompt then o.onPrompt(used) end
      local a = answers[used]
      if a == "yes" then
        for _ = 1, 4 do if F.mcur() == 0 then break end F.press("Up", 2); F.idle(8) end
        F.press("A", 2)
      else
        F.press("B", 2)
      end
      for _ = 1, 120 do F.idle(1); if not yesNoUp() and not levelMenuUp() then break end end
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
  F.shot(o.tag:gsub("%W", "_") .. "_stuck")
  return false
end
local function saidAll(o) return table.concat(o.said or {}, " | ") end
local function saidHas(o, s) return saidAll(o):upper():find(s:upper(), 1, true) ~= nil end
-- The party menu picker: the lead is chosen (the party is ordered so the lead goes in).
local function picker(tag)
  return function()
    for _ = 1, 240 do F.idle(1); if not F.ow() then break end end
    F.idle(150)
    F.shot(tag .. "_picker")
    F.press("A", 2); F.idle(50)
    F.press("A", 2)
    for _ = 1, 600 do F.idle(2); if F.ow() then break end end
    F.idle(30)
  end
end

-- Walk to row y, then run back and forth along it between x = a and x = b, counting every real
-- step (the walk to the row too), until done() says stop or the budget runs out. Returns the steps.
local function pace(a, b, y, done, budget, tag)
  local n = 0
  for _ = 1, 8 do
    local _, py = F.pos()
    if py == y then break end
    if F.step(py < y and "Down" or "Up") then n = n + 1 end
  end
  if select(2, F.pos()) ~= y then F.L(string.format("  %s pace: could not reach row %d from %s", tag, y, where())) end
  local dir = "Right"
  for _ = 1, budget do
    if done() then return n end
    local x0, y0 = F.pos()
    if (dir == "Right" and x0 >= b) or (dir == "Left" and x0 <= a) then dir = (dir == "Right") and "Left" or "Right" end
    local moved = false
    for _ = 1, 40 do
      joypad.set({ [dir] = true, B = true }); emu.frameadvance()
      local x1, y1 = F.pos()
      if x1 ~= x0 or y1 ~= y0 then moved = true; break end
    end
    if moved then n = n + 1 else dir = (dir == "Right") and "Left" or "Right" end
    if not F.ow() or scriptLive() then
      F.L(string.format("  %s pace: interrupted after %d steps at %s", tag, n, where()))
      return n
    end
  end
  joypad.set({})
  return n
end
local function settle()
  joypad.set({})
  for _ = 1, 60 do F.idle(1); if fieldFree() then break end end
  F.idle(20)
end

-- ---- the hub gate and the Hub Pass --------------------------------------------------------------
local function scriptMenuActive()
  for i = 0, S.Task.count - 1 do
    local a = S.gTasks + i * S.Task.stride
    local fn = F.r32(a + S.Task.func) & 0xFFFFFFFE
    if F.r8(a + S.Task.isActive) ~= 0 and (fn == S.Task_HandleYesNoInput or fn == S.Task_HandleMultichoiceInput
       or fn == S.Task_CallYesOrNoCallback) then return true end
  end
  return false
end
local function menu(want, tag)
  for _ = 1, 65 do
    if F.reportCrash(tag) then return false end
    if scriptMenuActive() then
      F.idle(12)
      for _ = 1, 10 do
        local c = F.mcur()
        if c == want then
          for _ = 1, 4 do
            F.press("A", 2)
            for _ = 1, 30 do
              if not scriptMenuActive() then F.idle(30); return true end
              F.idle(1)
            end
          end
          return false
        end
        F.press(c > want and "Up" or "Down", 2); F.idle(12)
      end
      return false
    end
    F.press("A", 2); F.idle(25)
  end
  F.shot(tag .. "_nomenu")
  return false
end
local function awaitMap(g, m, tag)
  for _ = 1, 220 do
    if mapIs(g, m) then F.idle(100); return true end
    if F.reportCrash(tag) then return false end
    F.press("A", 2); F.idle(14)
  end
  F.shot(tag .. "_failed")
  return false
end
-- Cross a hub gate keeping the party.
local function cross(r, tag)
  local x = gates[r].attendant
  drain()
  if not F.route({ { 16, 4 }, { x, 4 }, { x, 3 } }, tag .. "_walk") then return false end
  F.face("Up"); F.press("A", 3); F.idle(60)
  if not menu(1, tag .. "_team") then return false end
  if not menu(1, tag .. "_arrival") then return false end
  if not menu(0, tag .. "_confirm") then return false end
  return awaitMap(gates[r].g, gates[r].m, tag) and awaitControl(600)
end
local function passToHub(tag)
  for attempt = 1, 3 do
    drain()
    F.w16(F.sb1() + S.SaveBlock1.registeredItem, ITEM_HUB_PASS)
    F.press("Select", 2); F.idle(90)
    if menu(0, tag .. "_confirm" .. attempt) then return awaitMap(HUB[1], HUB[2], tag) and awaitControl(600) end
  end
  return false
end
local function region() return F.r8(F.sb2() + S.SaveBlock2.currentRegion) end

-- ---- scenarios ----------------------------------------------------------------------------------
local CASES = {}
local function case(tag, fn) CASES[#CASES + 1] = { tag = tag, fn = fn } end

-- Rattata (Medium Fast): level 9 is 729 Exp., 13 is 2197, 14 is 2744. BITE at 10, LASER FOCUS at 13.
local EXP_13, EXP_14 = 2197, 2744

case("hub", function(tag)
  clearParty()
  createMon(0, SPECIES_RATTATA, 9, { MOVE_TACKLE, MOVE_TAIL_WHIP, MOVE_QUICK_ATTACK, MOVE_FOCUS_ENERGY })
  createMon(1, SPECIES_LAPRAS, 50, { MOVE_SURF })
  createMon(2, SPECIES_SLUGMA, 20, { MOVE_TACKLE })
  -- PP Ups 1, 2 and 3 on moves two to four; every move's PP partly spent.
  setPp(0, (1 << 2) | (2 << 4) | (3 << 6), { 10, 11, 12, 13 })
  local rattata, lapras, slugma = F.r32(slot(0)), F.r32(slot(1)), F.r32(slot(2))
  local before = info(slot(0))
  F.L("  " .. tag .. ": deposit " .. fmt(before, slot(0)))
  if not F.check(tag .. ": the Rattata is set up", before.species == SPECIES_RATTATA and before.sum and before.ppBonuses == 0xE4, fmt(before)) then return end

  if not F.check(tag .. ": crossed the hub gate to Johto", cross(JOHTO, tag .. "_to_johto") and region() == JOHTO, where() .. " region=" .. region()) then return end
  if not F.check(tag .. ": reached the Route 34 Day Care lady", warpXY(81, 5, 3, 7, tag .. "_route34")) then return end
  F.face("Down")
  local dep = { tag = tag .. " deposit", answers = { "yes", "no" }, picker = picker(tag .. "_dep") }
  converse(dep)
  F.L("  " .. tag .. " deposit said: " .. saidAll(dep))
  F.check(tag .. ": the Route 34 lady takes the Rattata", F.r32(dcMon(0)) == rattata and partyCount() == 2 and fieldFree(),
    string.format("dc0=%08X party=%d", F.r32(dcMon(0)), partyCount()))
  onceEach(tag .. " deposit", { rattata, lapras, slugma })

  if not F.check(tag .. ": Hub Pass out of Johto", passToHub(tag .. "_depart"), where()) then return end
  if not F.check(tag .. ": crossed the hub gate to Hoenn", cross(HOENN, tag .. "_to_hoenn") and region() == HOENN, where() .. " region=" .. region()) then return end
  F.check(tag .. ": the Rattata is still in the Day Care after the trip", F.r32(dcMon(0)) == rattata and info(dcMon(0)).sum,
    string.format("dc0=%08X", F.r32(dcMon(0))))
  onceEach(tag .. " trip", { rattata, lapras, slugma })

  -- Walk in the Route 117 Day Care until the Rattata would be level 13 and not yet 14.
  if not F.check(tag .. ": reached the Route 117 Day Care", warpXY(22, 0, 2, 3, tag .. "_route117")) then return end
  local need = EXP_13 - info(dcMon(0)).exp
  local walked = pace(1, 9, 4, function() return steps(dcMon(0)) >= need end, 3000, tag)
  settle()
  local s = steps(dcMon(0))
  F.L(string.format("  %s: walked %d, Day Care steps %d (need %d)", tag, walked, s, need))
  F.check(tag .. ": the Day Care counted every step", s >= need and info(dcMon(0)).exp + s < EXP_14, string.format("steps=%d", s))

  -- $999,999 and a full party: refused, no money taken.
  if not warpXY(22, 0, 2, 3, tag .. "_lady") then return end
  F.face("Up")
  for i = 2, 5 do createMon(i, SPECIES_SLUGMA, 5, { MOVE_TACKLE }) end
  setMoney(999999)
  local full = { tag = tag .. " full", answers = { "no", "yes" } }
  converse(full)
  F.L("  " .. tag .. " full said: " .. saidAll(full))
  F.check(tag .. ": with six in the party she refuses and takes no money",
    F.money() == 999999 and F.r32(dcMon(0)) == rattata and partyCount() == 6 and fieldFree(), saidAll(full) .. " money=" .. F.money())
  dropPartyFrom(2)

  -- $999,999 with room: the quoted fee is charged and the Rattata comes back at 13.
  local fee
  local paid = { tag = tag .. " paid", answers = { "no", "yes", "yes" },
    onPrompt = function(n) if n == 3 then fee = F.r16(S.gSpecialVar_0x8005) end end }
  F.face("Up")
  converse(paid)
  F.L("  " .. tag .. " paid said: " .. saidAll(paid) .. " money=" .. F.money())
  F.check(tag .. ": the fee is 100 plus 100 for each of four levels", fee == 500 and saidHas(paid, "$500"), tostring(fee) .. " | " .. saidAll(paid))
  F.check(tag .. ": the fee comes off $999,999", F.money() == 999999 - (fee or 0), "money=" .. F.money())
  local i = findInParty(rattata)
  local m = i and info(slot(i))
  F.L("  " .. tag .. ": withdrawn " .. (m and fmt(m, slot(i)) or "missing"))
  F.check(tag .. ": the Rattata is back in the party and the Day Care is empty", i ~= nil and not present(dcMon(0)) and not present(dcMon(1)),
    string.format("party=%d dc0=%08X", partyCount(), F.r32(dcMon(0))))
  if m then
    F.check(tag .. ": it is level 13 with a valid checksum", F.r8(slot(i) + S.Pokemon.level) == 13 and m.sum, fmt(m, slot(i)))
    F.check(tag .. ": BITE and LASER FOCUS pushed out TACKLE and TAIL WHIP, in order",
      m.moves[1] == MOVE_QUICK_ATTACK and m.moves[2] == MOVE_FOCUS_ENERGY and m.moves[3] == MOVE_BITE and m.moves[4] == MOVE_LASER_FOCUS, fmt(m))
    F.check(tag .. ": the kept moves keep their spent PP, the new ones have full PP", m.pp[1] == 12 and m.pp[2] == 13 and m.pp[3] == 25 and m.pp[4] == 30, fmt(m))
    F.check(tag .. ": the PP Ups moved with their moves (2 and 3, none on the new moves)", m.ppBonuses == 0x0E, fmt(m))
  end
  onceEach(tag .. " withdraw", { rattata, lapras, slugma })
  walkable(tag)
end)

local VAR_MAP_SCENE_FOUR_ISLAND, FLAG_HIDE_FOUR_ISLAND_RIVAL = 0xA05F, 0xAD7
case("two", function(tag)
  runScript({ 0x16, VAR_MAP_SCENE_FOUR_ISLAND & 0xFF, VAR_MAP_SCENE_FOUR_ISLAND >> 8, 1, 0,
    0x29, FLAG_HIDE_FOUR_ISLAND_RIVAL & 0xFF, FLAG_HIDE_FOUR_ISLAND_RIVAL >> 8, 0x02 })
  F.w8(F.sb2() + S.SaveBlock2.currentRegion, KANTO)
  F.w32(S.gCurrentRegion, KANTO)
  clearParty()
  createMon(0, SPECIES_PIDGEY, 5, { MOVE_GUST })
  createMon(1, SPECIES_RATTATA, 5, { MOVE_TACKLE })
  createMon(2, SPECIES_LAPRAS, 50, { MOVE_SURF })
  createMon(3, SPECIES_SLUGMA, 20, { MOVE_TACKLE })
  local pidgey, rattata, lapras, slugma = F.r32(slot(0)), F.r32(slot(1)), F.r32(slot(2)), F.r32(slot(3))
  local all = { pidgey, rattata, lapras, slugma }

  if not F.check(tag .. ": reached the Route 5 Day Care", warpXY(51, 0, 4, 5, tag .. "_route5")) then return end
  F.face("Up")
  local r5 = { tag = tag .. " route5 deposit", answers = { "yes" }, picker = picker(tag .. "_r5") }
  converse(r5)
  F.L("  " .. tag .. " route5 deposit said: " .. saidAll(r5))
  F.check(tag .. ": the Route 5 man takes the Pidgey", F.r32(route5Mon()) == pidgey and partyCount() == 3, string.format("r5=%08X party=%d", F.r32(route5Mon()), partyCount()))
  local pidgeyExp = info(route5Mon()).exp

  if not F.check(tag .. ": reached the Four Island Day Care", warpXY(67, 0, 2, 3, tag .. "_four")) then return end
  F.face("Up")
  local four = { tag = tag .. " four deposit", answers = { "yes", "no" }, picker = picker(tag .. "_four") }
  converse(four)
  F.L("  " .. tag .. " four deposit said: " .. saidAll(four))
  F.check(tag .. ": the Four Island lady takes the Rattata", F.r32(dcMon(0)) == rattata and partyCount() == 2, string.format("dc0=%08X party=%d", F.r32(dcMon(0)), partyCount()))
  local rattataExp = info(dcMon(0)).exp
  onceEach(tag .. " deposits", all)
  F.check(tag .. ": both Day Cares hold one Pokemon from zero steps", steps(route5Mon()) == 0 and steps(dcMon(0)) == 0,
    string.format("r5=%d dc=%d", steps(route5Mon()), steps(dcMon(0))))

  local walked = pace(1, 11, 6, function() return false end, 300, tag)
  settle()
  F.L(string.format("  %s: walked %d, Route 5 steps %d, Four Island steps %d", tag, walked, steps(route5Mon()), steps(dcMon(0))))
  F.check(tag .. ": every step counted once in each Day Care", walked > 250 and steps(route5Mon()) == walked and steps(dcMon(0)) == walked,
    string.format("walked=%d r5=%d dc=%d", walked, steps(route5Mon()), steps(dcMon(0))))

  -- Four Island: $0 is refused, the exact fee leaves $0.
  if not warpXY(67, 0, 2, 3, tag .. "_four_back") then return end
  F.face("Up")
  setMoney(0)
  local poor = { tag = tag .. " four poor", answers = { "no", "yes", "yes" } }
  converse(poor)
  F.L("  " .. tag .. " four poor said: " .. saidAll(poor))
  F.check(tag .. ": with $0 the Four Island fee is refused and the Rattata stays", saidHas(poor, "enough money")
    and F.r32(dcMon(0)) == rattata and F.money() == 0, saidAll(poor))
  local fee
  local paid = { tag = tag .. " four paid", answers = { "no", "yes", "yes" },
    onPrompt = function(n) if n == 3 then fee = F.r16(S.gSpecialVar_0x8005); setMoney(fee) end end }
  F.face("Up")
  converse(paid)
  F.L("  " .. tag .. " four paid said: " .. saidAll(paid) .. " fee=" .. tostring(fee) .. " money=" .. F.money())
  local i = findInParty(rattata)
  local m = i and info(slot(i))
  F.check(tag .. ": the exact fee leaves $0 and the Rattata comes back with its Exp. plus the steps",
    fee ~= nil and F.money() == 0 and m ~= nil and m.exp == rattataExp + walked and m.sum and not present(dcMon(0)),
    (m and fmt(m, slot(i)) or "missing") .. string.format(" want exp %d", rattataExp + walked))
  F.check(tag .. ": the Route 5 Pidgey kept its own count", F.r32(route5Mon()) == pidgey and steps(route5Mon()) == walked,
    string.format("r5=%08X steps=%d", F.r32(route5Mon()), steps(route5Mon())))

  -- Route 5: the exact fee.
  if not warpXY(51, 0, 4, 5, tag .. "_route5_back") then return end
  F.face("Up")
  -- The fee is only known once he quotes it, so the wallet is filled to it while the prompt is up.
  local fee5
  local r5paid = { tag = tag .. " route5 paid", answers = { "yes" },
    onPrompt = function() fee5 = F.r16(S.gSpecialVar_0x8005); setMoney(fee5) end }
  setMoney(0)
  converse(r5paid)
  F.L("  " .. tag .. " route5 paid said: " .. saidAll(r5paid) .. " fee=" .. tostring(fee5) .. " money=" .. F.money())
  local j = findInParty(pidgey)
  local p = j and info(slot(j))
  F.check(tag .. ": the Route 5 exact fee leaves $0 and the Pidgey comes back with its Exp. plus the steps",
    fee5 ~= nil and F.money() == 0 and p ~= nil and p.exp == pidgeyExp + walked and p.sum and not present(route5Mon()),
    (p and fmt(p, slot(j)) or "missing") .. string.format(" want exp %d", pidgeyExp + walked))
  onceEach(tag .. " withdrawals", all)
  walkable(tag)
end)

F.run(function()
  if not F.boot(HUB[1]) then F.check("boot to the hub", false); F.finish(); return end
  F.w16(F.sb2() + S.SaveBlock2.optionsU16, (F.r16(F.sb2() + S.SaveBlock2.optionsU16) & ~7) | 3)
  -- Openings and first badges in all three regions (as TravelSaveContinue), running shoes.
  for _, id in ipairs({ 0xDCF, 0x51, 0xA4B, 0x63F8, 0x94F, 0x95F, 0xA4D, 0x63FC, 0x63FD, 0x954, 0x948,
                        0xD40, 0xD45, 0x6088, 0x60EA, 0x957, 0x95C, 0xA4A, FLAG_SYS_B_DASH }) do flag(id, true) end
  F.w8(F.sb2() + S.SaveBlock2.introDoneBits, 7)
  drain()
  for _, c in ipairs(CASES) do
    if ONLY == "" or c.tag == ONLY then
      F.L("== " .. c.tag .. " ==")
      local ok, err = pcall(c.fn, c.tag)
      if not ok then F.check(c.tag .. ": ran without a Lua error", false, tostring(err)) end
      F.check(c.tag .. ": no crash screen", not F.crashScreen())
    end
  end
  F.L(string.format("  frames used: %d", emu.framecount()))
  F.finish()
end)
