-- A Pokemon chosen with the party menu's Follow keeps following through the game's own party flows.
--
-- The choice is a party slot plus an in-memory identity (src/event_object_movement.c), so every
-- flow that moves, removes or replaces a party member must leave the follow on the chosen Pokemon,
-- and a soft reset (which forgets the identity) must come back to it from the saved slot.
--
-- Party: Caterpie, Squad Squirtle, Spearow, an Egg, Pidgey, Abra; Spearow is chosen. In Kanto the
-- Abra behind it is traded for Mr. Mime (Route 2), the Squirtle ahead of it goes to the Route 5 Day
-- Care, the Egg beside it hatches, and a save is cut by a soft reset. The Johto recall then brings
-- back a reordered team; Randy's Kenya is switched ahead of Spearow and handed over on Route 31;
-- the Kanto recall brings back another team, the Squirtle comes out of the Day Care, and a save
-- and Continue closes the run. The follower object's species is checked after every step and on
-- the next map load.
--
-- Party building, flags and the warps are setup. Follow, the Switch, the trade, the Day Care, the
-- hatch scene, Randy, the sleeper, the World Transit gates, the Hub Pass and the saves are real
-- input.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/FollowerChoicePartyFlows.lua <rom>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "FollowerChoicePartyFlows")

local HUB = { 100, 0 }
local KANTO, JOHTO = 1, 2
local USM_ICO_PARTY, USM_ICO_SAVE = 1, 7
local SENTINEL = 0xFFFF
local CONTEXT_RUNNING = 0
local FOLLOWER = 0xFE
local OBJ_EVENT_MON = 0x4000
local SPECIES_CATERPIE, SPECIES_SPEAROW, SPECIES_PIDGEY = 10, 21, 16
local SPECIES_ABRA, SPECIES_MR_MIME, SPECIES_TOGEPI, SPECIES_SQUIRTLE_SQUAD = 63, 122, 175, 1576
local ITEM_HUB_PASS = 893
local SPECIAL_POKEMON_SQUAD = 3
local SPECIAL_SPECIAL_POKEMON_GIVE = 667
local FLAG_SPECIAL_UNLOCKED_SQUAD = 0xDDD

local gates = {
  [KANTO] = { attendant = 11, g = 37, m = 5 },
  [JOHTO] = { attendant = 16, g = 84, m = 23 },
}

local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function mapIs(g, m) return F.grp() == g and F.mapn() == m end
local function count() return F.r8(S.gPartiesCount) end
local function party(slot) return S.gParties + (slot or 0) * S.Pokemon.size end
local function route5() return F.sb3() + S.SaveBlock3.route5DayCareMon end
local function present(address) return (F.r8(address + 19) & 2) ~= 0 end
local function isEgg(address) return (F.r8(address + 19) & 4) ~= 0 end
local function pid(address) return F.r32(address) end
local function followerSlot() return F.r8(F.sb2() + S.SaveBlock2.followerSlot) end

local function flag(id, value)
  local a = F.sb1() + S.SaveBlock1.flags + id // 8
  local bit = 1 << (id % 8)
  F.w8(a, value and (F.r8(a) | bit) or (F.r8(a) & (~bit & 255)))
end
local function johtoFlag(id)
  local a = F.sb3() + S.SaveBlock3.johtoFlags + (id - 0x6000) // 8
  F.w8(a, F.r8(a) | (1 << ((id - 0x6000) % 8)))
end

local function species(address)
  local p = F.r32(address)
  local key = p ~ F.r32(address + 4)
  local s0 = F.r8(S.sSubstructOffsets + p % 24) * 3
  return (F.r32(address + 32 + s0 * 4) ~ key) & 0x7FF
end
local function partyList()
  local t = {}
  for i = 0, count() - 1 do t[#t + 1] = string.format("%d%s", species(party(i)), isEgg(party(i)) and "e" or "") end
  return table.concat(t, ",")
end
local function slotOfPid(p)
  for i = 0, count() - 1 do if pid(party(i)) == p then return i end end
  return -1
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

-- ---- script and menu plumbing (as GateRecallTrades) ------------------------------------------------
local SCRIPT_BUF = S.gStringVar4 + 960
local function runScript(bytes)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
end
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end
local function createMon(sp, level, moves)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = 6
  le16(b, sp); le16(b, level)
  le32(b, (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
  for k = 1, 4 do le16(b, moves[k] or 0) end
  b[#b + 1] = 0x02
  runScript(b); F.idle(20)
end
local function giveSpecial(id)
  local b = { 0x16 }; le16(b, 0x8004); le16(b, id)
  b[#b + 1] = 0x25; le16(b, SPECIAL_SPECIAL_POKEMON_GIVE)
  b[#b + 1] = 0x02
  runScript(b); F.idle(30)
end
local function giveEgg(sp)
  local b = { 0x7A }; le16(b, sp); b[#b + 1] = 0x02
  runScript(b); F.idle(20)
end

local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0
    and F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_RUNNING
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
          F.shot(tag)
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
-- team: 0 recall, 1 keep.
local function cross(r, team, tag, partial)
  local x = gates[r].attendant
  drain()
  if not F.route({ { 16, 4 }, { x, 4 }, { x, 3 } }, tag .. "_walk") then return false end
  F.face("Up"); F.press("A", 3); F.idle(60)
  if not menu(team, tag .. "_team") then return false end
  if not menu(1, tag .. "_arrival") then return false end
  if partial and not menu(0, tag .. "_partial") then return false end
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
local function d(n) return (n // 100) % 10, (n // 10) % 10, n % 10 end
local function warp(g, m, w, tag)
  local gh, gt, go = d(g)
  local mh, mt, mo = d(m)
  local wh, wt, wo = d(w)
  return F.warpTo(gh, gt, go, mh, mt, mo, wh, wt, wo, g, m, tag)
end

local function inPartyMenu()
  local c = F.cb2()
  return c == S.CB2_UpdatePartyMenu or c == S.CB2_InitPartyMenu or c == S.CB2_PartyMenuFromStartMenu
end
local function partySlot() return F.rs8(S.gPartyMenu + 9) end
local function awaitPartyMenu(tag, passive)
  for t = 1, 400 do
    if inPartyMenu() then F.idle(40); return true end
    if t % 40 == 0 and not passive then F.press("A", 2) else F.idle(1) end
    if F.reportCrash(tag) then return false end
  end
  F.shot(tag .. "_nopartymenu")
  return false
end
local function chooseSlot(slot, tag, passive)
  if not awaitPartyMenu(tag, passive) then return false end
  for _ = 1, 12 do
    if partySlot() == slot then break end
    F.press(partySlot() > slot and "Up" or "Down", 2); F.idle(14)
  end
  F.shot(tag .. "_choose")
  if partySlot() ~= slot then return false end
  F.press("A", 2); F.idle(30)
  return true
end
local function untilField(tag, budget, key)
  for i = 1, budget or 6000 do
    if i > 60 and hasControl() then F.idle(20); if hasControl() then return true end end
    if i % 60 == 0 and F.reportCrash(tag) then return false end
    if i % 12 == 0 then F.press(key or "A", 2) else F.idle(1) end
  end
  F.shot(tag .. "_stuck")
  return false
end
local function talkFrom(path, facing, tag)
  if not F.route(path, tag .. "_walk") then return false end
  F.face(facing); F.press("A", 3); F.idle(40)
  return true
end
local function instantText()
  F.w16(F.sb2() + S.SaveBlock2.optionsU16, (F.r16(F.sb2() + S.SaveBlock2.optionsU16) & ~7) | 3)
end

-- ---- Follow, saves --------------------------------------------------------------------------------
local function menuMax() return F.rs8(S.sMenu + S.Menu.maxCursorPos) end
-- The field action list ends Follow, Nickname, Cancel (src/swsh_party_menu.c).
local function partyFollow(slot, tag)
  awaitControl(300)
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_PARTY) then return false end
  F.press("A", 2); F.idle(90)
  if F.cb2() ~= (S.CB2_UpdatePartyMenu & ~1) then return false end
  for _ = 1, slot do F.press("Down", 2); F.idle(12) end
  F.press("A", 2); F.idle(40)
  for _ = 1, menuMax() - 2 do F.press("Down", 2); F.idle(12) end
  F.shot(tag .. "_follow_row")
  F.press("A", 2); F.idle(60)
  F.press("A", 2); F.idle(40)
  for _ = 1, 4 do
    F.press("B", 2); F.idle(60)
    if F.ow() then break end
  end
  return drain()
end
local function partySwitch(a, b, tag)
  awaitControl(300)
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_PARTY) then return false end
  F.press("A", 2); F.idle(90)
  if F.cb2() ~= (S.CB2_UpdatePartyMenu & ~1) then return false end
  for _ = 1, a do F.press("Down", 2); F.idle(12) end
  F.press("L", 2); F.idle(40)
  for _ = 1, b - a do F.press("Down", 2); F.idle(12) end
  F.press("A", 2); F.idle(90)
  F.shot(tag .. "_switched")
  for _ = 1, 4 do
    F.press("B", 2); F.idle(60)
    if F.ow() then break end
  end
  return drain()
end

-- ---- Kenya (as KenyaMail) ---------------------------------------------------------------------------
local VAR_KENYA = 0xA080 + 0x09
local function kenyaVar() return F.r16(F.sb3() + S.SaveBlock3.regionVars + (VAR_KENYA - 0xA000) * 2) end
local function fleeIfBattle()
  if F.ow() then return true end
  F.shot("battle")
  for _ = 1, 400 do
    F.press("B", 2); F.idle(6)
    F.press("Right", 2); F.idle(4)
    F.press("Down", 2); F.idle(4)
    F.press("A", 2); F.idle(10)
    if F.ow() then F.idle(40); return true end
    if F.reportCrash("battle") then return false end
  end
  return F.ow()
end
local function walkTo(tx, ty, tag)
  for _ = 1, 100 do
    if F.reportCrash("walk_" .. tag) then return false end
    if not fleeIfBattle() then return false end
    local x, y = F.pos()
    if x == tx and y == ty then return true end
    local dir
    if x < tx then dir = "Right" elseif x > tx then dir = "Left"
    elseif y < ty then dir = "Down" else dir = "Up" end
    if not F.step(dir) then F.shot(tag .. "_stuck"); return false end
  end
  return false
end
local function mashUntil(pred, tries, tag)
  for _ = 1, (tries or 80) do
    if F.reportCrash(tag) then return false end
    if not fleeIfBattle() then return false end
    if pred() then return true end
    F.press("A", 2); F.idle(22)
  end
  return pred()
end
local function dismissTalk()
  for _ = 1, 25 do F.press("B", 2); F.idle(24) end
  F.ensureFree()
end

local function driveSave()
  F.w16(S.gSaveAttemptStatus, SENTINEL)
  awaitControl(300)
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_SAVE) then return "noicon" end
  for i = 1, 3000 do
    if F.r16(S.gSaveAttemptStatus) ~= SENTINEL then
      F.idle(30)
      for _ = 1, 6 do F.press("B", 2); F.idle(20) end
      return F.r16(S.gSaveAttemptStatus) == 1 and "done" or "failed"
    end
    if i % 20 == 1 then joypad.set({ A = true }) else joypad.set({}) end
    emu.frameadvance()
  end
  return "timeout"
end
local function softResetContinue(tag)
  for _ = 1, 8 do joypad.set({ A = true, B = true, Start = true, Select = true }); emu.frameadvance() end
  joypad.set({})
  F.idle(60)
  local ok = F.boot(nil, true)
  awaitControl(300)
  F.idle(30)
  F.shot(tag .. "_continued")
  return ok
end

-- The chosen Pokemon is found by personality; the follower object must show its species.
local chosenPid, chosenSpecies
local function follows(what)
  local want = chosenSpecies
  return F.check(what, followerSpecies() == want and slotOfPid(chosenPid) + 1 == followerSlot(),
    string.format("follower=%d want=%d slot=%d chosenAt=%d party=%s %s",
      followerSpecies(), want, followerSlot(), slotOfPid(chosenPid) + 1, partyList(), where()))
end
-- A step forward and back respawns nothing; a warp onto the same map does.
local function followsAfterReload(what, g, m, w)
  warp(g, m, w, "reload")
  awaitControl(300)
  F.idle(30)
  return follows(what .. " (after a map reload)")
end

F.run(function()
  if not F.boot(HUB[1]) then F.check("boot to the hub", false); F.finish(); return end
  instantText()
  for _, id in ipairs({ 0xDCF, 0x51, 0xA4B, 0x94F, 0x95F, 0x948, FLAG_SPECIAL_UNLOCKED_SQUAD }) do flag(id, true) end
  johtoFlag(0x63F8)
  johtoFlag(0x63FD) -- past Ilex, so the standard Johto arrival is Goldenrod station
  F.w8(F.sb2() + S.SaveBlock2.introDoneBits, 7)

  createMon(SPECIES_CATERPIE, 6, { 33, 81 })
  giveSpecial(SPECIAL_POKEMON_SQUAD)
  createMon(SPECIES_SPEAROW, 10, { 64 })
  giveEgg(SPECIES_TOGEPI)
  createMon(SPECIES_PIDGEY, 10, { 33 })
  createMon(SPECIES_ABRA, 10, { 100 })
  drain()
  local want = { SPECIES_CATERPIE, SPECIES_SQUIRTLE_SQUAD, SPECIES_SPEAROW, nil, SPECIES_PIDGEY, SPECIES_ABRA }
  local ok = count() == 6 and isEgg(party(3))
  for i = 1, 6 do if want[i] then ok = ok and species(party(i - 1)) == want[i] end end
  F.check("setup: Caterpie, Squad Squirtle, Spearow, an Egg, Pidgey and Abra", ok, "party=" .. partyList())
  if not ok then F.finish(); return end
  local P = {}
  for i = 0, 5 do P[i + 1] = pid(party(i)) end
  local caterpie, squad, spearow, egg, pidgey, abra = P[1], P[2], P[3], P[4], P[5], P[6]
  chosenPid, chosenSpecies = spearow, SPECIES_SPEAROW

  F.check("Follow chosen on Spearow with the party menu", partyFollow(2, "choose") and followerSlot() == 3,
    "slot=" .. followerSlot())
  F.check("cross to Johto keeping the party", cross(JOHTO, 1, "johto_keep"), where())
  follows("Johto arrival: Spearow follows")
  F.check("Hub Pass out of Johto", passToHub("depart_johto"), where())
  F.check("cross to Kanto keeping the Johto team", cross(KANTO, 1, "kanto_keep"), where())
  follows("Kanto arrival: Spearow follows")

  -- Route 2 house: the Abra behind Spearow for Mr. Mime.
  local traded = warp(49, 1, 0, "route2_house")
    and talkFrom({ { 3, 6 }, { 7, 6 }, { 7, 3 } }, "Up", "reyley")
    and menu(0, "reyley_yes") and chooseSlot(5, "reyley") and untilField("reyley_trade", 9000, "A")
  local mime = pid(party(5))
  F.check("trade: Abra traded for Mr. Mime", traded and species(party(5)) == SPECIES_MR_MIME,
    where() .. " party=" .. partyList())
  F.shot("trade_after")
  follows("trade: Spearow follows after the trade scene")

  -- Route 5 Day Care: the Squirtle ahead of Spearow stays behind.
  local left = warp(51, 0, 0, "route5_daycare")
    and talkFrom({ { 3, 6 }, { 4, 6 }, { 4, 5 } }, "Up", "daycare_man")
    and menu(0, "daycare_yes") and chooseSlot(1, "daycare") and untilField("daycare_deposit", 3000, "A")
  F.check("Day Care: the Squirtle ahead of Spearow left at Route 5", left and present(route5()) and pid(route5()) == squad,
    string.format("route5=%08X party=%s", pid(route5()), partyList()))
  F.shot("daycare_after")
  follows("Day Care: Spearow follows from its new slot right after the deposit")
  followsAfterReload("Day Care: Spearow follows", 51, 0, 0)

  -- Save here, then a soft reset: the identity is gone, the saved slot must name Spearow.
  F.check("Day Care: saved after the deposit", driveSave() == "done")
  F.check("Day Care: soft reset and Continue", softResetContinue("daycare_reset"), where())
  follows("Day Care: after a soft reset and Continue Spearow follows")

  -- The Egg beside Spearow hatches through the hatch scene.
  local eggSlot = slotOfPid(egg)
  F.dbg(); F.sel(2); F.sel(1)
  local hatched = chooseSlot(eggSlot, "hatch") and untilField("hatch_scene", 9000, "B")
  F.check("hatch: the Egg beside Spearow hatched", hatched and eggSlot == slotOfPid(spearow) + 1
    and not isEgg(party(eggSlot)) and species(party(eggSlot)) == SPECIES_TOGEPI, "party=" .. partyList())
  F.shot("hatch_after")
  follows("hatch: Spearow follows after the hatch scene")
  followsAfterReload("hatch: Spearow follows", 51, 0, 0)

  -- Johto recall: the team Johto remembers, without the Day Care Squirtle and the traded Abra.
  F.check("Hub Pass out of Kanto", passToHub("depart_kanto"), where())
  F.check("partial Johto recall", cross(JOHTO, 0, "recall_johto", true), where())
  F.check("Johto recall carries Caterpie, Spearow, Togepi and Pidgey",
    count() == 4 and pid(party(0)) == caterpie and pid(party(1)) == spearow and pid(party(2)) == egg
      and pid(party(3)) == pidgey, "party=" .. partyList())
  follows("Johto recall: Spearow follows")

  -- Randy's Kenya, switched ahead of Spearow, handed over on Route 31.
  local gotKenya = warp(83, 6, 0, "randy_gate") and walkTo(8, 8, "randy") and F.face("Up") ~= false
  local n = count()
  mashUntil(function() return kenyaVar() == 1 and count() == n + 1 end, 60, "randy")
  dismissTalk()
  local kenya = pid(party(count() - 1))
  F.check("Kenya: Randy hands over Kenya", gotKenya and kenyaVar() == 1 and count() == 5, "party=" .. partyList())
  F.check("Kenya: party-menu Switch puts Kenya ahead of Spearow", partySwitch(1, 4, "kenya")
    and pid(party(1)) == kenya and pid(party(4)) == spearow, "party=" .. partyList())
  followsAfterReload("Kenya: Spearow follows from behind Kenya", 83, 6, 0)
  local gave = warp(75, 4, 1, "route31") and walkTo(18, 10, "sleeper")
  F.face("Down")
  mashUntil(function() return kenyaVar() == 2 end, 160, "sleeper_give")
  F.shot("kenya_given")
  F.check("Kenya: handed over to the Route 31 sleeper", gave and kenyaVar() == 2 and slotOfPid(kenya) == -1
    and count() == 4, "party=" .. partyList())
  follows("Kenya: Spearow follows right after the hand-over")
  dismissTalk()
  followsAfterReload("Kenya: Spearow follows", 75, 4, 1)
  F.check("Kenya: saved after the hand-over", driveSave() == "done")
  F.check("Kenya: soft reset and Continue", softResetContinue("kenya_reset"), where())
  follows("Kenya: after a save and Continue Spearow follows")

  -- Kanto recall: Mr. Mime comes back out of the PC.
  F.check("Hub Pass out of Johto again", passToHub("depart_johto2"), where())
  F.check("full Kanto recall", cross(KANTO, 0, "recall_kanto"), where())
  F.check("Kanto recall carries Mr. Mime again", slotOfPid(mime) >= 0, "party=" .. partyList())
  follows("Kanto recall: Spearow follows")

  -- Route 5 Day Care: the Squirtle comes back behind Spearow.
  local back = warp(51, 0, 0, "route5_withdraw")
    and talkFrom({ { 3, 6 }, { 4, 6 }, { 4, 5 } }, "Up", "daycare_man2")
    and menu(0, "withdraw_yes") and untilField("daycare_withdraw", 3000, "B") -- A would talk again
  F.check("Day Care: the Squirtle withdrawn", back and not present(route5()) and slotOfPid(squad) == count() - 1,
    "party=" .. partyList())
  follows("Day Care: Spearow follows after the withdrawal")
  followsAfterReload("Day Care: Spearow follows after the withdrawal", 51, 0, 0)

  F.check("saved after the recalls", driveSave() == "done")
  F.check("soft reset and Continue after the recalls", softResetContinue("final"), where())
  follows("after the recalls, a save and Continue Spearow follows")
  F.L("frames used: " .. emu.framecount())
  F.check("no crash", not F.crashScreen())
  F.finish()
end)
