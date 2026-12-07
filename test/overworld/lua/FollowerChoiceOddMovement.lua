-- A Pokemon chosen with the party menu's Follow, through odd movement.
--
-- Party: Caterpie (lead), Psyduck (Surf, Dive), Pidgey (Fly), Pelipper (Surf, Fly, Dive); Pelipper
-- is chosen, so it is never the lead and a mount picked by party order would be Psyduck or Pidgey.
-- After each scene Pelipper must be the follower object, out of its ball, one tile from the player
-- on a tile the live map grid calls walkable, and still the saved choice:
--   bike      Route 102: the Mach Bike on with Select (Pelipper goes in its ball), off again
--   ledge     Route 102's ledge jumped south, then a step
--   elevator  Celadon Department Store: in through the door, 1F to 5F at the panel, out on 5F
--   gate      Route 16's Cycling Road gate west on foot, out onto the road (the road puts the
--             player on the bike), back in, and east across the gate
--   surf      Route 32: Surf from the shore (Pelipper in its ball), a few tiles, back onto land
--   dive      Route 124: dive and surface (no follower under water or on it)
--   sky       Olivine: the Sky Charm from the pier, a flight to the yard, the landing
--   hub       the Hub Pass from Olivine to the World Transit Hub
-- While surfing and flying the mount must be Pelipper too (the follower is the first pick when it
-- can carry the player). Screenshots: each check, the mounts, the dive, the road and the ride.
--
-- Setup: party building, the tools, bike, Sky Charm, Hub Pass and badge, and a warp to the start of
-- each scene. The Follow choice and every movement are real input.
--
-- PW_ODD_ONLY=<scene> runs one scene after the setup.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/FollowerChoiceOddMovement.lua <rom>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "FollowerChoiceOddMovement")

local HUB = { 100, 0 }
local USM_ICO_PARTY = 1
local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local FOLLOWER = 0xFE
local OBJ_EVENT_MON = 0x4000
local SPECIES_CATERPIE, SPECIES_PSYDUCK, SPECIES_PIDGEY, SPECIES_PELIPPER = 10, 54, 16, 279
local MOVE_FLY, MOVE_SURF, MOVE_DIVE, MOVE_TACKLE = 19, 57, 291, 33
local TOOLS = { 876, 879, 880 } -- ITEM_SURF_TOOL, ITEM_WATERFALL_TOOL, ITEM_DIVE_TOOL
local ITEM_MACH_BIKE, ITEM_SKY_CHARM, ITEM_HUB_PASS = 707, 891, 893
local FLAG_SYS_POKEMON_GET = 0x948
local FLAG_JOHTO_BADGE_5 = 0x63FC
local AVATAR_ON_FOOT, AVATAR_MACH, AVATAR_ACRO, AVATAR_SURFING, AVATAR_UNDERWATER = 1, 2, 4, 8, 16
local VAR_REPEL_STEP_COUNT = 0x4021
local ROUTE102, ROUTE32, ROUTE124, OLIVINE = { 0, 17 }, { 75, 5 }, { 0, 39 }, { 87, 0 }
local GATE16, ROUTE16 = { 59, 1 }, { 37, 34 }
local CELADON = { g = 44, base = 0, elev = 6, top = 4, panel = { 0, 3 }, exit = { 2, 5 }, door = { 6, 1 }, cancel = 5 }
local ONLY = os.getenv("PW_ODD_ONLY")

local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function mapIs(m) return F.grp() == m[1] and F.mapn() == m[2] end
local function count() return F.r8(S.gPartiesCount) end
local function followerSlot() return F.r8(F.sb2() + S.SaveBlock2.followerSlot) end
local function avatar() return F.r8(S.gPlayerAvatar) end
local function flying() return F.r8(S.sFlightActive) ~= 0 end
local function species(i)
  local a = S.gParties + i * S.Pokemon.size
  local p = F.r32(a)
  local s0 = F.r8(S.sSubstructOffsets + p % 24) * 3
  return (F.r32(a + 32 + s0 * 4) ~ p ~ F.r32(a + 4)) & 0x7FF
end
local function partyList()
  local t = {}
  for i = 0, count() - 1 do t[#t + 1] = tostring(species(i)) end
  return table.concat(t, ",")
end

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
local function addItem(id) runScript({ 0x44, id & 0xFF, id >> 8, 1, 0, 0x02 }); F.idle(10) end
local function setFlag(id) runScript({ 0x29, id & 0xFF, id >> 8, 0x02 }); F.idle(10) end
local function setVar(id, v) F.w16(F.sb1() + S.SaveBlock1.vars + (id - 0x4000) * 2, v) end
local function register(id) F.w16(F.sb1() + S.SaveBlock1.registeredItem, id) end
local function instantText()
  local a = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(a, (F.r16(a) & ~7) | 3)
end

local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function awaitControl(budget)
  local steady = 0
  for i = 1, budget or 900 do
    if hasControl() then steady = steady + 1 else steady = 0 end
    if steady >= 20 then return true end
    emu.frameadvance()
    if i % 120 == 0 and F.reportCrash("await") then return false end
  end
  return false
end
-- Back out of any message with B until the field has control.
local function settle()
  for _ = 1, 40 do
    if awaitControl(40) then return true end
    F.press("B", 2); F.idle(10)
  end
  return hasControl()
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
-- warp g.n to (x,y); waitstate
local function warp(m, x, y)
  local b = { 0x39, m[1], m[2], 0xFF }
  le16(b, x); le16(b, y)
  b[#b + 1] = 0x27; b[#b + 1] = 0x02
  runScript(b)
  for _ = 1, 600 do
    F.idle(4)
    if F.reportCrash("warp") then return false end
    local px, py = F.pos()
    if mapIs(m) and px == x and py == y and hasControl() then F.idle(30); return settle() end
  end
  return false
end
-- One tile at the current speed (F.step's tail would carry a bike or a surfer a second tile).
local function move(dir)
  local x0, y0 = F.pos()
  local g0, m0 = F.grp(), F.mapn()
  for _ = 1, 40 do
    joypad.set({ [dir] = true }); emu.frameadvance()
    local x, y = F.pos()
    if x ~= x0 or y ~= y0 or F.grp() ~= g0 or F.mapn() ~= m0 then joypad.set({}); F.idle(24); return true end
  end
  joypad.set({})
  F.idle(10)
  return false
end
local function walk(dir, n) for _ = 1, n do if not move(dir) then return false end end return true end
local function holdUntil(dir, pred, frames)
  for _ = 1, frames or 120 do
    if pred() then break end
    joypad.set({ [dir] = true }); emu.frameadvance()
  end
  joypad.set({})
  return pred()
end

local function gridEntry(x, y)
  local w = F.r32(S.gBackupMapLayout)
  local p = F.r32(S.gBackupMapLayout + 8)
  if p < 0x02000000 then return 0x0FFF end
  return F.r16(p + 2 * ((y + 7) * w + (x + 7)))
end
local function walkable(x, y) return ((gridEntry(x, y) >> 10) & 3) == 0 end

local function followerObj()
  for i = 0, 15 do
    local o = S.gObjectEvents + i * S.ObjectEvent.stride
    if (F.r8(o) & 1) ~= 0 and F.r8(o + S.ObjectEvent.localId) == FOLLOWER then return o end
  end
end
local function folState()
  local o = followerObj()
  if not o then return nil end
  local gfx = F.r16(o + S.ObjectEvent.graphicsId)
  return { species = (gfx & OBJ_EVENT_MON) ~= 0 and (gfx & 0x0FFF) or -1,
           visible = ((F.r8(o + 1) >> 5) & 1) == 0,
           x = F.rs16(o + 0x10) - 7, y = F.rs16(o + 0x12) - 7 }
end
local function folStr(f)
  if not f then return "none" end
  return string.format("%d %s@(%d,%d)", f.species, f.visible and "shown" or "hidden", f.x, f.y)
end

-- The Surf and flight mounts are sprites made from the mount's overworld graphics; Pelipper's
-- follower object (hidden while the player rides) draws from the same frame images.
local function spriteAt(id) return S.gSprites + id * S.Sprite.stride end
local function mountDrawsPelipper()
  local o = followerObj()
  if not o then return false, "no follower object" end
  local own = F.r8(o + 0x23)
  local images = F.r32(spriteAt(own) + 0x0C)
  local hits = 0
  for i = 0, S.Sprite.count - 1 do
    local a = spriteAt(i)
    if i ~= own and (F.r16(a + S.Sprite.inUse) & 1) == 1 and F.r32(a + 0x0C) == images then hits = hits + 1 end
  end
  return hits > 0, string.format("sprites drawing Pelipper besides the follower: %d", hits)
end

local function menuMax() return F.rs8(S.sMenu + S.Menu.maxCursorPos) end
local function partyFollow(slot, tag)
  settle()
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_PARTY) then return false end
  F.press("A", 2); F.idle(90)
  if F.cb2() ~= (S.CB2_UpdatePartyMenu & ~1) then return false end
  for _ = 1, slot do F.press("Down", 2); F.idle(12) end
  F.press("A", 2); F.idle(40)
  -- Follow sits just above Cancel, below however many field moves the Pokemon lists
  for _ = 1, 12 do
    if F.mcur() == menuMax() - 1 then break end
    F.press("Down", 2); F.idle(12)
  end
  F.shot(tag .. "_follow_row")
  F.press("A", 2); F.idle(60)
  F.press("A", 2); F.idle(40)
  for _ = 1, 4 do
    F.press("B", 2); F.idle(60)
    if F.ow() then break end
  end
  return settle()
end

-- Pelipper is the follower, out, one tile from the player, on a walkable tile, still the choice.
local function pelipperFollows(tag, what)
  F.idle(30)
  local f = folState()
  local x, y = F.pos()
  local beside = f ~= nil and math.abs(f.x - x) + math.abs(f.y - y) == 1
  local onFloor = f ~= nil and walkable(f.x, f.y)
  F.shot(tag)
  return F.check(tag .. ": " .. what, f ~= nil and f.species == SPECIES_PELIPPER and f.visible and beside
    and onFloor and followerSlot() == 4, string.format("follower=%s player=(%d,%d) floor=%s slot=%d avatar=%02X party=%s %s",
      folStr(f), x, y, tostring(onFloor), followerSlot(), avatar(), partyList(), where()))
end
-- No follower walking while the player rides, swims or flies; still Pelipper underneath.
local function pelipperAway(tag, what)
  F.idle(20)
  local f = folState()
  F.shot(tag)
  return F.check(tag .. ": " .. what, (f == nil or (not f.visible and f.species == SPECIES_PELIPPER))
    and followerSlot() == 4, string.format("follower=%s slot=%d avatar=%02X %s", folStr(f), followerSlot(), avatar(), where()))
end

local function case(tag, body)
  if ONLY and ONLY ~= tag then return end
  F.L("== " .. tag .. " ==")
  local ok, err = pcall(body)
  if not ok then F.check(tag .. ": ran without a Lua error", false, tostring(err)) end
  if F.reportCrash(tag) then F.check(tag .. ": no crash screen", false) end
end

F.run(function()
  if not F.boot(HUB[1]) then F.check("boot to the hub", false); F.finish(); return end
  instantText()
  createMon(SPECIES_CATERPIE, 20, { MOVE_TACKLE })
  createMon(SPECIES_PSYDUCK, 40, { MOVE_SURF, MOVE_DIVE })
  createMon(SPECIES_PIDGEY, 40, { MOVE_FLY })
  createMon(SPECIES_PELIPPER, 40, { MOVE_SURF, MOVE_FLY, MOVE_DIVE })
  for _, id in ipairs(TOOLS) do addItem(id) end
  addItem(ITEM_MACH_BIKE); addItem(ITEM_SKY_CHARM); addItem(ITEM_HUB_PASS)
  setFlag(FLAG_SYS_POKEMON_GET)
  setFlag(FLAG_JOHTO_BADGE_5)
  setVar(VAR_REPEL_STEP_COUNT, 9999)
  F.dbg(); F.idle(30); F.bOut(4); F.idle(30)
  settle()
  F.check("setup: Caterpie, Psyduck, Pidgey, Pelipper", count() == 4 and species(3) == SPECIES_PELIPPER, "party=" .. partyList())
  F.check("Follow chosen on Pelipper with the party menu", partyFollow(3, "choose") and followerSlot() == 4,
    "slot=" .. followerSlot())

  case("bike", function()
    F.check("bike: on Route 102", warp(ROUTE102, 24, 10), where())
    walk("Up", 1); walk("Down", 1)
    pelipperFollows("bike_before", "setup: Pelipper follows on foot")
    register(ITEM_MACH_BIKE)
    F.press("Select", 2); settle()
    F.check("bike: on the Mach Bike", (avatar() & AVATAR_MACH) ~= 0, string.format("avatar=%02X", avatar()))
    walk("Left", 3)
    pelipperAway("bike_riding", "Pelipper is in its ball while the player rides")
    F.press("Select", 2); settle()
    F.check("bike: off the bike", (avatar() & AVATAR_ON_FOOT) ~= 0, string.format("avatar=%02X", avatar()))
    walk("Right", 2)
    pelipperFollows("bike_off", "Pelipper comes back out on foot")
  end)

  case("ledge", function()
    F.check("ledge: north of Route 102's ledge", warp(ROUTE102, 21, 4), where())
    walk("Down", 1)
    pelipperFollows("ledge_top", "setup: Pelipper follows above the ledge")
    local _, y0 = F.pos()
    holdUntil("Down", function() return select(2, F.pos()) >= y0 + 2 end, 90)
    F.idle(40)
    local _, y1 = F.pos()
    F.check("ledge: jumped south", y1 == y0 + 2, string.format("y %d -> %d", y0, y1))
    F.shot("ledge_landed")
    walk("Down", 1)
    pelipperFollows("ledge", "Pelipper follows down the ledge")
  end)

  case("elevator", function()
    local b = CELADON
    F.check("elevator: below the store's elevator door", warp({ b.g, b.base }, b.door[1], b.door[2] + 1), where())
    walk("Left", 1); walk("Right", 1)
    pelipperFollows("elevator_1f", "setup: Pelipper follows in the store")
    holdUntil("Up", function() return F.mapn() == b.elev end, 120)
    F.check("elevator: walked into the elevator", F.mapn() == b.elev and awaitControl(900), where())
    F.check("elevator: reaches the panel", F.leg(b.panel[1], b.panel[2]), where())
    pelipperFollows("elevator_in", "Pelipper follows into the elevator")
    F.face("Up")
    F.w8(S.sMenu + S.Menu.maxCursorPos, 0)
    F.press("A", 2)
    local opened = false
    for i = 1, 900 do
      if menuMax() == b.cancel then opened = true; break end
      if i % 30 == 0 then F.press("A", 2) else F.idle(1) end
    end
    F.check("elevator: floor list opens", opened, where())
    for _ = 1, 8 do if F.mcur() == 0 then break end; F.press("Up", 2); F.idle(6) end
    F.press("A", 2)
    local shotRide = false
    for i = 1, 2400 do
      if i == 60 and not shotRide then F.shot("elevator_riding"); shotRide = true end
      if i > 60 and awaitControl(20) then break end
      emu.frameadvance()
    end
    F.check("elevator: the ride ends with control", hasControl(), where())
    pelipperFollows("elevator_rode", "Pelipper stands beside the player after the ride")
    F.check("elevator: reaches the exit", F.leg(b.exit[1], b.exit[2]), where())
    holdUntil("Down", function() return F.mapn() ~= b.elev end, 120)
    F.check("elevator: out on 5F", F.mapn() == b.top and awaitControl(900), where())
    walk("Down", 1); walk("Left", 1)
    pelipperFollows("elevator_5f", "Pelipper follows out on 5F")
  end)

  case("gate", function()
    F.check("gate: inside the Route 16 gate", warp(GATE16, 10, 12), where())
    F.check("gate: walk west to the counter line", F.leg(3, 12), where())
    pelipperFollows("gate_in", "Pelipper follows in the gate")
    holdUntil("Left", function() return mapIs(ROUTE16) end, 200)
    F.check("gate: out on the Cycling Road", mapIs(ROUTE16) and awaitControl(900), where())
    F.idle(30)
    F.check("gate: the road put the player on the bike", (avatar() & (AVATAR_MACH | AVATAR_ACRO)) ~= 0,
      string.format("avatar=%02X", avatar()))
    walk("Left", 1)
    pelipperAway("gate_road", "Pelipper is in its ball on the road")
    holdUntil("Right", function() return mapIs(GATE16) end, 200)
    F.check("gate: back into the gate", mapIs(GATE16) and awaitControl(900), where())
    -- the gate allows cycling (FRLG's allow_cycling), so the player rides on inside it
    F.check("gate: ride east across the gate", F.leg(9, 12), where())
    pelipperAway("gate_ride_back", "Pelipper stays in its ball while the player rides in the gate")
    register(ITEM_MACH_BIKE)
    F.press("Select", 2); settle()
    F.check("gate: off the bike in the gate", (avatar() & AVATAR_ON_FOOT) ~= 0, string.format("avatar=%02X", avatar()))
    walk("Left", 2)
    pelipperFollows("gate_back", "Pelipper comes back out in the gate")
  end)

  case("surf", function()
    F.check("surf: on Route 32's shore", warp(ROUTE32, 25, 44), where())
    walk("Up", 1); walk("Down", 1)
    pelipperFollows("surf_shore", "setup: Pelipper follows on the shore")
    local drawn, why = mountDrawsPelipper()
    F.check("surf: control, no sprite but the follower draws Pelipper on foot", not drawn, why)
    F.face("Right")
    local mounted = false
    for i = 1, 900 do
      if (avatar() & AVATAR_SURFING) ~= 0 and hasControl() then mounted = true; break end
      if i % 20 == 0 then F.press("A", 2) else F.idle(1) end
    end
    F.check("surf: surfing", mounted, string.format("avatar=%02X", avatar()))
    walk("Right", 2)
    pelipperAway("surf_riding", "Pelipper is not walking on the water")
    F.check("surf: the chosen Pelipper is the Surf mount", mountDrawsPelipper())
    for _ = 1, 5 do
      if (avatar() & AVATAR_ON_FOOT) ~= 0 then break end
      move("Left")
    end
    F.idle(30)
    F.check("surf: back on land", (avatar() & AVATAR_ON_FOOT) ~= 0, string.format("avatar=%02X %s", avatar(), where()))
    walk("Left", 2)
    pelipperFollows("surf_land", "Pelipper follows after Surf")
  end)

  case("dive", function()
    F.check("dive: on Route 124's deep water", warp(ROUTE124, 10, 5) and (avatar() & AVATAR_SURFING) ~= 0,
      where() .. string.format(" avatar=%02X", avatar()))
    for i = 1, 1200 do
      if (avatar() & AVATAR_UNDERWATER) ~= 0 and hasControl() then break end
      if i % 20 == 0 then F.press("A", 2) else F.idle(1) end
    end
    F.check("dive: under water", (avatar() & AVATAR_UNDERWATER) ~= 0, where())
    walk("Left", 1)
    pelipperAway("dive_under", "no follower under water")
    F.press("B", 2)
    for i = 1, 1200 do
      if (avatar() & AVATAR_SURFING) ~= 0 and hasControl() then break end
      if i % 20 == 0 then F.press("A", 2) else F.idle(1) end
    end
    F.check("dive: surfaced", (avatar() & AVATAR_SURFING) ~= 0 and mapIs(ROUTE124), where())
    pelipperAway("dive_surfaced", "no follower on the water after surfacing")
    F.check("dive: the chosen Pelipper carries the player up", mountDrawsPelipper())
  end)

  case("sky", function()
    F.check("sky: on Olivine's pier", warp(OLIVINE, 19, 66), where())
    walk("Up", 1); walk("Down", 1)
    pelipperFollows("sky_pier", "setup: Pelipper follows on the pier")
    register(ITEM_SKY_CHARM)
    F.press("Select", 2); F.idle(150); settle()
    F.check("sky: flying", flying(), where())
    walk("Up", 14); walk("Right", 20)
    local x, y = F.pos()
    F.check("sky: over the yard", flying() and x == 39 and y == 52, where())
    pelipperAway("sky_flying", "Pelipper is not walking below the flight")
    F.check("sky: the chosen Pelipper is the flight mount", mountDrawsPelipper())
    F.press("Select", 2); F.idle(150); settle()
    F.check("sky: landed", not flying(), where())
    walk("Up", 1); walk("Left", 1)
    pelipperFollows("sky_landed", "Pelipper follows after the landing")
  end)

  case("hub", function()
    if not mapIs(OLIVINE) then warp(OLIVINE, 38, 51) end
    local arrived = false
    for _ = 1, 3 do
      settle()
      register(ITEM_HUB_PASS)
      F.press("Select", 2); F.idle(90)
      for _ = 1, 40 do
        if scriptMenuActive() then break end
        F.press("A", 2); F.idle(20)
      end
      if scriptMenuActive() then
        -- the confirm opens on No
        F.idle(12)
        for _ = 1, 4 do if F.mcur() == 0 then break end; F.press("Up", 2); F.idle(12) end
        F.shot("hub_confirm")
        F.press("A", 2)
        for _ = 1, 300 do
          if F.grp() == HUB[1] and F.ow() then arrived = true; break end
          F.press("A", 2); F.idle(14)
        end
      end
      if arrived then break end
    end
    F.check("hub: the Hub Pass lands in the hub", arrived and awaitControl(900), where())
    local moved = 0
    for _, d in ipairs({ "Down", "Down", "Left", "Right", "Up" }) do
      if moved >= 2 then break end
      if move(d) then moved = moved + 1 end
    end
    pelipperFollows("hub", "Pelipper follows in the hub")
  end)

  F.L("frames used: " .. emu.framecount())
  F.check("no crash", not F.crashScreen())
  F.finish()
end)
