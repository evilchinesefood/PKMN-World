-- A real save made on the ROM before PR #870 (8024639d41, save format 14), standing in a map that
-- has gained an object event since, resumed by Continue on the current ROM.
--   fixtures/v14_game_corner.srm  Goldenrod Game Corner at (0,4); the Voltorb Flip table is new.
--   fixtures/v14_cozmos_house.srm Fallarbor, Professor Cozmo's house at (1,2); the Meteorite on
--                                 the table is new and stays hidden until it is delivered.
--   fixtures/v14_mirage_tower_fossils.srm  Mirage Tower 4F at (1,4); no object was added, but the
--                                 two generic fossils became the Root and Claw Fossils (PR #931).
-- The oracle is the map's own object table in ROM: every saved template slot names the same
-- object, every live object has a template and that template's sprite, and the new object is
-- where its template puts it.
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "ContinueGainedObjects")

local TEMPLATES, TEMPLATE_STRIDE = 3988, 24
local CONTEXT_RUNNING = 0
local USM_ICO_SAVE = 7
local SENTINEL = 0xFFFF
local LOCALID_PLAYER, LOCALID_FOLLOWER = 255, 254
local LOCALID_OW_ENCOUNTER_FIRST, LOCALID_OW_ENCOUNTER_END = 249, 252
local FLAG_JOHTO_BASE = 0x6000
local OBJ_EVENT_GFX_VARS, OBJ_EVENT_GFX_VAR_F, OBJ_EVENT_MON, OBJ_KIND_CLONE = 413, 428, 0x4000, 255

-- Keyed by "group.map" of the fixture's saved map.
--   gained: local id of the object the map gained.  talk: walk there, face it and press A.
--   hidden: the gained object must stay hidden on this save (its hide flag is set on map entry).
--   steps: the walk after Continue (default one step each way).
local PLANS = {
  ["84.12"] = { name = "Game Corner", x = 0, y = 4, gained = 12,
                talk = { path = { { 0, 5 }, { 17, 5 }, { 17, 10 } }, face = "Right" } },
  ["5.6"] = { name = "Cozmo's house", x = 1, y = 2, gained = 3, hidden = true },
  -- The saved tile is the stairs from 3F, so the walk leaves it without stepping back on.
  ["24.97"] = { name = "Mirage Tower 4F", x = 1, y = 4, steps = { "Down", "Right" } },
}

local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_RUNNING
end
local function awaitControl(budget)
  for _ = 1, budget or 600 do if hasControl() then return true end F.idle(1) end
  return hasControl()
end
local function flagGet(id)
  if id >= FLAG_JOHTO_BASE then
    return (F.r8(F.sb3() + S.SaveBlock3.johtoFlags + (id - FLAG_JOHTO_BASE) // 8) >> (id % 8)) & 1 == 1
  end
  return (F.r8(F.sb1() + S.SaveBlock1.flags + id // 8) >> (id % 8)) & 1 == 1
end
local function readTemplate(a)
  return { lid = F.r8(a), gfx = F.r8(a + 1) | (F.r8(a + 2) << 8), kind = F.r8(a + 3),
           x = F.rs16(a + 4), y = F.rs16(a + 6), flag = F.r16(a + 0x14) }
end
local function romTemplates()
  local events = F.r32(S.gMapHeader + 4)
  local count, list = F.r8(events), F.r32(events + 4)
  local t = {}
  for i = 0, count - 1 do t[i] = readTemplate(list + i * TEMPLATE_STRIDE) end
  return t, count
end
local function savedTemplate(i) return readTemplate(F.sb1() + TEMPLATES + i * TEMPLATE_STRIDE) end
local function objects()
  local out = {}
  for i = 0, 15 do
    local o = S.gObjectEvents + i * S.ObjectEvent.stride
    if (F.r8(o) & 1) == 1 then
      out[#out + 1] = { lid = F.r8(o + S.ObjectEvent.localId), gfx = F.r16(o + S.ObjectEvent.graphicsId),
                        x = F.rs16(o + S.ObjectEvent.x) - 7, y = F.rs16(o + S.ObjectEvent.y) - 7 }
    end
  end
  return out
end
local function liveObject(lid)
  for _, o in ipairs(objects()) do if o.lid == lid then return o end end
end

-- The saved table against the map's: same object in every slot, and no live object without one.
local function checkTable(tag)
  local rom, count = romTemplates()
  local stale, strays, sprites = {}, {}, {}
  for i = 0, count - 1 do
    local s = savedTemplate(i)
    if s.lid ~= rom[i].lid then stale[#stale + 1] = string.format("slot %d holds local id %d, the map has %d", i, s.lid, rom[i].lid) end
  end
  for _, o in ipairs(objects()) do
    local known = o.lid == LOCALID_PLAYER or o.lid == LOCALID_FOLLOWER
      or (o.lid >= LOCALID_OW_ENCOUNTER_FIRST and o.lid <= LOCALID_OW_ENCOUNTER_END)
    for i = 0, count - 1 do
      local t = rom[i]
      if t.lid == o.lid then
        known = true
        -- Variable and Pokemon sprites resolve at spawn and clones copy their target's, so only
        -- fixed sprites compare.
        local fixed = t.kind ~= OBJ_KIND_CLONE and (t.gfx & OBJ_EVENT_MON) == 0
          and (t.gfx < OBJ_EVENT_GFX_VARS or t.gfx > OBJ_EVENT_GFX_VAR_F)
        if fixed and o.gfx ~= t.gfx then
          sprites[#sprites + 1] = string.format("local id %d at (%d,%d) wears sprite %d, the map has %d", o.lid, o.x, o.y, o.gfx, t.gfx)
        end
      end
    end
    if not known then strays[#strays + 1] = string.format("local id %d at (%d,%d)", o.lid, o.x, o.y) end
  end
  F.check(tag .. ": every saved template slot names the map's object", #stale == 0, table.concat(stale, "; "))
  F.check(tag .. ": every live object belongs to the map", #strays == 0, table.concat(strays, "; "))
  F.check(tag .. ": every live object wears its template's sprite", #sprites == 0, table.concat(sprites, "; "))
end

local function walkAbout(steps)
  local moved = 0
  for _, d in ipairs(steps or { "Down", "Up", "Right", "Left" }) do
    if F.step(d) then moved = moved + 1 end
    F.idle(8)
  end
  return moved
end

local function checkGained(plan, tag)
  if not plan.gained then return end
  local rom = romTemplates()
  local t
  for i = 0, #rom do if rom[i] and rom[i].lid == plan.gained then t = rom[i] end end
  if not F.check(tag .. ": the map has the gained object", t ~= nil) then return end
  if plan.hidden then
    F.check(tag .. ": its hide flag is set, as on any entry to the map", flagGet(t.flag), string.format("flag 0x%X", t.flag))
    F.check(tag .. ": the hidden object is not drawn", liveObject(plan.gained) == nil)
    return
  end
  if not F.check(tag .. ": walk to the gained object", F.route(plan.talk.path, tag), string.format("at (%d,%d)", F.pos())) then return end
  F.idle(20)
  local o = liveObject(plan.gained)
  F.check(tag .. ": the gained object stands on its tile", o ~= nil and o.x == t.x and o.y == t.y,
    o and string.format("at (%d,%d), template (%d,%d)", o.x, o.y, t.x, t.y) or "not spawned")
  F.face(plan.talk.face)
  F.w16(S.gSpecialVar_LastTalked, 0)
  F.press("A", 2); F.idle(60)
  F.check(tag .. ": A talks to it", F.r16(S.gSpecialVar_LastTalked) == plan.gained, "last talked " .. F.r16(S.gSpecialVar_LastTalked))
  F.shot(tag .. "_talk")
  for _ = 1, 30 do if hasControl() then break end F.press("B", 2); F.idle(30) end
  F.check(tag .. ": control returns", hasControl())
end

local function driveSave()
  F.w16(S.gSaveAttemptStatus, SENTINEL)
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_SAVE) then return false end
  for i = 1, 3000 do
    if F.r16(S.gSaveAttemptStatus) ~= SENTINEL then
      F.idle(30)
      for _ = 1, 6 do F.press("B", 2); F.idle(20) end
      return F.r16(S.gSaveAttemptStatus) == 1
    end
    if i % 20 == 1 then joypad.set({ A = true }) else joypad.set({}) end
    emu.frameadvance()
  end
  return false
end

F.run(function()
  if not F.check("Continue reaches the overworld", F.boot(nil, true)) then F.finish(); return end
  awaitControl(900)
  F.idle(60)
  local key = F.grp() .. "." .. F.mapn()
  local plan = PLANS[key]
  if not F.check("the fixture is a known map", plan ~= nil, key) then F.finish(); return end
  local x, y = F.pos()
  F.check(plan.name .. ": Continue keeps the saved map and tile", x == plan.x and y == plan.y, string.format("at (%d,%d)", x, y))
  F.check(plan.name .. ": the save was brought to the current format", F.r8(F.sb2() + S.SaveBlock2.saveVersion) == S.SAVE_FORMAT_VERSION)
  F.shot("continue")
  checkTable(plan.name .. " on Continue")
  -- The camera spawns objects from the saved table on every step.
  F.check(plan.name .. ": the player can walk", walkAbout(plan.steps) >= 2)
  F.idle(30)
  F.shot("after_steps")
  checkTable(plan.name .. " after walking")
  checkGained(plan, plan.name)

  -- A save made on this ROM and a second Continue agree.
  local sx, sy = F.pos()
  if F.check(plan.name .. ": save on the current ROM", driveSave()) then
    for _ = 1, 8 do joypad.set({ A = true, B = true, Start = true, Select = true }); emu.frameadvance() end
    joypad.set({})
    if F.check(plan.name .. ": second Continue", F.boot(nil, true) and (F.grp() .. "." .. F.mapn()) == key) then
      awaitControl(900); F.idle(60)
      local cx, cy = F.pos()
      F.check(plan.name .. ": second Continue keeps the tile", cx == sx and cy == sy, string.format("at (%d,%d)", cx, cy))
      walkAbout(plan.steps); F.idle(30)
      checkTable(plan.name .. " after the second Continue")
    end
  end
  F.check("no crash screen", not F.crashScreen())
  F.finish()
end)
