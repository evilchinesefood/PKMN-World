-- Every Battle Frontier facility entered on a Kanto or Johto campaign.
--
-- The hub's Frontier attendant deliberately makes no region claim: it warps to the reception gate
-- without touching SaveBlock2.currentRegion, so a Kanto or Johto player keeps their campaign while
-- standing on maps whose MAPSEC reads as Hoenn. Stress passes 15 and 16 found eight bugs of that
-- class in code that keyed on GetCurrentRegion() where it meant GetActiveRegion(). The facility
-- code itself (battle_tower.c, battle_dome.c, battle_palace/arena/factory/pike, battle_pyramid.c,
-- frontier_util.c) names no region at all, so what this suite watches is the shared field and menu
-- layer the facilities sit on.
--
-- The player crosses into the region through its hub attendant with real input (talk, YES), which
-- is what sets the campaign, and is then driven through all seven facility lobbies plus the
-- Ranking Hall, the Exchange Service Corner, the Mart, the Pokemon Center and the reception gate.
-- At each lobby the player walks to the facility's own attendant and talks with real input: a
-- one-Pokemon party is ineligible everywhere, so each facility answers with its refusal. Every
-- stop asserts the campaign region is unchanged, control comes back, the field is walkable and no
-- crash screen is up, and screenshots the box so the text can be read.
--
-- The case tours the Frontier on the Kanto campaign, then soft resets and starts a second game
-- from the title menu's NEW GAME to tour it again on the Johto campaign.
-- PW_CASE_NAME (or --case-name) FrontierCampaignTourKanto / ...Johto narrows a manual run to one.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/FrontierCampaignTour.lua <rom.gba>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local CASE = os.getenv("PW_CASE_NAME") or "FrontierCampaignTour"
local F = require("lib").new(S, CASE)

local HUB = 100
local FRONTIER = 26
local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local FLAG_SYS_POKEMON_GET = 0x948
local SPECIES_MUDKIP = 258

local REGIONS = {
  { tag = "kanto", id = 1, x = 11 },
  { tag = "johto", id = 2, x = 16 },
}
local ONLY = CASE:match("^FrontierCampaignTour(%u%l+)$")
if ONLY then ONLY = ONLY:lower() end

-- Each stop: map number in group 26, the warp to arrive by, and, for a facility lobby, the route
-- from that warp to the tile below its own attendant (attendant coords from the maps' map.json;
-- an attendant stands behind a counter, so the approach is the tile below it, faced Up).
local STOPS = {
  { tag = "tower",     map = 5,  warp = 0, route = { { 6, 9 }, { 6, 6 } } },
  { tag = "dome",      map = 18, warp = 0, route = { { 11, 11 }, { 5, 11 } } },
  { tag = "palace",    map = 22, warp = 0, route = { { 5, 11 }, { 5, 7 } } },
  { tag = "pyramid",   map = 25, warp = 0, route = { { 7, 14 }, { 7, 13 } } },
  { tag = "arena",     map = 28, warp = 0, route = { { 7, 11 }, { 7, 8 } } },
  { tag = "factory",   map = 31, warp = 0, route = { { 9, 8 }, { 4, 8 } } },
  { tag = "pike",      map = 34, warp = 0, route = { { 5, 6 } } },
  { tag = "ranking",   map = 40, warp = 0 },
  { tag = "exchange",  map = 42, warp = 0 },
  { tag = "mart",      map = 55, warp = 0 },
  { tag = "pokecenter", map = 53, warp = 0 },
  { tag = "reception", map = 50, warp = 0 },
}

local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0
    and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function campaign() return F.r8(F.sb2() + S.SaveBlock2.currentRegion) end
local function digits(n) return n // 100 % 10, n // 10 % 10, n % 10 end

local function awaitControl(tag, budget)
  local calm = 0
  for i = 1, budget or 3000 do
    if F.reportCrash(tag) then return false end
    calm = hasControl() and calm + 1 or 0
    if calm >= 20 then return true end
    if calm == 0 and i % 30 == 0 then F.press("B", 2) else F.idle(1) end
  end
  F.shot(tag .. "_nocontrol")
  return hasControl()
end

local function runScript(bytes)
  local buf = S.gStringVar4 + 960
  for i, b in ipairs(bytes) do F.w8(buf + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, buf)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
  for _ = 1, 200 do F.idle(4); if hasControl() then break end end
  F.idle(20)
end
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function setFlags(first, n)
  local b = {}
  for i = 0, n - 1 do b[#b + 1] = 0x29; le16(b, first + i) end
  b[#b + 1] = 0x02
  runScript(b)
end
local function instantText()
  local a = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(a, (F.r16(a) & ~7) | 3)
end

local function giveMon(species)
  local h, t, o = digits(species)
  F.dbg(); F.sel(3); F.sel(1); F.idle(20)
  F.spin(h, t, o); F.idle(20); F.spin(0, 3, 0); F.idle(60); F.bOut(4)
end

-- ensureFree probes Left/Right, which is useless in the one-tile doorways these lobbies have.
-- Any direction that lands a step proves the field is walkable.
local function walkable()
  for _, d in ipairs({ "Up", "Down", "Left", "Right" }) do
    if F.step(d) then return true end
  end
  return false
end

local function cross(r)
  if not F.check(r.tag .. ": walked to the hub attendant", F.leg(r.x, 3)) then return false end
  F.face("Up")
  F.press("A", 2)
  local asked = false
  for i = 1, 1200 do
    if F.grp() ~= HUB then break end
    if not asked and F.taskLive(S.Task_HandleYesNoInput) then
      asked = true; F.idle(10); F.press("A", 2)
    elseif i % 30 == 0 then F.press("A", 2) else F.idle(1) end
  end
  F.check(r.tag .. ": the attendant asked to board", asked)
  for _ = 1, 600 do if F.grp() ~= HUB then break end; F.idle(5) end
  if not F.check(r.tag .. ": the attendant sent the player across", F.grp() ~= HUB, where()) then return false end
  awaitControl(r.tag .. "_arrive", 6000)
  return F.check(r.tag .. ": the crossing set the campaign region", campaign() == r.id,
    "currentRegion=" .. campaign())
end

local function visit(r, stop)
  local tag = r.tag .. "_" .. stop.tag
  local mh, mt, mo = digits(stop.map)
  local wh, wt, wo = digits(stop.warp)
  if not F.check(tag .. ": warped in", F.warpTo(0, 2, 6, mh, mt, mo, wh, wt, wo, FRONTIER, stop.map, tag)) then
    return
  end
  F.check(tag .. ": control on arrival", awaitControl(tag .. "_arrive"))
  F.check(tag .. ": the Frontier keeps the campaign region", campaign() == r.id,
    "currentRegion=" .. campaign())
  F.shot(tag)

  if stop.route then
    if F.check(tag .. ": walked to the facility attendant", F.route(stop.route, tag), where()) then
      F.face("Up")
      F.w8(S.gStringVar4, 0xFF)
      F.press("A", 2)
      local said
      for _ = 1, 900 do
        F.idle(1)
        if F.r8(S.gStringVar4) ~= 0xFF then F.idle(30); said = true; break end
      end
      F.idle(30)
      F.shot(tag .. "_attendant")
      F.check(tag .. ": the attendant answered", said == true)
      -- Page out of whatever the facility opened without taking a challenge.
      for _ = 1, 30 do
        if hasControl() then break end
        F.press("B", 2); F.idle(30)
      end
      F.check(tag .. ": control returns after the attendant", awaitControl(tag .. "_talk", 4000))
      F.check(tag .. ": still in the lobby after the attendant", F.grp() == FRONTIER and F.mapn() == stop.map,
        where())
    end
  end

  F.check(tag .. ": the field is walkable", walkable(), where())
  F.check(tag .. ": no crash screen", not F.crashScreen())
end

-- The first tour leaves a save behind, so the second campaign is started the way a player would:
-- soft reset, then NEW GAME on the title menu (NewGameOverSave.lua drives the same menu).
local function softReset()
  for _ = 1, 8 do joypad.set({ A = true, B = true, Start = true, Select = true }); emu.frameadvance() end
  joypad.set({})
end

local function mainMenuTask()
  for i = 0, S.Task.count - 1 do
    local a = S.gTasks + i * S.Task.stride
    if F.r8(a + S.Task.isActive) ~= 0 and (F.r32(a + S.Task.func) & 0xFFFFFFFE) == S.Task_HandleMainMenuInput then
      return a + S.Task.data
    end
  end
end

local function pickNewGame()
  local d
  for f = 1, 20000 do
    d = mainMenuTask()
    if d then break end
    if f % 40 == 0 then F.press("Start", 2) else F.idle(1) end
  end
  if not d then return false, "no main menu" end
  F.idle(60)
  -- NEW GAME is the second row only when the menu also offers CONTINUE; with no save behind it
  -- (the tour never saves) row 1 is OPTION, and picking it leaves the run stuck in the options.
  local want = (F.r8(S.gSaveFileStatus) == 1) and 1 or 0
  for _ = 1, 6 do
    if F.rs16(d + 2) == want then break end
    F.press("Down", 2); F.idle(20)
  end
  F.shot("main_menu_new_game")
  if F.rs16(d + 2) ~= want then return false, "cursor " .. F.rs16(d + 2) .. " want " .. want end
  F.press("A", 2); F.idle(30)
  return true, "cursor " .. want
end

local function tour(r)
  instantText()
  setFlags(FLAG_SYS_POKEMON_GET, 2)
  giveMon(SPECIES_MUDKIP)
  awaitControl(r.tag .. "_setup")
  if not cross(r) then return false end
  -- The crossing boxes the party; one Pokemon is enough to be turned away everywhere.
  giveMon(SPECIES_MUDKIP)
  F.check(r.tag .. ": one Pokemon in the party", F.r8(S.gPartiesCount) == 1, "n=" .. F.r8(S.gPartiesCount))

  for _, stop in ipairs(STOPS) do
    F.L("== " .. r.tag .. " " .. stop.tag)
    visit(r, stop)
  end

  return F.check(r.tag .. ": the campaign region survived the whole tour", campaign() == r.id,
    "currentRegion=" .. campaign())
end

F.run(function()
  local first = true
  for _, r in ipairs(REGIONS) do
    if not ONLY or ONLY == r.tag then
      if not first then
        softReset(); F.idle(90)
        local picked, detail = pickNewGame()
        if not F.check(r.tag .. ": the title menu starts a new game over the last save", picked, detail) then
          F.finish(); return
        end
      end
      if not F.check(r.tag .. ": boots to the hub", F.boot(HUB)) then F.finish(); return end
      if not tour(r) then F.finish(); return end
      first = false
    end
  end
  F.check("no crash screen at the end", not F.crashScreen())
  F.L("frames " .. emu.framecount())
  F.finish()
end)
