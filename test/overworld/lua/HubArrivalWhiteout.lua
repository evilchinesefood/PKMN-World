-- Whiting out after crossing a World Transit hub gate, in all three regions.
--
-- HEAL_LOCATION_REGION_HUB exists in src/data/heal_locations.json but nothing ever sets it: the
-- hub deliberately refuses to be a respawn (RegionHub/scripts.inc task 5a), and arms the
-- DESTINATION region's respawn on the cross instead (RegionHub_ScrEnterRegion ->
-- SetRegionArrivalRespawn). A cross that failed to re-arm would leave a whiteout teleporting the
-- player back to the region they just left, so each gate is crossed for real with the respawn
-- deliberately pointed at ANOTHER region first, and then the player is made to white out.
--
-- Scenarios (`PW_HUBWO_ONLY=<kanto|johto|hoenn>` runs one):
--   kanto - respawn poisoned to New Bark Town, cross the Kanto gate, white out.
--   johto - respawn poisoned to Littleroot bedroom, cross the Johto gate, white out.
--   hoenn - respawn poisoned to Pallet Town, cross the Hoenn gate, white out.
--
-- All three arrival respawns are the region's own player house, and all three are listed in
-- IsLastHealLocationPlayerHouse, so the whiteout cutscene must print "scurried back home" and not
-- "scurried to a POKeMON CENTER". The text is read out of gStringVar4 while the cutscene prints it.
--
-- The cross is real input: walk to the attendant, A, YES. The whiteout itself is the debug menu's
-- battle with the party zeroed, the same device WhiteoutEveryCenter uses, because no in-game
-- battle at the hub can white out (the Battle Net leader sim sets B_FLAG_NO_WHITEOUT) and the
-- question here is the respawn the cross armed, not how the faint happened.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/HubArrivalWhiteout.lua <rom>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "HubArrivalWhiteout")

local HUB_GROUP, HUB_MAP = 100, 0
local CONTEXT_SHUTDOWN = 2
local WARP_ID_NONE = 255
local HEAL_OFF = S.SaveBlock1.lastHealLocation
local PKMN_SIZE, OFF_HP, OFF_MAXHP = S.Pokemon.size, S.Pokemon.hp, S.Pokemon.maxHP
local BP_STRIDE, BP_HP = S.BattlePokemon.size, S.BattlePokemon.hp
local ROW_PARTY_MENU, ROW_SET, ROW_BATTLE = 2, 9, 10
local LANDING_BUDGET = 6000
local ONLY = os.getenv("PW_HUBWO_ONLY")

-- The three arrival respawns SetRegionArrivalRespawn can pick, from src/data/heal_locations.json.
-- `heal` is the heal-location warp itself (what lastHealLocation must equal), `land` is the map
-- the whiteout actually puts the player on (the respawn_map beside Mom).
local HOUSES = {
  pallet    = { heal = { g = 37, n = 0, x = 6, y = 8 },  land = { { 38, 0 } }, name = "Pallet Town" },
  new_bark  = { heal = { g = 75, n = 0, x = 20, y = 12 }, land = { { 76, 3 } }, name = "New Bark Town" },
  -- Hoenn is the one region whose hub arrival does NOT keep SetRegionArrivalRespawn's doorstep
  -- entry: RegionHub_EventScript_FirstVisitHoennMale overwrites it with the 2F bedroom the player
  -- is warped into, deliberately and with its reasoning written out in RegionHub/scripts.inc. The
  -- whiteout warp is then Mom on 1F, and the Littleroot clock scene walks the player back up to
  -- 2F before control returns, so both floors of the house are a correct landing.
  littleroot_2f = { heal = { g = 1, n = 1, x = 4, y = 2 }, land = { { 1, 0 }, { 1, 1 } },
                    name = "Brendan's bedroom in Littleroot Town" },
}

local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0
    and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function tapDown(n) for _ = 1, n do F.press("Down", 3); F.idle(16) end end
local function closeDbg() for _ = 1, 16 do F.press("B", 3); F.idle(20) end end

local function readLastHeal()
  local b = F.sb1() + HEAL_OFF
  return { g = F.r8(b), n = F.r8(b + 1), w = F.r8(b + 2), x = F.r16(b + 4), y = F.r16(b + 6) }
end
local function writeLastHeal(h)
  local b = F.sb1() + HEAL_OFF
  F.w8(b, h.g); F.w8(b + 1, h.n); F.w8(b + 2, WARP_ID_NONE)
  F.w16(b + 4, h.x); F.w16(b + 6, h.y)
end
local function sameHeal(a, h)
  return a.g == h.g and a.n == h.n and a.w == WARP_ID_NONE and a.x == h.x and a.y == h.y
end
local function fmtHeal(a) return string.format("%d/%d warp=%d (%d,%d)", a.g, a.n, a.w, a.x, a.y) end

local CH = { [0x00] = " ", [0x1B] = "e", [0xAB] = "!", [0xAC] = "?", [0xAD] = ".", [0xAE] = "-",
             [0xB0] = "...", [0xB8] = ",", [0xB4] = "'", [0xFE] = " ", [0xFA] = " ", [0xFB] = " " }
for i = 0, 25 do CH[0xBB + i] = string.char(65 + i); CH[0xD5 + i] = string.char(97 + i) end
for i = 0, 9 do CH[0xA1 + i] = string.char(48 + i) end
local function text()
  local t = {}
  for i = 0, 300 do
    local c = F.r8(S.gStringVar4 + i)
    if c == 0xFF then break end
    t[#t + 1] = CH[c] or "#"
  end
  return (table.concat(t):gsub("%s+", " "))
end

local function setParty()
  F.dbg(); F.idle(60)
  tapDown(ROW_PARTY_MENU); F.press("A", 3); F.idle(60)
  tapDown(ROW_SET); F.press("A", 3); F.idle(180)
  closeDbg()
  return F.r8(S.gPartiesCount)
end

local function partyHealed()
  local n = F.r8(S.gPartiesCount)
  for i = 0, n - 1 do
    local b = S.gParties + i * PKMN_SIZE
    if F.r16(b + OFF_HP) ~= F.r16(b + OFF_MAXHP) then return false end
  end
  return n > 0
end

-- ------------------------------------------------------------------- the gate cross (real input)

local ATTENDANTS = { kanto = { 11, 2 }, johto = { 16, 2 }, hoenn = { 21, 2 } }

local function crossGate(region, tag)
  local a = ATTENDANTS[region]
  if not F.leg(a[1], a[2] + 1) then
    F.L(string.format("  %s: walk to the attendant stopped at %s", tag, where())); return false
  end
  F.face("Up"); F.idle(20)
  F.press("A", 2)
  -- Page the attendant slowly and watch every frame, so no A lands on the Yes/No itself.
  for i = 1, 900 do
    if F.taskLive(S.Task_HandleYesNoInput) then break end
    if F.grp() ~= HUB_GROUP then break end
    if i % 30 == 0 then F.press("A", 2) else F.idle(1) end
  end
  if F.taskLive(S.Task_HandleYesNoInput) then
    F.idle(10) -- the Yes/No ignores its first five frames
    F.press("A", 2) -- YES rests first
  end
  -- The cross boxes the party and warps; page anything that follows until the map changes.
  for i = 1, 2400 do
    if F.grp() ~= HUB_GROUP then break end
    if i % 30 == 0 then F.press("A", 2) else F.idle(1) end
  end
  for i = 1, 2400 do
    if i % 60 == 0 and F.reportCrash(tag) then return false end
    if hasControl() and F.grp() ~= HUB_GROUP then return true end
    if i % 40 == 0 then F.press("B", 2) else F.idle(1) end
  end
  return false
end

-- ------------------------------------------------------------------------------- the whiteout

local function faintIntoWhiteout(tag)
  F.dbg(); F.idle(60)
  tapDown(ROW_PARTY_MENU); F.press("A", 3); F.idle(60)
  tapDown(ROW_BATTLE); F.press("A", 3); F.idle(30)
  local inBattle = false
  for _ = 1, 600 do
    F.idle(4)
    if not F.ow() then inBattle = true; break end
  end
  if not inBattle then return false, "debug battle never started" end
  F.idle(240)
  for i = 0, 5 do
    local b = S.gParties + i * PKMN_SIZE
    if F.r16(b + OFF_MAXHP) ~= 0 then F.w16(b + OFF_HP, 0) end
  end
  for i = 0, 3 do F.w16(S.gBattleMons + i * BP_STRIDE + BP_HP, 0) end
  return true
end

-- The cutscene prints its recovery line into gStringVar4; collect whatever shows up there between
-- the faint and control coming back, so the assertion reads the game's own words.
local function waitLanding(tag)
  local leftField, said = false, {}
  local seen = {}
  for f = 1, LANDING_BUDGET do
    local t = text()
    if t ~= "" and not seen[t] then seen[t] = true; said[#said + 1] = t end
    if f % 20 == 0 then F.press(leftField and F.ow() and "B" or "A", 2) else F.idle(1) end
    if f % 60 == 0 and F.reportCrash(tag) then return false, said, "crash screen" end
    if not F.ow() then leftField = true end
    if leftField and F.ow() and f % 10 == 0 and hasControl() then
      F.idle(30)
      if hasControl() then return true, said, f end
    end
  end
  return false, said, string.format("no control after %d frames at %s", LANDING_BUDGET, where())
end

local function scenario(region, poison, want)
  local tag = region
  -- Back to the hub between scenarios. gCurrentRegion is unchanged by the warp, so the next gate
  -- is still a real cross.
  if F.grp() ~= HUB_GROUP or F.mapn() ~= HUB_MAP then
    if not F.check(tag .. ": back at the hub",
      F.warpTo(1, 0, 0, 0, 0, 0, 0, 0, 0, HUB_GROUP, HUB_MAP, tag .. "_hub"), where()) then return end
    F.idle(90)
  end
  for _ = 1, 40 do if hasControl() then break end F.press("B", 2); F.idle(15) end

  writeLastHeal(poison.heal)
  F.check(tag .. ": the respawn starts in another region (" .. poison.name .. ")",
    sameHeal(readLastHeal(), poison.heal), fmtHeal(readLastHeal()))

  if not F.check(tag .. ": the gate cross arrives in the region", crossGate(region, tag), where()) then
    F.shot(tag .. "_crossfail"); return
  end
  F.L("  " .. tag .. ": arrived at " .. where())
  F.shot(tag .. "_arrived")

  local got = readLastHeal()
  F.check(tag .. ": the cross re-armed the respawn to " .. want.name, sameHeal(got, want.heal),
    "got " .. fmtHeal(got) .. " want " .. fmtHeal({ g = want.heal.g, n = want.heal.n, w = WARP_ID_NONE,
      x = want.heal.x, y = want.heal.y }))
  F.check(tag .. ": the respawn is not the hub", not (got.g == HUB_GROUP and got.n == HUB_MAP),
    fmtHeal(got))

  -- The cross boxes the carried party, so take a fresh one before fainting it.
  F.check(tag .. ": a party to faint", setParty() > 0, "count=" .. F.r8(S.gPartiesCount))
  local ok, why = faintIntoWhiteout(tag)
  if not F.check(tag .. ": the party fainted into a whiteout", ok, tostring(why)) then return end
  local landed, said, detail = waitLanding(tag)
  for _, t in ipairs(said) do F.L("  " .. tag .. " text: " .. t) end
  F.shot(tag .. "_landed")
  F.check(tag .. ": control returns after the whiteout", landed, tostring(detail))
  local onHouse = false
  local wantList = {}
  for _, m in ipairs(want.land) do
    wantList[#wantList + 1] = m[1] .. "/" .. m[2]
    if F.grp() == m[1] and F.mapn() == m[2] then onHouse = true end
  end
  F.check(tag .. ": the whiteout lands in " .. want.name, onHouse,
    string.format("at %s, want %s", where(), table.concat(wantList, " or ")))
  local home, center
  for _, t in ipairs(said) do
    if t:find("scurried back home", 1, true) then home = t end
    if t:find("scurried to a POKeMON CENTER", 1, true) then center = t end
  end
  F.check(tag .. ": the cutscene says the player went home, not to a Center",
    home ~= nil and center == nil, tostring(home or center))
  F.check(tag .. ": the party is healed", partyHealed())
end

F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot to the hub", false); F.finish(); return end
  F.idle(40)
  F.w8(F.sb2() + S.SaveBlock2.playerGender, 0) -- Hoenn's arrival respawn is gendered
  local SCENARIOS = {
    { "kanto", HOUSES.new_bark, HOUSES.pallet },
    { "johto", HOUSES.littleroot_2f, HOUSES.new_bark },
    { "hoenn", HOUSES.pallet, HOUSES.littleroot_2f },
  }
  for _, sc in ipairs(SCENARIOS) do
    if not ONLY or ONLY == sc[1] then scenario(sc[1], sc[2], sc[3]) end
  end
  F.check("no crash", not F.crashScreen())
  F.finish()
end)
