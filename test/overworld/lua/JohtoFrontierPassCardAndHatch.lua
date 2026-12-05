-- A Johto champion standing on the Battle Frontier: the Trainer Card behind the FRONTIER PASS, a
-- key item refused there, and an Egg hatched in Artisan Cave.
--
-- Every Battle Frontier map is MAPSEC_BATTLE_FRONTIER and Artisan Cave is MAPSEC_ARTISAN_CAVE, so
-- GetCurrentRegion() reads HOENN on all of them while the campaign, GetActiveRegion(), is whatever
-- hub gate the player last crossed. Stress passes 15 and 16 fixed eight readouts of that class, but
-- the arms they played were mostly Kanto's, and three readings on these maps were played by nobody:
--
--   * The Trainer Card. Pass 16's HubCampaignRegionText deliberately skips the card at the Frontier,
--     because the first visit hands over the FRONTIER PASS and the Start menu's TRAINER icon then
--     opens the pass instead of the card (src/unbound_start_menu.c, as in vanilla Emerald). The card
--     is still there, behind the pass's own CARD area, and it opens on CardPageForRegion
--     (GetActiveRegion()) (src/trainer_card.c). Nothing had ever opened it from a Frontier map. The
--     page it opens on must hold the same badges as the page the same player gets in Johto.
--   * A key item refused on a Frontier floor tile. The advice line comes from
--     GetCannotUseItemAdviceText (src/item_use.c): OAK in Kanto, ELM in Johto, DAD in Hoenn. The rod
--     was played for Johto at the reception gate; the ESCAPE ROPE reaches the same helper down a
--     different gate (CanUseEscapeRopeOnCurrMap) and had not been.
--   * An Egg hatched off every region. AddHatchedMonToParty (src/egg_hatch.c) rebuilds the hatchling
--     with CreateMonWithIVs, which stamps MON_DATA_MET_LOCATION from the map underfoot, and flags the
--     species caught. Artisan Cave is two warps off the Frontier and reachable from any campaign, and
--     no suite had hatched anything there.
--
-- The champion is Johto's and only Johto's. The hub's Frontier attendant asks
-- RegionHub_ScrIsAnyRegionChampion, IsNRegionChampion(1), so one league is enough; every pass 15
-- and 16 suite that reached the Frontier set FLAG_HOENN_CHAMPION to get past it, which is a
-- configuration a Johto player need never be in. This case leaves that flag clear, so the Johto
-- clear alone has to open the gate and nothing downstream can be reading Hoenn's.
--
-- The player is made a Johto champion the way the game leaves one (the Johto badge bank in
-- SaveBlock3, FLAG_JOHTO_CHAMPION, FLAG_SYS_GAME_CLEAR) and crosses into Johto through the hub's
-- Johto attendant with real input, which is the only thing that sets the campaign. The card is read
-- in Johto first, as the control. The Frontier is reached through the hub's Frontier attendant, also
-- with real input, and the player then WALKS out of the reception gate's north door onto Battle
-- Frontier Outside West before reading anything, so the readouts are taken on an outdoor Frontier
-- map and not only in the gate the attendant drops them in.
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/JohtoFrontierPassCardAndHatch.lua <rom.gba>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "JohtoFrontierPassCardAndHatch")

local HUB = 100
local FRONTIER = 26
local MAP_RECEPTION, MAP_OUTSIDE_WEST = 50, 4
local ARTISAN_CAVE = { 24, 100, 10, 16 }   -- MAP_ARTISAN_CAVE_1F, the tile inside its Frontier door
local ICE_PATH = { 94, 7, 6, 8 }           -- MAP_ICE_PATH_1F, a floor tile inside its Route 44 door
local MAPSEC_SPECIAL_AREA, MAPSEC_ARTISAN_CAVE, MAPSEC_ICE_PATH = 192, 198, 254
local CHERRYGROVE = { 77, 0, 7, 6 }        -- the first Pokemon Center a Johto player uses
local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2

local REGION_JOHTO = 2
local JOHTO_ATTENDANT_X = 16
local FLAG_SYS_POKEMON_GET, FLAG_SYS_POKEDEX_GET = 0x948, 0x949
local FLAG_SYS_GAME_CLEAR = 0x94C
local FLAG_JOHTO_CHAMPION, FLAG_HOENN_CHAMPION = 0xA49, 0xA4A
local FLAG_JOHTO_BADGE_BASE = 0x63F8       -- FLAG_JOHTO_BADGE(0), include/constants/region_flags.h
local FLAG_SYS_FRONTIER_PASS = 0x9BA     -- SYSTEM_FLAGS + 0x72
local NUM_BADGES = 8
local USM_ICO_TRAINER = 5
local ITEM_ESCAPE_ROPE, ITEM_MACH_BIKE = 120, 707
local SPECIES_ZIGZAGOON, SPECIES_CHIKORITA, MOVE_TACKLE = 288, 152, 33
local PARTY_FLAGS_BYTE = 19                -- BoxPokemon flags: bit 1 hasSpecies, bit 2 isEgg
local PARTY_MENU_SLOT = 9                  -- struct PartyMenu + 9, as lib.lua's forced-switch driver reads it

-- ------------------------------------------------------------------ helpers

local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function campaign() return F.r8(F.sb2() + S.SaveBlock2.currentRegion) end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0
    and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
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

local SCRIPT_BUF = S.gStringVar4 + 960
local function runScript(bytes)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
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
local function callnative(fn)
  local b = { 0x23 }; le32(b, fn | 1); b[#b + 1] = 0x02
  runScript(b)
end
local function createMon(species, level)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = 6
  le16(b, species); le16(b, level)
  le32(b, (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
  le16(b, MOVE_TACKLE); le16(b, 0); le16(b, 0); le16(b, 0)
  b[#b + 1] = 0x02
  runScript(b)
end
local function addItem(item, qty)
  local b = { 0x44 }; le16(b, item); le16(b, qty); b[#b + 1] = 0x02
  runScript(b)
end
-- script `giveegg` (SCR_OP_GIVEEGG 0x7A), the command the daycare and the gift scripts use.
local function giveEgg(species)
  local b = { 0x7A }; le16(b, species); b[#b + 1] = 0x02
  runScript(b)
end
-- script `warp`, as the train, the Hub Pass and the other ways home use it.
local function warpScript(g, n, x, y, tag)
  local b = { 0x39, g, n, 0xFF }
  le16(b, x); le16(b, y); b[#b + 1] = 0x27; b[#b + 1] = 0x02
  runScript(b)
  for _ = 1, 500 do
    F.idle(4)
    if F.reportCrash("warp_" .. (tag or "")) then return false end
    if F.grp() == g and F.mapn() == n and F.ow() then return true end
  end
  F.L(string.format("  warp to %d.%d failed: at %s cb2=%08X", g, n, where(), F.cb2()))
  return false
end
local function instantText()
  local a = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(a, (F.r16(a) & ~7) | 3)
end
local function flagGet(id)
  if id >= 0x6000 then
    return (F.r8(F.sb3() + S.SaveBlock3.johtoFlags + (id - 0x6000) // 8) >> (id % 8)) & 1 == 1
  end
  return (F.r8(F.sb1() + S.SaveBlock1.flags + id // 8) >> (id % 8)) & 1 == 1
end
local function scriptMenuActive()
  return F.taskLive(S.Task_HandleYesNoInput) or F.taskLive(S.Task_HandleMultichoiceInput)
end
local function cb(addr) return F.cb2() == (addr & ~1) end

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

-- The Trainer Card's badge row is BG3 rows 15-16 from column 4 (RedrawBadgesForPage clears that
-- 24x2 block and draws the page's badges into it), so the count of non-blank cells there is the
-- badges the opening page shows. Same oracle as HubCampaignRegionText.
local function cardBadgeCells()
  local cnt = F.r16(0x0400000E)
  local base = 0x06000000 + ((cnt >> 8) & 0x1F) * 0x800
  local cells = 0
  for row = 15, 16 do
    for col = 4, 27 do
      if F.r16(base + (row * 32 + col) * 2) & 0x3FF ~= 0 then cells = cells + 1 end
    end
  end
  return cells
end

-- Start > TRAINER. Returns "card" or "pass" for whichever screen the icon opened, and the badge
-- cells if it reached the Trainer Card. With the FRONTIER PASS in the Bag the icon opens the pass,
-- and the card lives behind the pass's own CARD area, one step below MAP: press Down, then A.
local function trainerIcon(tag, viaPass)
  F.press("Start", 2); F.idle(60)
  if not F.check(tag .. ": the TRAINER icon is on the Start menu", F.selectStartIcon(USM_ICO_TRAINER)) then
    awaitControl(tag .. "_noicon"); return nil
  end
  F.press("A", 2)
  local opened
  for _ = 1, 400 do
    F.idle(2)
    if F.reportCrash(tag .. "_trainer") then return nil end
    if cb(S.CB2_TrainerCard) then opened = "card"; break end
    if cb(S.CB2_FrontierPass) then opened = "pass"; break end
  end
  if not F.check(tag .. ": the TRAINER icon opened a screen", opened ~= nil,
      string.format("cb2=%08X at %s", F.cb2(), where())) then
    awaitControl(tag .. "_nothing"); return nil
  end
  F.idle(150)
  F.shot(tag .. "_" .. opened)
  local result = { screen = opened }
  if opened == "pass" and viaPass then
    -- The pass's cursor is a free sprite, not a row list: Task_HandleFrontierPassInput moves it two
    -- pixels per held frame and only reads A on a frame the D-pad did not move it. On a Frontier map
    -- it starts at (176, 48), inside the MAP area; CARD is y 84 to 132 tested at the sprite's y + 5,
    -- so 28 held frames of Down put it at y 104, the middle of CARD (src/frontier_pass.c).
    F.press("Down", 28); F.idle(20)
    for _ = 1, 5 do
      if cb(S.CB2_TrainerCard) then break end
      F.press("A", 2)
      for _ = 1, 150 do F.idle(2); if cb(S.CB2_TrainerCard) then break end end
      if not cb(S.CB2_TrainerCard) then F.press("Down", 4); F.idle(20) end
    end
    if F.check(tag .. ": the FRONTIER PASS opens the Trainer Card behind it", cb(S.CB2_TrainerCard),
        string.format("cb2=%08X", F.cb2())) then
      F.idle(150)
      result.screen = "card"
      F.shot(tag .. "_card")
    end
  end
  if result.screen == "card" then
    result.cells = cardBadgeCells()
    F.L(string.format("  %s: Trainer Card badge cells=%d", tag, result.cells))
  end
  for _ = 1, 12 do
    if F.ow() then break end
    F.press("B", 2); F.idle(60)
  end
  F.check(tag .. ": control returns after the TRAINER icon", awaitControl(tag .. "_trainer_out"))
  return result
end

-- A key item on SELECT, pressed on a floor tile it cannot be used on: the refusal names the
-- campaign's own mentor.
local function keyItemAdvice(tag, item, name)
  F.w16(F.sb1() + S.SaveBlock1.registeredItem, item)
  F.w8(S.gStringVar4, 0xFF)
  F.face("Down")
  F.press("Select", 2)
  local text = ""
  for _ = 1, 300 do
    F.idle(1)
    if F.r8(S.gStringVar4) ~= 0xFF then F.idle(10); text = decode(S.gStringVar4); break end
  end
  F.shot(tag .. "_" .. name:lower():gsub("%s", ""))
  F.L(string.format("  %s: the %s says: %s", tag, name, text))
  F.check(tag .. ": control returns after the " .. name, awaitControl(tag .. "_" .. name:lower():gsub("%s", "")))
  return text
end

local function toHub(tag)
  local ok = F.check(tag .. ": back on the hub crest", warpScript(HUB, 0, 16, 4, tag))
  awaitControl(tag .. "_hub")
  return ok
end

-- Talk to the Johto hub attendant and board with YES; this is what sets the campaign.
local function crossToJohto()
  if not toHub("cross") then return false end
  if not F.check("walked to the Johto attendant", F.leg(JOHTO_ATTENDANT_X, 3)) then return false end
  F.face("Up")
  F.press("A", 2)
  local asked = false
  for i = 1, 1200 do
    if F.grp() ~= HUB then break end
    if not asked and F.taskLive(S.Task_HandleYesNoInput) then
      asked = true; F.idle(10); F.press("A", 2)
    elseif i % 30 == 0 then F.press("A", 2) else F.idle(1) end
  end
  F.check("the attendant asked to board", asked)
  for _ = 1, 600 do if F.grp() ~= HUB then break end; F.idle(5) end
  if not F.check("the attendant sent the player into Johto", F.grp() ~= HUB, where()) then return false end
  awaitControl("johto_arrive", 6000)
  return F.check("the crossing set the campaign to Johto", campaign() == REGION_JOHTO,
    "currentRegion=" .. campaign())
end

-- The hub's Frontier attendant at (4,3). It warps to the reception gate and makes no region claim.
local function toFrontierGate()
  if not toHub("frontier") then return false end
  if not F.check("walked to the Frontier attendant",
      F.route({ { 16, 4 }, { 4, 4 }, { 4, 3 } }, "frontier_walk")) then return false end
  F.face("Up"); F.press("A", 2)
  local asked = false
  for i = 1, 1500 do
    if F.grp() == FRONTIER and F.mapn() == MAP_RECEPTION then break end
    if not asked and scriptMenuActive() then asked = true; F.idle(10); F.press("A", 2)
    elseif i % 30 == 0 then F.press("A", 2) else F.idle(1) end
  end
  if not F.check("the attendant sent the player to the reception gate",
      F.grp() == FRONTIER and F.mapn() == MAP_RECEPTION, where()) then return false end
  awaitControl("gate_arrive", 6000)
  return true
end

-- Walk out of the reception gate's north door, (4,1) in LAYOUT_BATTLE_FRONTIER_RECEPTION_GATE, on
-- to Battle Frontier Outside West. Real steps, not a warp: this is the first stretch of Frontier
-- ground a Johto player ever covers.
local function walkOutOfGate()
  local x = select(1, F.pos())
  F.L("  gate: standing at " .. where())
  -- Up the gate's open middle, swinging to column 3 past (4,5) where Scott stands once his hide
  -- flag is cleared, then on to the north doorway at (4,1).
  if not F.check("walked to the gate's north doorway",
      F.route({ { 4, 9 }, { 3, 9 }, { 3, 2 }, { 4, 2 } }, "gatewalk"), where()) then return false end
  for _ = 1, 40 do
    if F.grp() == FRONTIER and F.mapn() == MAP_OUTSIDE_WEST then break end
    F.step("Up")
    if F.reportCrash("gate_exit") then return false end
  end
  if not F.check("the north door leads out on to Battle Frontier Outside West",
      F.grp() == FRONTIER and F.mapn() == MAP_OUTSIDE_WEST, where() .. " from x=" .. x) then return false end
  F.check("control outside the gate", awaitControl("outside", 6000))
  -- The door tile IS the warp back in, and ensureFree's Left/Right probe would step off it and
  -- back on to it. Walk three tiles clear of the doorway before reading anything.
  for _ = 1, 3 do F.step("Up") end
  F.check("walked clear of the doorway and stayed outside",
    F.grp() == FRONTIER and F.mapn() == MAP_OUTSIDE_WEST, where())
  F.shot("outside_west")
  F.check("the Frontier keeps the Johto campaign outdoors", campaign() == REGION_JOHTO,
    "currentRegion=" .. campaign())
  F.check("the field is walkable outside the gate", F.ensureFree())
  return true
end

local function partyCount() return F.r8(S.gPartiesCount) end
local function slotFlags(i) return F.r8(S.gParties + i * S.Pokemon.size + PARTY_FLAGS_BYTE) end
local function slotIsEgg(i) return (slotFlags(i) & 6) == 6 end
local function slotHasMon(i) return (slotFlags(i) & 6) == 2 end

-- Debug Party -> Hatch an Egg: the menu runs the real script, which calls ChoosePartyMon and then
-- the game's own EggHatch special. The party screen is driven by gPartyMenu's slot, so the Egg is
-- chosen rather than mashed at.
local function hatchEgg(tag, slot)
  F.dbg(); F.sel(2); F.sel(1)
  local menu = false
  for _ = 1, 300 do
    F.idle(4)
    if cb(S.CB2_UpdatePartyMenu) then menu = true; break end
  end
  if not F.check(tag .. ": the party screen opened to choose the Egg", menu,
      string.format("cb2=%08X", F.cb2())) then return false end
  F.idle(60)
  for _ = 1, 10 do
    if F.rs8(S.gPartyMenu + PARTY_MENU_SLOT) == slot then break end
    F.press("Down", 2); F.idle(20)
  end
  if not F.check(tag .. ": the cursor is on the Egg", F.rs8(S.gPartyMenu + PARTY_MENU_SLOT) == slot,
      "slot=" .. F.rs8(S.gPartyMenu + PARTY_MENU_SLOT)) then return false end
  F.shot(tag .. "_hatch_party_cursor")
  F.press("A", 2)
  local left = false
  for _ = 1, 600 do
    F.idle(4)
    if F.reportCrash("hatch") then return false end
    if not cb(S.CB2_UpdatePartyMenu) then left = true; break end
  end
  if not F.check(tag .. ": the Egg was taken and the party screen closed", left) then return false end
  -- The hatch cutscene names the hatchling and asks nothing; page it out with B.
  for i = 1, 400 do
    if hasControl() and not slotIsEgg(slot) then break end
    if i % 20 == 0 then F.press("B", 2) else F.idle(4) end
    if F.reportCrash("hatching") then return false end
  end
  F.shot(tag .. "_hatch_done")
  return true
end

-- struct BoxPokemon's four 12-byte substructs start at +32, are XORed word by word with
-- personality ^ otId and are ordered by personality % 24 (the classic Gen 3 layout, which this
-- build keeps: struct Pokemon is still 100 bytes). metLocation is byte 1 of substruct 3 and
-- metLevel the seven bits above it, and a hatched Pokemon's met level is 0, which is the control
-- that the decode landed on the right bytes rather than on plausible garbage.
local SUBSTRUCT_ORDER = {
  [0] = { 0, 1, 2, 3 }, { 0, 1, 3, 2 }, { 0, 2, 1, 3 }, { 0, 3, 1, 2 }, { 0, 2, 3, 1 }, { 0, 3, 2, 1 },
  { 1, 0, 2, 3 }, { 1, 0, 3, 2 }, { 2, 0, 1, 3 }, { 3, 0, 1, 2 }, { 2, 0, 3, 1 }, { 3, 0, 2, 1 },
  { 1, 2, 0, 3 }, { 1, 3, 0, 2 }, { 2, 1, 0, 3 }, { 3, 1, 0, 2 }, { 2, 3, 0, 1 }, { 3, 2, 0, 1 },
  { 1, 2, 3, 0 }, { 1, 3, 2, 0 }, { 2, 1, 3, 0 }, { 3, 1, 2, 0 }, { 2, 3, 1, 0 }, { 3, 2, 1, 0 },
}
local function substruct3Word0(slot)
  local mon = S.gParties + slot * S.Pokemon.size
  local key = F.r32(mon) ~ F.r32(mon + 4)
  local order = SUBSTRUCT_ORDER[F.r32(mon) % 24]
  local at = 0
  for k = 1, 4 do if order[k] == 3 then at = k - 1 end end
  return F.r32(mon + 32 + at * 12) ~ key
end
-- GetMonData decrypts a box in place for the length of the call, so a read that lands inside one
-- sees plaintext and XORs it into garbage. Sample until the met level reads 0, which it must for a
-- hatchling, and report what the last sample saw if it never does.
local function metData(slot)
  local w = 0
  for _ = 1, 60 do
    w = substruct3Word0(slot)
    if ((w >> 16) & 0x7F) == 0 then break end
    F.idle(3)
  end
  return (w >> 8) & 0xFF, (w >> 16) & 0x7F
end

-- Warp somewhere, hatch an Egg there with real input, and report the met location it recorded.
local function hatchAt(tag, place, placeName)
  if not F.check(tag .. ": in " .. placeName, warpScript(place[1], place[2], place[3], place[4], tag)) then
    return nil
  end
  awaitControl(tag .. "_arrive")
  F.check(tag .. ": " .. placeName .. " keeps the Johto campaign", campaign() == REGION_JOHTO,
    "currentRegion=" .. campaign())
  local before = partyCount()
  local slot = before
  giveEgg(SPECIES_CHIKORITA)
  awaitControl(tag .. "_egg")
  if not F.check(tag .. ": the Egg joined the party", partyCount() == before + 1 and slotIsEgg(slot),
      string.format("count=%d flags=%02X", partyCount(), slotFlags(slot))) then return nil end
  if not hatchEgg(tag, slot) then return nil end
  F.check(tag .. ": the Egg hatched into a Pokemon", slotHasMon(slot) and not slotIsEgg(slot),
    string.format("flags=%02X", slotFlags(slot)))
  F.check(tag .. ": the party kept every member through the hatch", partyCount() == before + 1,
    "count=" .. partyCount())
  F.check(tag .. ": the campaign survived the hatch", campaign() == REGION_JOHTO,
    "currentRegion=" .. campaign())
  F.check(tag .. ": control returns after the hatch", awaitControl(tag .. "_hatched", 6000))
  local loc, lv = metData(slot)
  do
    local mon = S.gParties + slot * S.Pokemon.size
    F.L(string.format("  %s: slot %d personality=%08X otId=%08X order=%d words %08X %08X %08X %08X",
      tag, slot, F.r32(mon), F.r32(mon + 4), F.r32(mon) % 24,
      F.r32(mon + 32), F.r32(mon + 44), F.r32(mon + 56), F.r32(mon + 68)))
  end
  -- ensureFree probes Left and Right, which on the Ice Path's ice is a slide, not a step. Any
  -- direction that lands a step proves the field is walkable.
  local walkable = false
  for _, d in ipairs({ "Up", "Down", "Left", "Right" }) do
    if F.step(d) then walkable = true; break end
  end
  F.check(tag .. ": the field is walkable after the hatch", walkable, where())
  F.check(tag .. ": the hatchling's met level is 0, so the decode is on the met bytes", lv == 0,
    "metLevel=" .. lv)
  F.L(string.format("  %s: hatched in %s (section %d), met location recorded as %d", tag, placeName,
    F.r16(S.gMapHeader + S.MapHeader.regionMapSectionId), loc))
  return loc
end

-- --------------------------------------------------------------------- run

F.run(function()
  if not F.check("boots to the hub", F.boot(HUB)) then F.finish(); return end
  F.w8(F.sb2() + S.SaveBlock2.introDoneBits, 7)
  instantText()
  setFlags(FLAG_SYS_POKEMON_GET, 2)
  callnative(S.EnableNationalPokedex)
  createMon(SPECIES_ZIGZAGOON, 30)
  addItem(ITEM_ESCAPE_ROPE, 5)
  addItem(ITEM_MACH_BIKE, 1)
  awaitControl("setup")

  if not crossToJohto() then F.finish(); return end

  -- A Johto champion as the game leaves one: the Johto badge bank in SaveBlock3, the champion flag
  -- and the game-clear flag. The Hoenn champion flag is what the hub's Frontier attendant asks for;
  -- it makes no region claim of its own.
  setFlags(FLAG_JOHTO_BADGE_BASE, NUM_BADGES)
  setFlags(FLAG_JOHTO_CHAMPION, 1)
  setFlags(FLAG_SYS_GAME_CLEAR, 1)
  awaitControl("champion")
  F.check("the player is no Hoenn champion", not flagGet(FLAG_HOENN_CHAMPION))
  local badges = 0
  for i = 0, NUM_BADGES - 1 do if flagGet(FLAG_JOHTO_BADGE_BASE + i) then badges = badges + 1 end end
  F.check("the player holds all eight Johto badges", badges == NUM_BADGES, "badges=" .. badges)

  -- The control, read in Johto where the ground and the campaign agree. The Frontier Pass is not in
  -- the Bag yet, so TRAINER opens the card directly.
  if not F.check("at Cherrygrove City's Pokemon Center", warpScript(CHERRYGROVE[1], CHERRYGROVE[2],
      CHERRYGROVE[3], CHERRYGROVE[4], "cherrygrove")) then F.finish(); return end
  awaitControl("cherrygrove")
  local home = trainerIcon("johto", false)
  F.check("in Johto the TRAINER icon opens the Trainer Card", home ~= nil and home.screen == "card",
    home and home.screen or "nil")
  F.check("the Johto card draws its badges", home ~= nil and (home.cells or 0) > 0,
    tostring(home and home.cells))
  local homeRope = keyItemAdvice("johto", ITEM_ESCAPE_ROPE, "ESCAPE ROPE")
  F.check("in Johto the ESCAPE ROPE gives ELM's advice", homeRope:find("ELM's advice", 1, true) ~= nil,
    homeRope)

  if not toFrontierGate() then F.finish(); return end
  F.check("the reception gate keeps the Johto campaign", campaign() == REGION_JOHTO,
    "currentRegion=" .. campaign())
  F.check("the reception gate handed over the FRONTIER PASS", flagGet(FLAG_SYS_FRONTIER_PASS))

  -- The bike is the third caller into GetCannotUseItemAdviceText, down a gate of its own
  -- (Overworld_IsBikingAllowed, src/item_use.c ItemUseOutOfBattle_Bike). The reception gate sets
  -- allow_cycling false, so it refuses here, and the gate's own map section is Hoenn's.
  local gateBike = keyItemAdvice("gate", ITEM_MACH_BIKE, "MACH BIKE")
  F.check("in the reception gate the MACH BIKE gives ELM's advice, not DAD's",
    gateBike:find("ELM's advice", 1, true) ~= nil, gateBike)

  if not walkOutOfGate() then F.finish(); return end

  -- Outdoors on a Frontier map: the readouts a Johto player meets there.
  local rope = keyItemAdvice("frontier", ITEM_ESCAPE_ROPE, "ESCAPE ROPE")
  F.check("on the Frontier the ESCAPE ROPE gives ELM's advice, not DAD's",
    rope:find("ELM's advice", 1, true) ~= nil, rope)

  local pass = trainerIcon("frontier", true)
  F.check("on the Frontier the TRAINER icon opens the FRONTIER PASS",
    pass ~= nil and pass.screen == "card", pass and pass.screen or "nil")
  if pass and pass.cells and home and home.cells then
    F.check("the card behind the pass opens on the Johto badge page, as in Johto",
      pass.cells == home.cells,
      string.format("%d badge cells on the Frontier, %d in Johto", pass.cells, home.cells))
  end

  -- Artisan Cave, two warps off the Frontier and region-agnostic: hatch an Egg there, and read
  -- back where the hatchling says it was met.
  F.check("Artisan Cave records its own section as the met location",
    hatchAt("artisan", ARTISAN_CAVE, "Artisan Cave") == MAPSEC_ARTISAN_CAVE)

  -- The same hatch on a late Johto map. Map sections run past 255 in this merge, but a met location
  -- is a raw u8 in BoxPokemon and 0xFD upwards are the special encounters, so CreateBoxMon stores
  -- MAPSEC_SPECIAL_AREA for any section it cannot hold (include/gametypes.h, src/pokemon.c). The
  -- Ice Path is section 254, one of thirteen late Johto sections over the line, so its hatchlings
  -- say SPECIAL AREA. This row pins that cost where it can be seen: it is a documented storage
  -- decision today, and it is the only thing a met location can say there, but if the field is ever
  -- widened or the sections renumbered this check is what will ask for the row to be rewritten.
  -- Refs #1120 lists the thirteen sections and the cost of each way out of it.
  F.check("a Johto section the u8 met location cannot hold falls back to SPECIAL AREA",
    hatchAt("icepath", ICE_PATH, "the Ice Path") == MAPSEC_SPECIAL_AREA)

  F.check("no crash screen", not F.crashScreen())
  F.L("frames " .. emu.framecount())
  F.finish()
end)
