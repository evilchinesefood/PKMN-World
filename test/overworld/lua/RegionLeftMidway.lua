-- Leaving a region in the middle of something and finishing it later, by HUB PASS and hub attendant.
--   parcel    Viridian's clerk hands over the PARCEL; the pass out of the Mart; delivered to Oak later
--   cans      Vermilion's first switch found, the pass out of the gym; the cans start over and still open
--   egg       Mr. Pokemon's MYSTERY EGG while the PARCEL is still in the Bag; Elm takes it later
--   beams     Mauville's floor switch pressed, the pass out of the gym; the beams start over and still open
-- The four are interleaved: Kanto (parcel, cans), Johto (egg), Kanto (Oak, cans), Johto (Elm), Hoenn
-- (beams), Hoenn (beams). Each key item must be there exactly once until its own owner takes it.
-- The scenes, the talks, the switches, every pass and every gate are real input. Setup: the story vars
-- just before each scene, the gym trainers beaten, and a script warp to each door.
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "RegionLeftMidway")
local W = require("livewalk").new(S, F, 24)

local HUB = { g = 100, m = 0 }
local KANTO, JOHTO, HOENN = 1, 2, 3
local ATTENDANT = { 11, 16, 21 }
local VIRIDIAN, MART, PALLET, OAKS_LAB = { g = 37, m = 1 }, { g = 39, m = 3 }, { g = 37, m = 0 }, { g = 38, m = 3 }
local VERMILION, SURGE_GYM = { g = 37, m = 5 }, { g = 43, m = 6 }
local ROUTE30, MR_POKEMON, NEW_BARK, ELMS_LAB = { g = 75, m = 3 }, { g = 98, m = 7 }, { g = 75, m = 0 }, { g = 76, m = 0 }
local MAUVILLE, WATTSON_GYM = { g = 0, m = 2 }, { g = 10, m = 0 }
local ITEM_PARCEL, ITEM_MYSTERY_EGG = 746, 887
local VAR_MART, VAR_OAKS_LAB, VAR_ELMS_LAB, VAR_CHERRYGROVE = 0xA030, 0xA02E, 0xA081, 0xA082
local VAR_CAN_1, VAR_CAN_2, FLAG_FIRST_CAN, FLAG_BOTH_CANS = 0x4000, 0x4001, 0x1, 0xCA4
local VAR_BEAMS, FLAG_BEAMS = 0x4093, 0x63
local FLAG_HIDE_OAK, FLAG_HIDE_LAB_RIVAL = 0xA6B, 0xA6D
local BEAM_OFF = 0x281                          -- METATILE_VermilionGym_Floor
local GYM_TRAINERS = { 1147, 1217, 1419, 191, 194, 323, 649, 802 }
local hubPass

local where = W.where
local function varAddr(id)
  if id >= 0xA000 then return F.sb3() + S.SaveBlock3.regionVars + (id - 0xA000) * 2 end
  return F.sb1() + S.SaveBlock1.vars + (id - 0x4000) * 2
end
local function setVar(id, v) F.w16(varAddr(id), v) end
local function getVar(id) return F.r16(varAddr(id)) end
local function bag() return string.format("parcel=%d egg=%d", W.qty(ITEM_PARCEL), W.qty(ITEM_MYSTERY_EGG)) end
local function carries(parcel, egg) return W.qty(ITEM_PARCEL) == parcel and W.qty(ITEM_MYSTERY_EGG) == egg end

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


-- A first crossing sends the team to the PC and the new region's starter would replace it: stand in for it.
local function team() if F.r8(S.gPartiesCount) == 0 then W.createMon(130, 60, { 57, 33, 0, 0 }) end end
local function leaveFor(region, tag)
  F.check(tag .. ": the HUB PASS leaves", passToHub(tag .. "_pass"), where())
  F.check(tag .. ": the gate crosses", cross(region, tag), where())
  team()
end
-- Page a scene with A until `done` holds and control is back.
local function playScene(done, tag, frames)
  for i = 1, frames // 4 do
    if done() and W.hasControl() then break end
    if F.reportCrash(tag) then return false end
    if i % 12 == 0 then F.press("A", 2) else F.idle(4) end
  end
  F.shot(tag)
  return done() and W.awaitControl(600)
end
-- In at a door from the tile below it. Some rooms start their scene at once, so control may not come.
local function enter(town, x, y, room, tag)
  if W.warpScript(town, x, y + 1) then
    for _ = 1, 300 do
      if W.mapIs(room) then break end
      joypad.set({ Up = true }); emu.frameadvance()
    end
    joypad.set({})
    for _ = 1, 300 do if F.ow() and W.mapIs(room) then break end F.idle(1) end
    F.idle(40)
  end
  return F.check(tag .. ": in at the door", W.mapIs(room), where())
end

local function beam() local t = W.tile(5, 6); return t and t.id or -1 end
local function cans() return string.format("cans=%d,%d first=%s both=%s beam=%03X", W.varGet(VAR_CAN_1), W.varGet(VAR_CAN_2),
  tostring(W.flagGet(FLAG_FIRST_CAN)), tostring(W.flagGet(FLAG_BOTH_CANS)), beam()) end
local function pressCan(k, tag)
  local x, y = 1 + 2 * ((k - 1) % 5), 10 + 2 * ((k - 1) // 5)
  for _, t in ipairs({ { x, y + 1, "Up" }, { x - 1, y, "Right" }, { x + 1, y, "Left" }, { x, y - 1, "Down" } }) do
    if W.plan(t[1], t[2]) then W.talk(t[1], t[2], t[3], tag); return end
  end
  F.check(tag .. ": the can can be reached", false, where())
end

local function kanto1()
  setVar(VAR_OAKS_LAB, 4); W.flagSet(FLAG_HIDE_OAK, false); W.flagSet(FLAG_HIDE_LAB_RIVAL, true)
  if not enter(VIRIDIAN, 36, 19, MART, "parcel") then return end
  F.check("parcel: the clerk hands it over", playScene(function() return getVar(VAR_OAKS_LAB) == 5 end, "parcel_given", 9000) and carries(1, 0), bag())
  leaveFor(KANTO, "parcel_away")
  if not enter(VERMILION, 14, 25, SURGE_GYM, "cans") then return end
  F.check("cans: Surge is shut in", W.plan(5, 3) == nil, cans())
  pressCan(W.varGet(VAR_CAN_1), "cans_first")
  F.check("cans: the first lock opens", W.flagGet(FLAG_FIRST_CAN), cans())
end
local function johto1()
  setVar(VAR_CHERRYGROVE, 1)
  if not enter(ROUTE30, 35, 4, MR_POKEMON, "egg") then return end
  F.check("egg: Mr. Pokemon's scene ends", playScene(function() return getVar(VAR_CHERRYGROVE) == 2 end, "egg_given", 16000), where())
  F.check("egg: one egg beside the PARCEL", carries(1, 1), bag())
end
local function kanto2()
  F.check("parcel: Oak still waits for it", getVar(VAR_OAKS_LAB) == 5 and carries(1, 1), bag())
  if not enter(PALLET, 16, 13, OAKS_LAB, "oak") then return end
  F.check("parcel: reaches Oak", W.go(6, 4, "oak_walk"), where())
  F.face("Up"); F.press("A", 2); F.idle(20)
  F.check("parcel: Oak's scene ends", playScene(function() return getVar(VAR_OAKS_LAB) == 6 end, "oak_scene", 24000), "var=" .. getVar(VAR_OAKS_LAB))
  F.check("parcel: Oak took it and left the egg", carries(0, 1), bag())
  F.check("parcel: the lab is walkable", W.walkable("oak_walkable"), where())
  if not enter(VERMILION, 14, 25, SURGE_GYM, "cans_back") then return end
  F.check("cans: both locks are shut again", not W.flagGet(FLAG_FIRST_CAN) and not W.flagGet(FLAG_BOTH_CANS) and W.plan(5, 3) == nil, cans())
  F.shot("cans_back")
  pressCan(W.varGet(VAR_CAN_1), "cans_again1")
  F.check("cans: the first lock opens again", W.flagGet(FLAG_FIRST_CAN), cans())
  pressCan(W.varGet(VAR_CAN_2), "cans_again2")
  F.check("cans: the second opens the beams", W.flagGet(FLAG_BOTH_CANS) and beam() == BEAM_OFF, cans())
  F.check("cans: the way to Surge is open", W.go(5, 3, "surge"), where())
  F.shot("cans_open")
end
local function johto2()
  F.check("egg: still one after Kanto", carries(0, 1), bag())
  if not enter(NEW_BARK, 10, 9, ELMS_LAB, "elm") then return end
  F.check("egg: the lab's scene ends", playScene(function() return getVar(VAR_ELMS_LAB) == 5 end, "elm_scene", 24000), "var=" .. getVar(VAR_ELMS_LAB))
  F.check("egg: Elm took it", carries(0, 0), bag())
  F.check("egg: the lab is walkable", W.walkable("elm_walkable"), where())
end
local function gym() return string.format("switch=%d alt=%s", W.varGet(VAR_BEAMS), tostring(W.flagGet(FLAG_BEAMS))) end
local function hoenn1()
  if not enter(MAUVILLE, 8, 5, WATTSON_GYM, "beams") then return end
  F.check("beams: Wattson is shut in", W.plan(5, 3) == nil, gym())
  F.check("beams: onto the switch", W.go(4, 12, "beams_switch") and W.awaitControl(600), where())
  F.check("beams: the way is open", W.varGet(VAR_BEAMS) == 2 and W.plan(5, 3) ~= nil, gym())
end
local function hoenn2()
  if not enter(MAUVILLE, 8, 5, WATTSON_GYM, "beams_back") then return end
  F.check("beams: the gym starts over", W.varGet(VAR_BEAMS) == 0 and not W.flagGet(FLAG_BEAMS) and W.plan(5, 3) == nil, gym())
  F.shot("beams_back")
  F.check("beams: onto the switch again", W.go(4, 12, "beams_switch2") and W.awaitControl(600), where())
  F.check("beams: the way to Wattson opens again", W.go(5, 3, "wattson"), where() .. " " .. gym())
  F.shot("beams_open")
end

F.run(function()
  if not F.check("setup", F.boot(HUB.g), where()) then F.finish(); return end
  W.flagSet(0xDCF, true); W.flagSet(0x51, true)
  F.w8(F.sb2() + S.SaveBlock2.introDoneBits, 7)
  W.createMon(130, 60, { 57, 33, 0, 0 })
  for _, id in ipairs(GYM_TRAINERS) do W.runScript({ 0x61, id & 0xFF, id >> 8, 0x02 }) end
  local seen = {}
  for _, id in ipairs(select(2, F.keyItemSlot(0xFFFF))) do seen[id] = true end
  F.check("setup: first crossing gives the HUB PASS", cross(KANTO, "first"), where())
  for _, id in ipairs(select(2, F.keyItemSlot(0xFFFF))) do if not seen[id] then hubPass = id end end
  F.check("setup: a HUB PASS", hubPass ~= nil, tostring(hubPass))
  team()
  kanto1(); leaveFor(JOHTO, "to_johto")
  johto1(); leaveFor(KANTO, "back_to_kanto")
  kanto2(); leaveFor(JOHTO, "back_to_johto")
  johto2(); leaveFor(HOENN, "to_hoenn")
  hoenn1(); leaveFor(HOENN, "back_to_hoenn")
  hoenn2()
  F.check("no crash", not F.reportCrash("end"))
  F.L("  frames " .. emu.framecount())
  F.finish()
end)
