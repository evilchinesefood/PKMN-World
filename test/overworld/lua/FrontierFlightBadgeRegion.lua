-- The badge that unlocks flight must be the campaign's, not the one belonging to the map underfoot.
--
-- Stress pass 15 fixed five readouts that keyed on GetCurrentRegion() (the region of the map the
-- player stands on) where they should have keyed on GetActiveRegion() (the campaign a hub gate
-- set): the save window's badge count (#1087), the item-refusal mentor line (#1088), the storage
-- PC owner (#1089), the Trainer Card's opening page (#1090) and the regional dex (#1081). The World
-- Transit hub and every Battle Frontier map are Hoenn maps, so GetCurrentRegion() reads REGION_HOENN
-- there whatever region the player is travelling.
--
-- src/field_move.c still keys the HM unlock gates on GetCurrentRegion(). Fly and Flash have no
-- QOL_FIELD_MOVES_ITEM_GATE fallback, so on a Frontier map a Kanto or Johto player is refused flight
-- against HOENN's badge bank, which their campaign never fills. Two entry points share the gate:
-- the party menu's FLY row (CursorCb_FieldMove -> IsFieldMoveUnlocked) and the SKY CHARM, the hub's
-- own free-flight key item (CanUseOverworldFlight -> IsFieldMoveUnlocked(FIELD_MOVE_FLY)).
--
-- The SKY CHARM is the oracle: one SELECT press, no destination picker, and its refusal is a
-- distinct line ("The SKY CHARM won't respond without this region's BADGE that commands the
-- skies."). For each region in turn the run crosses into it through the hub attendant with real
-- input, is given that region's badges up to and including its Fly badge, and presses SELECT on an
-- outdoor tile at home, where flight must start; the party menu's FLY row must open the fly map
-- there too. It returns to the hub, where 1F and 2F must refuse both (indoors, and the charm must
-- blame the roof rather than a badge), then walks to the hub's Frontier attendant, rides to the
-- reception gate with real input, steps out to Battle Frontier Outside West and tries both again:
-- the fly map must open and the charm must not name a BADGE. Hoenn is the control, since the
-- Frontier is a Hoenn map.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/FrontierFlightBadgeRegion.lua <rom.gba>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local CASE = os.getenv("PW_CASE_NAME") or "FrontierFlightBadgeRegion"
local F = require("lib").new(S, CASE)

local HUB = 100
local RECEPTION = { 26, 50 }
local FRONTIER_WEST = { 26, 4, 20, 5 }
local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local FLAG_SYS_POKEMON_GET = 0x948
local FLAG_HOENN_CHAMPION = 0xA4A
local ITEM_SKY_CHARM = 891
local SPECIES_PIDGEOT, MOVE_FLY = 18, 19
local USM_ICO_PARTY = 1

-- Each region, its hub attendant's x on the crest row, the first badge flag of its own bank and how
-- many badges reach that region's Fly badge (Kanto Thunder = 3rd, Johto Storm = 5th, Hoenn Feather
-- = 6th; sFieldMoveBadges in src/field_move.c), plus an outdoor tile at home.
-- All three in one boot. Hoenn, the control, goes first: the hub attendants take a different flow
-- once a campaign has been opened, and RegionalTravel_IsOpeningComplete calls a region open as soon
-- as it holds one badge, so playRegion empties all three badge banks before each crossing.
-- PW_FFB_REGION=<kanto|johto|hoenn> plays a single region for a local run.
local REGIONS = {
  { tag = "hoenn", id = 3, x = 21, badge0 = 0x94F, badges = 6, land = { 0, 10, 8, 11 } },
  { tag = "kanto", id = 1, x = 11, badge0 = 0xA4B, badges = 3, land = { 37, 0, 10, 9 } },
  { tag = "johto", id = 2, x = 16, badge0 = 0x63F8, badges = 5, land = { 75, 0, 13, 13 } },
}

local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0
    and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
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
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end
local function setFlags(first, n)
  local b = {}
  for i = 0, n - 1 do b[#b + 1] = 0x29; le16(b, first + i) end
  b[#b + 1] = 0x02
  runScript(b)
end
local function clearFlags(first, n)
  local b = {}
  for i = 0, n - 1 do b[#b + 1] = 0x2A; le16(b, first + i) end
  b[#b + 1] = 0x02
  runScript(b)
end
local function addItem(item, qty)
  local b = { 0x44 }; le16(b, item); le16(b, qty); b[#b + 1] = 0x02
  runScript(b)
end
local function createMon(species, level, move)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = 6
  le16(b, species); le16(b, level)
  le32(b, (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
  le16(b, move); le16(b, 0); le16(b, 0); le16(b, 0)
  b[#b + 1] = 0x02
  runScript(b)
end
local function instantText()
  local a = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(a, (F.r16(a) & ~7) | 3)
end
local function campaign() return F.r8(F.sb2() + S.SaveBlock2.currentRegion) end
local function flying() return F.r32(S.sFlightActive) ~= 0 end
local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end

local function decode(addr, max)
  local out = {}
  for i = 0, (max or 300) - 1 do
    local c = F.r8(addr + i)
    if c == 0xFF then break end
    if c == 0x00 or c == 0xFE or c == 0xFA or c == 0xFB then out[#out + 1] = " "
    elseif c >= 0xBB and c <= 0xD4 then out[#out + 1] = string.char(65 + c - 0xBB)
    elseif c >= 0xD5 and c <= 0xEE then out[#out + 1] = string.char(97 + c - 0xD5)
    elseif c >= 0xA1 and c <= 0xAA then out[#out + 1] = string.char(48 + c - 0xA1)
    elseif c == 0xAB then out[#out + 1] = "!"
    elseif c == 0xAD then out[#out + 1] = "."
    elseif c == 0xB4 then out[#out + 1] = "'"
    elseif c == 0xB8 then out[#out + 1] = ","
    elseif c == 0xF0 then out[#out + 1] = ":"
    else out[#out + 1] = "?" end
  end
  return (table.concat(out):gsub("%s+", " "))
end

local function awaitControl(tag, budget)
  local calm = 0
  for i = 1, budget or 3000 do
    calm = hasControl() and calm + 1 or 0
    if calm >= 20 then return true end
    if calm == 0 and i % 30 == 0 then F.press("B", 2) else F.idle(1) end
  end
  F.shot(tag .. "_nocontrol")
  return hasControl()
end

local function warpScript(g, n, x, y)
  local b = { 0x39, g, n, 0xFF }
  le16(b, x); le16(b, y); b[#b + 1] = 0x27; b[#b + 1] = 0x02
  runScript(b)
  for _ = 1, 400 do
    F.idle(4)
    if F.reportCrash("warp") then return false end
    if F.grp() == g and F.mapn() == n and F.ow() then return true end
  end
  F.L(string.format("  warp to %d.%d failed: at %s cb2=%08X", g, n, where(), F.cb2()))
  return false
end
local function toHub(tag)
  local ok = F.check(tag .. ": back on the hub crest", warpScript(HUB, 0, 16, 4))
  awaitControl(tag .. "_hub_arrive")
  return ok
end

-- Talk to a hub attendant on the crest row and answer YES; returns once the player has left.
local function talkAcross(tag, x, wantG, wantM)
  if not F.check(tag .. ": walked to the attendant", F.leg(x, 3)) then return false end
  F.face("Up")
  F.press("A", 2)
  local asked = false
  for i = 1, 1500 do
    if wantG and F.grp() == wantG and F.mapn() == wantM then break end
    if not wantG and F.grp() ~= HUB then break end
    if not asked and F.taskLive(S.Task_HandleYesNoInput) then
      asked = true; F.idle(10); F.press("A", 2)
    elseif i % 30 == 0 then F.press("A", 2) else F.idle(1) end
  end
  for _ = 1, 600 do if F.grp() ~= HUB then break end; F.idle(5) end
  F.check(tag .. ": the attendant asked to board", asked)
  if not F.check(tag .. ": the attendant sent the player on", F.grp() ~= HUB, where()) then return false end
  F.check(tag .. ": control after the ride", awaitControl(tag .. "_arrive", 6000))
  F.L(string.format("  %s: landed at %s", tag, where()))
  return true
end

-- SELECT the registered SKY CHARM. Returns the message it printed (empty if it printed none) and
-- whether overworld flight is running afterwards.
local function skyCharm(tag)
  F.w16(F.sb1() + S.SaveBlock1.registeredItem, ITEM_SKY_CHARM)
  F.w8(S.gStringVar4, 0xFF)
  local wasFlying = flying()
  F.press("Select", 2)
  local text = ""
  for _ = 1, 300 do
    F.idle(1)
    if F.r8(S.gStringVar4) ~= 0xFF then F.idle(10); text = decode(S.gStringVar4); break end
    if flying() ~= wasFlying then break end
  end
  F.idle(60)
  local now = flying()
  F.shot(tag .. "_skycharm")
  F.L(string.format("  %s: SKY CHARM at %s said \"%s\"; flying %s -> %s", tag, where(), text,
    tostring(wasFlying), tostring(now)))
  for _ = 1, 10 do if hasControl() then break end; F.press("B", 2); F.idle(20) end
  F.check(tag .. ": control returns after the SKY CHARM", awaitControl(tag .. "_charm"))
  return text, now
end

local function inPartyMenu()
  local c = F.cb2()
  return c == S.CB2_UpdatePartyMenu or c == S.CB2_InitPartyMenu or c == S.CB2_PartyMenuFromStartMenu
end
local function inFlyMap()
  local c = F.cb2()
  return c == S.CB2_FlyMap or c == S.CB2_OpenFlyMap
end

-- Start > PARTY, A on the lead, Down onto the FLY row, A. The lead's only field move is FLY, and
-- SetPartyMonFieldSelectionActions lists the moves the mon knows before the ones it could learn, so
-- FLY is row 1 under SUMMARY. Returns whether the Fly map opened.
local function partyFly(tag)
  F.press("Start", 2); F.idle(60)
  if not F.check(tag .. ": the PARTY icon is on the Start menu", F.selectStartIcon(USM_ICO_PARTY)) then
    awaitControl(tag .. "_noparty"); return false
  end
  F.press("A", 2)
  for _ = 1, 300 do F.idle(1); if inPartyMenu() then break end end
  if not F.check(tag .. ": the party menu opens", inPartyMenu(), string.format("cb2=%08X", F.cb2())) then
    awaitControl(tag .. "_noparty2"); return false
  end
  F.idle(40)
  F.press("A", 2); F.idle(60)
  F.press("Down", 2); F.idle(25)
  F.shot(tag .. "_partyactions")
  F.press("A", 2)
  local opened = false
  for _ = 1, 300 do
    F.idle(2)
    if inFlyMap() then opened = true; break end
    if F.reportCrash(tag .. "_partyfly") then break end
  end
  F.idle(60)
  F.shot(tag .. "_partyfly")
  F.L(string.format("  %s: FLY from the party menu at %s: fly map %s", tag, where(), tostring(opened)))
  for _ = 1, 30 do if hasControl() then break end; F.press("B", 2); F.idle(25) end
  F.check(tag .. ": control returns after the party menu", awaitControl(tag .. "_party"))
  return opened
end

-- Put the player back on the ground so the next warp starts from a normal field state. Best effort:
-- CanLandOverworldFlight refuses a tile with a pending coord script, which some Frontier tiles have,
-- and the warp that follows resets the flight state anyway.
local function landIfFlying(tag)
  if not flying() then return end
  skyCharm(tag .. "_land")
  F.L(string.format("  %s: still flying after the landing attempt: %s", tag, tostring(flying())))
end

local function playRegion(r)
  F.L("== " .. r.tag)
  -- Every region starts from an empty badge bank, so the hub gate sees the same unopened campaign
  -- each time (RegionalTravel_IsOpeningComplete calls a region open as soon as it holds one badge).
  for _, o in ipairs(REGIONS) do clearFlags(o.badge0, 8) end
  if not toHub(r.tag .. "_go") then return end
  if not talkAcross(r.tag, r.x, nil, nil) then return end
  if not F.check(r.tag .. ": the crossing set the campaign region", campaign() == r.id,
      "currentRegion=" .. campaign()) then return end
  setFlags(r.badge0, r.badges)
  -- The gate banks the whole party on a cross (DepositPartyToPC), so the flier is handed over on
  -- the other side; with an empty party the Start menu has no PARTY icon at all.
  createMon(SPECIES_PIDGEOT, 50, MOVE_FLY)
  awaitControl(r.tag .. "_flags")

  -- Control: at home, with that region's Fly badge, the charm must lift the player off the ground.
  local l = r.land
  if F.check(r.tag .. ": on an outdoor tile at home", warpScript(l[1], l[2], l[3], l[4])) then
    awaitControl(r.tag .. "_home")
    F.check(r.tag .. ": FLY from the party menu opens the fly map at home", partyFly(r.tag .. "_home"))
    local text, up = skyCharm(r.tag .. "_home")
    F.check(r.tag .. ": the SKY CHARM flies at home", up, text)
    F.check(r.tag .. ": no BADGE refusal at home", not text:find("BADGE", 1, true), text)
    landIfFlying(r.tag .. "_home")
  end

  -- Hub 1F and 2F are MAPSEC_WORLD_TRANSIT and MAP_TYPE_INDOOR, so Fly is refused there whatever the
  -- badges say. The refusal must still not be the missing-badge one, and control must come back.
  if not toHub(r.tag .. "_hub_go") then return end
  partyFly(r.tag .. "_hub1f")
  F.check(r.tag .. ": no fly map from the hub's 1F", not inFlyMap())
  if F.check(r.tag .. ": on the hub's 2F", warpScript(HUB, 1, 9, 9)) then
    awaitControl(r.tag .. "_hub2f")
    partyFly(r.tag .. "_hub2f")
    F.check(r.tag .. ": no fly map from the hub's 2F", not inFlyMap())
    local text = skyCharm(r.tag .. "_hub2f")
    F.check(r.tag .. ": the SKY CHARM blames the roof, not a BADGE, indoors",
      text:find("open sky", 1, true) ~= nil, text)
  end
  F.check(r.tag .. ": no crash screen in the hub", not F.crashScreen())

  -- The Frontier attendant stands at (4,3) and needs a Hoenn champion; it leaves the campaign alone.
  if not toHub(r.tag .. "_frontier_go") then return end
  if not F.check(r.tag .. ": walked to the Frontier attendant",
      F.route({ { 16, 4 }, { 4, 4 }, { 4, 3 } }, r.tag .. "_frontier_walk")) then return end
  F.face("Up")
  F.press("A", 2)
  local asked = false
  for i = 1, 1500 do
    if F.grp() == RECEPTION[1] and F.mapn() == RECEPTION[2] then break end
    if not asked and (F.taskLive(S.Task_HandleYesNoInput) or F.taskLive(S.Task_HandleMultichoiceInput)) then
      asked = true; F.idle(10); F.press("A", 2)
    elseif i % 30 == 0 then F.press("A", 2) else F.idle(1) end
  end
  if not F.check(r.tag .. ": the attendant sent the player to the reception gate",
      F.grp() == RECEPTION[1] and F.mapn() == RECEPTION[2], where()) then return end
  awaitControl(r.tag .. "_reception", 6000)
  F.check(r.tag .. ": the Frontier keeps the campaign region", campaign() == r.id,
    "currentRegion=" .. campaign())

  local w = FRONTIER_WEST
  if not F.check(r.tag .. ": outside the Frontier gate", warpScript(w[1], w[2], w[3], w[4])) then return end
  awaitControl(r.tag .. "_outside")
  F.check(r.tag .. ": FLY from the party menu opens the fly map on the Frontier",
    partyFly(r.tag .. "_frontier"))
  local text, up = skyCharm(r.tag .. "_frontier")
  F.check(r.tag .. ": the SKY CHARM does not blame a missing BADGE on the Frontier",
    not text:find("BADGE", 1, true), text)
  F.check(r.tag .. ": the SKY CHARM flies on the Frontier", up, text)
  landIfFlying(r.tag .. "_frontier")
  F.check(r.tag .. ": no crash screen on the Frontier", not F.crashScreen())
end

F.run(function()
  if not F.check("boots to the hub", F.boot(HUB)) then F.finish(); return end
  instantText()
  setFlags(FLAG_SYS_POKEMON_GET, 1)
  setFlags(FLAG_HOENN_CHAMPION, 1)
  createMon(SPECIES_PIDGEOT, 50, MOVE_FLY)
  addItem(ITEM_SKY_CHARM, 1)
  awaitControl("setup")

  local only = os.getenv("PW_FFB_REGION")
  for _, r in ipairs(REGIONS) do
    if not only or r.tag == only then playRegion(r) end
  end

  F.check("control at the end", awaitControl("end"))
  F.check("no crash screen", not F.crashScreen())
  F.L("frames " .. emu.framecount())
  F.finish()
end)
