-- A whiteout aboard each region's ship. The last Pokemon faints to a trainer on the S.S. Anne, the S.S.
-- Aqua (mid maiden voyage) and the S.S. Tidal (under way, its cruise counter running). The player must
-- wake at a healed team with control, no cruise left running, and the voyage must still be there: the
-- Aqua's sailor boards the player again from the start, and the Tidal sails a whole leg from a new boarding.
-- Setup: a level 2 Magikarp that only knows Splash, the voyage's story vars and a script warp aboard.
-- The challenge, the fight, the whiteout, the boarding and the walking are real input.
-- PW_SHIP_ONLY=<anne|aqua|tidal> runs one ship.
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "ShipTrainerWhiteout")
local W = require("livewalk").new(S, F, 24)
local ONLY = os.getenv("PW_SHIP_ONLY") or ""
local HUB = { g = 100, m = 0 }
local KANTO, JOHTO, HOENN = 1, 2, 3
local ATTENDANT = { 11, 16, 21 }
local MAGIKARP, SPLASH, SS_TICKET = 129, 150, 727
local VAR_SSAQUA, VAR_LABSTATE, VAR_TIDAL, VAR_TIDAL_SCOTT = 0xA0A8, 0xA081, 0x40B4, 0x40D4
local FLAG_CRUISE = 0x975
local hubPass

local function where() return W.where() end
local function varAddr(id)
  if id >= 0xA000 then return F.sb3() + S.SaveBlock3.regionVars + (id - 0xA000) * 2 end
  return F.sb1() + S.SaveBlock1.vars + (id - 0x4000) * 2
end
local function setVar(id, v) F.w16(varAddr(id), v) end
local function getVar(id) return F.r16(varAddr(id)) end
local function flag(id, on)
  local base, off = F.sb1() + S.SaveBlock1.flags, id
  if id >= 0x6000 and id < 0x6400 then base, off = F.sb3() + S.SaveBlock3.johtoFlags, id - 0x6000 end
  local a, bit = base + off // 8, 1 << (off % 8)
  F.w8(a, on and (F.r8(a) | bit) or (F.r8(a) & ~bit & 0xFF))
end
local function col(x, y) local t = W.tile(x, y); return t and t.col or -1 end

local function menuUp()
  return F.taskLive(S.Task_HandleYesNoInput) or F.taskLive(S.Task_HandleMultichoiceInput) or F.taskLive(S.Task_CallYesOrNoCallback)
end
-- Page with A until a menu is up, put the cursor on row `want`, confirm it.
local function menu(want, tag)
  for _ = 1, 70 do
    if F.reportCrash(tag) then return false end
    if menuUp() then
      F.idle(12)
      for _ = 1, 10 do
        local c = F.mcur()
        if c == want then
          for _ = 1, 4 do
            F.press("A", 2)
            for _ = 1, 30 do if not menuUp() then F.idle(30); return true end F.idle(1) end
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
local function awaitMap(pred, tag)
  for _ = 1, 260 do
    if pred() and F.ow() then F.idle(100); return true end
    if F.reportCrash(tag) then return false end
    F.press("A", 2); F.idle(14)
  end
  F.shot(tag .. "_noarrival")
  return false
end
local function cross(region, tag)
  local x = ATTENDANT[region]
  if not F.route({ { 16, 4 }, { x, 4 }, { x, 3 } }, tag .. "_walk") then return false end
  F.face("Up"); F.press("A", 3); F.idle(60)
  if not (menu(1, tag .. "_team") and menu(1, tag .. "_arrival") and menu(0, tag .. "_confirm")) then return false end
  return awaitMap(function() return F.grp() ~= HUB.g end, tag) and W.awaitControl(3000)
end
local function passToHub(tag)
  for i = 1, 3 do
    W.awaitControl(900)
    F.w16(F.sb1() + S.SaveBlock1.registeredItem, hubPass)
    F.press("Select", 2); F.idle(90)
    F.shot(tag .. "_select")
    if not menuUp() and not W.hasControl() then F.press("A", 2); F.idle(60) end
    if menu(0, tag .. i) then return awaitMap(function() return W.mapIs(HUB) end, tag) end
  end
  return false
end


local function partyCount() return F.r8(S.gPartiesCount) end
local function hp(i) return F.r16(S.gParties + i * S.Pokemon.size + S.Pokemon.hp) end
local function clearParty()
  for i = 0, 6 * S.Pokemon.size - 1 do F.w8(S.gParties + i, 0) end
  F.w8(S.gPartiesCount, 0)
end
local function soleMagikarp() clearParty(); W.createMon(MAGIKARP, 2, { SPLASH }) end

-- Talk to the trainer, Splash until the team faints, and page the whiteout to its end.
local function lose(x, y, dir, ship, tag)
  -- The Aqua's cabin floor has no path in the planner, so the last tiles are plain steps.
  while select(2, F.pos()) < y and select(1, F.pos()) == x and W.stepOne("Down") do end
  F.check(tag .. ": reaches the trainer", W.go(x, y, tag .. "_walk"), where())
  F.face(dir); F.press("A", 2); F.idle(20)
  local fought = false
  for i = 1, 4000 do
    if not F.ow() and F.r32(S.gBattleTypeFlags) & 8 ~= 0 then fought = true end
    if F.reportCrash(tag) then break end
    if F.ow() and not W.mapIs(ship) then break end
    F.press("A", 2); F.idle(12)
  end
  F.check(tag .. ": a trainer battle was fought", fought)
  F.check(tag .. ": the loss takes the player off the ship", F.ow() and not W.mapIs(ship), where())
  F.check(tag .. ": control comes back", W.awaitControl(6000), where())
  F.shot(tag .. "_woke")
  F.check(tag .. ": the same team, healed", partyCount() == 1 and hp(0) > 0, partyCount() .. " hp=" .. hp(0))
  F.check(tag .. ": no cruise is left running", not W.flagGet(FLAG_CRUISE))
  F.check(tag .. ": the field is walkable", W.walkable(tag .. "_walkable"), where())
end

local function enter(region, tag)
  if not W.mapIs(HUB) then F.check(tag .. ": back to the hub", passToHub(tag .. "_home"), where()) end
  soleMagikarp()
  F.check(tag .. ": by the hub gate", cross(region, tag .. "_gate"), where())
  if partyCount() ~= 1 then soleMagikarp() end
end

local function anne()
  enter(KANTO, "anne")
  local room = { g = 35, m = 13 }
  W.warpScript(room, 2, 2)
  lose(4, 3, "Right", room, "anne")
end

local function aqua()
  enter(JOHTO, "aqua")
  setVar(VAR_LABSTATE, 11); setVar(VAR_SSAQUA, 2); W.addItem(SS_TICKET, 1)
  local cabin, port, ship = { g = 95, m = 4 }, { g = 88, m = 8 }, { g = 95, m = 0 }
  W.warpScript(cabin, 2, 3)
  lose(2, 5, "Down", cabin, "aqua")
  F.L("  aqua: voyage state after the loss " .. getVar(VAR_SSAQUA))
  W.warpScript(port, 8, 14)
  W.talk(8, 15, "Down", "aqua_oak")          -- Oak stands before the sailor until he upgrades the Pokedex
  F.check("aqua: Oak leaves the pier clear", W.go(8, 16, "aqua_pier"), where()); F.face("Down")
  F.check("aqua: the sailor asks to board", menu(0, "aqua_board"), where())
  F.check("aqua: aboard again", awaitMap(function() return W.mapIs(ship) end, "aqua_again") and W.awaitControl(2000), where())
  F.check("aqua: the voyage starts over", getVar(VAR_SSAQUA) == 1, "state=" .. getVar(VAR_SSAQUA))
  F.check("aqua: the deck is walkable", W.walkable("aqua_deck"), where())
end

local function tidal()
  enter(HOENN, "tidal")
  setVar(VAR_TIDAL_SCOTT, 1); setVar(VAR_TIDAL, 1); W.addItem(SS_TICKET, 1)
  local corridor, deck = { g = 25, m = 41 }, { g = 25, m = 42 }
  W.warpScript(corridor, 1, 10)
  F.check("tidal: under way", getVar(VAR_TIDAL) == 2 and W.flagGet(FLAG_CRUISE), "state=" .. getVar(VAR_TIDAL))
  F.check("tidal: on the lower deck, still under way", W.warpScript(deck, 14, 9) and W.flagGet(FLAG_CRUISE), where())
  -- Phillip paces his corner: walk into his sight and let him come.
  W.go(10, 8, "tidal_phillip")
  local seen = false
  for _ = 1, 60 do
    if not W.hasControl() then seen = true; break end
    W.stepOne("Up"); W.stepOne("Down")
  end
  F.check("tidal: a trainer spots the player", seen, where())
  for _ = 1, 4000 do
    if F.ow() and not W.mapIs(deck) then break end
    if F.reportCrash("tidal") then break end
    F.press("A", 2); F.idle(12)
  end
  F.check("tidal: the loss takes the player off the ship", F.ow() and not W.mapIs(deck), where())
  F.check("tidal: control comes back", W.awaitControl(6000), where())
  F.shot("tidal_woke")
  F.check("tidal: the same team, healed", partyCount() == 1 and hp(0) > 0, partyCount() .. " hp=" .. hp(0))
  F.check("tidal: no cruise is left running", not W.flagGet(FLAG_CRUISE))
  F.L("  tidal: voyage state after the loss " .. getVar(VAR_TIDAL))
  F.check("tidal: the field is walkable", W.walkable("tidal_walkable"), where())
  -- A new boarding writes state 1 again; the leg must then run from its first step.
  setVar(VAR_TIDAL, 1)
  W.warpScript(corridor, 1, 10)
  local steps = 0
  while steps < 460 and getVar(VAR_TIDAL) < 3 do
    if steps % 12 < 6 then W.stepOne("Right") else W.stepOne("Left") end
    steps = steps + 1
    if not W.hasControl() then W.awaitControl(900) end
  end
  F.check("tidal: a new voyage reaches the halfway call", getVar(VAR_TIDAL) == 3, "state=" .. getVar(VAR_TIDAL) .. " steps=" .. steps)
  F.check("tidal: it took a whole leg, not the old count", steps > 190, "steps=" .. steps)
end

F.run(function()
  F.check("setup", F.boot(HUB.g), where())
  flag(0xDCF, true); flag(0x51, true)
  F.w8(F.sb2() + S.SaveBlock2.introDoneBits, 7)
  local seen = {}
  for _, id in ipairs(select(2, F.keyItemSlot(0xFFFF))) do seen[id] = true end
  soleMagikarp()
  F.check("setup: the first crossing gives the HUB PASS", cross(HOENN, "first"), where())
  for _, id in ipairs(select(2, F.keyItemSlot(0xFFFF))) do if not seen[id] then hubPass = id end end
  for _, part in ipairs({ { "anne", anne }, { "aqua", aqua }, { "tidal", tidal } }) do
    if ONLY == "" or ONLY == part[1] then F.L("== " .. part[1]); part[2]() end
  end
  F.finish()
end)
