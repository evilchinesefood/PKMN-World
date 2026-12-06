-- Johto Headbutt trees played adversarially: the catch with a party of one, a full party and a
-- full party with full boxes, a mash while the tree is shaken, trees on a map's edge beside a
-- connection, and a tree faced from each side the player can stand on.
--
-- EventScript_Headbutt (data/scripts/field_move_scripts.inc) shows "<mon> used Headbutt!", plays
-- SE_M_HEADBUTT and calls RockSmashWildEncounter on the map's rock_smash_mons table (the Johto maps
-- keep pokemonHnS's Headbutt tables there). A miss ends the script with no message, as in HnS.
--
-- Cases (PW_HB_CASE=name,name picks some; the JohtoHeadbuttTreeStress row runs them all):
--   solo      Azalea Town (28,12) from (28,13), a party of one Pidgey that knows Headbutt. Every
--             miss must say only "Pidgey used Headbutt!" and hand control back; the battle's foe
--             must come from Azalea's table, and a MASTER BALL must put it in party slot 2.
--   topc      The same tree with six in the party and room in the boxes: the catch goes to the PC.
--   fullbox   Six in the party and every box slot taken: the ball is refused and not spent.
--   mash      Seeded mashes of A, B, Start, Select, L, R and the D-pad from the A press until the
--             script lets go: no crash, control back, party, money and Bag intact.
--   sides     Mahogany (22,5) from the west, the south and the east, and Olivine (16,26) from the
--             north: each says "used Headbutt!" and can open a battle.
--   edges     Trees on a map edge beside a connection: Azalea (61,22) from (61,23) beside Route 33,
--             Route 36 (14,29) from (15,29) above Route 35, and Lake of Rage (17,46) from (18,46)
--             above Route 43. Each uses the standing map's table.
--   notable   (the JohtoHeadbuttNoTable row) the Johto Safari Zone's reachable trees and the
--             Goldenrod Department Store rooftop's tree, maps with no Headbutt table here or in
--             pokemonHnS: a full party with the Headbutt user in slot 6, the clock set to 07:30,
--             13:30, 19:30 and 23:30 (morning, day, evening, night), Safari mode on in the park. Each shake must say only "Spearow
--             used Headbutt!", start no battle, give the field back on the stand tile and leave the
--             party, the Bag and the Safari balls and steps alone.
--
-- The clock is logged on every case; run the suite under --rtc for morning, day and night.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/JohtoHeadbuttTreeStress.lua

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "JohtoHeadbuttTreeStress")

local HUB_GROUP = 100
local MAP = {
  azalea = { 80, 0 }, route36 = { 83, 2 }, olivine = { 87, 0 }, mahogany = { 91, 0 }, lakeofrage = { 91, 4 },
}
local GRP_HOENN, MAP_OLDALE = 0, 10

local SPECIES_PIDGEY = 16
local MOVE_HEADBUTT, MOVE_TACKLE = 29, 33
local ITEM_MASTER_BALL = 4
local POCKET_BALLS = 1
local PARTY_SIZE, BOXES, PER_BOX = 6, 14, 30
local FLAG_SYS_POKEMON_GET = 0x860
local FLAG_SYS_PC_LANETTE = 0x8AB
local FLAG_JOHTO_BASE, FLAG_GET_HEADBUTT = 0x6000, 0x6000 + 0x8A
local CONTEXT_RUNNING = 0
local SCRIPT_BUF = 0x02020000
local B_OUTCOME_CAUGHT = 7

-- Headbutt tables, from src/data/wild_encounters.json.
local TABLES = {
  azalea = { [204] = "PINECO", [167] = "SPINARAK", [214] = "HERACROSS", [190] = "AIPOM" },
  mahogany = { [190] = "AIPOM", [204] = "PINECO", [214] = "HERACROSS" },
  olivine = { [204] = "PINECO", [102] = "EXEGGCUTE", [167] = "SPINARAK", [165] = "LEDYBA" },
  route36 = { [204] = "PINECO", [102] = "EXEGGCUTE", [167] = "SPINARAK", [165] = "LEDYBA" },
  lakeofrage = { [204] = "PINECO", [102] = "EXEGGCUTE", [48] = "VENONAT" },
}

-- ---- readers ---------------------------------------------------------------------------------
local function inBattle() return F.cb2() == (S.BattleMainCB2 & ~1) end
local function scriptRunning() return F.r8(S.sGlobalScriptContextStatus) == CONTEXT_RUNNING end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and not scriptRunning()
end
local function where()
  local x, y = F.pos()
  return string.format("grp=%d map=%d (%d,%d)", F.grp(), F.mapn(), x, y)
end
local function clock()
  return string.format("%02d:%02d tod=%d", F.rs8(S.gLocalTime + S.Time.hours),
    F.rs8(S.gLocalTime + S.Time.minutes), F.r8(S.gTimeOfDay))
end
local function storage() return F.r32(S.gPokemonStoragePtr) end
local function boxSlot(k) return storage() + 4 + k * S.BoxPokemon.size end
local function slotFilled(k)
  local a = boxSlot(k)
  return F.r32(a) ~= 0 or F.r32(a + 4) ~= 0
end
local function boxUsed()
  local n = 0
  for k = 0, BOXES * PER_BOX - 1 do if slotFilled(k) then n = n + 1 end end
  return n
end
local function firstEmptyBoxSlot()
  for k = 0, BOXES * PER_BOX - 1 do if not slotFilled(k) then return k end end
  return -1
end
local function clearSlot(k)
  local a = boxSlot(k)
  for off = 0, S.BoxPokemon.size - 4, 4 do F.w32(a + off, 0) end
end
local function itemQty(pocket, id)
  local ptr = F.r32(S.gBagPockets + pocket * S.BagPocket.stride)
  local key = F.r16(F.sb2() + S.SaveBlock2.encryptionKey)
  local q = 0
  for i = 0, F.pocketCap(pocket) - 1 do
    if F.r16(ptr + i * 4) == id then q = q + (F.r16(ptr + i * 4 + 2) ~ key) end
  end
  return q
end
-- Quantities are XORed with SaveBlock2's key, which a battle's save-block move re-rolls, so the
-- digest decodes them.
local function bagDigest()
  local h, key = 0, F.r16(F.sb2() + S.SaveBlock2.encryptionKey)
  for p = 0, 4 do
    local ptr = F.r32(S.gBagPockets + p * S.BagPocket.stride)
    for i = 0, F.pocketCap(p) - 1 do
      h = (h * 31 + F.r16(ptr + i * 4) * 65536 + (F.r16(ptr + i * 4 + 2) ~ key)) & 0xFFFFFFFF
    end
  end
  return h
end
local function bagSnap()
  local t = {}
  for p = 0, 4 do
    local ptr = F.r32(S.gBagPockets + p * S.BagPocket.stride)
    for i = 0, F.pocketCap(p) - 1 do t[#t + 1] = { p, i, F.r16(ptr + i * 4), F.r16(ptr + i * 4 + 2) } end
  end
  return t
end
local function partySnap()
  local t = {}
  for off = 0, PARTY_SIZE * S.Pokemon.size - 1 do t[off] = F.r8(S.gParties + off) end
  return t
end
local function diffLog(tag, b0, p0)
  local b1, p1 = bagSnap(), partySnap()
  for i, e in ipairs(b0) do
    local f = b1[i]
    if not f or f[3] ~= e[3] or f[4] ~= e[4] then
      F.L(string.format("    %s bag pocket %d slot %d: id %d qty^key %04X -> id %s qty^key %s", tag, e[1], e[2], e[3], e[4],
        f and f[3] or "nil", f and string.format("%04X", f[4]) or "nil"))
    end
  end
  local n = 0
  for off = 0, PARTY_SIZE * S.Pokemon.size - 1 do
    if p0[off] ~= p1[off] and n < 24 then
      n = n + 1
      F.L(string.format("    %s party byte slot %d +%d: %02X -> %02X", tag, off // S.Pokemon.size, off % S.Pokemon.size, p0[off], p1[off]))
    end
  end
end
-- The live members only: their BoxPokemon bytes, status, level and HP. A battle recomputes the stats
-- of the empty slots past the party count, which nothing reads.
local function partyDigest()
  local n = F.r8(S.gPartiesCount)
  local h = n
  for slot = 0, n - 1 do
    local a = S.gParties + slot * S.Pokemon.size
    for off = 0, S.BoxPokemon.size - 4, 4 do h = (h * 33 + F.r32(a + off)) & 0xFFFFFFFF end
    h = (h * 33 + F.r32(a + S.Pokemon.status)) & 0xFFFFFFFF
    h = (h * 33 + F.r8(a + S.Pokemon.level) * 65536 + F.r16(a + S.Pokemon.hp)) & 0xFFFFFFFF
  end
  return h
end

local GLYPH = { [0x00] = " ", [0xAB] = "!", [0xAC] = "?", [0xAD] = ".", [0xB4] = "'", [0xB8] = ",",
                [0xBA] = "/", [0xAE] = "-", [0x1B] = "e", [0xFA] = " ", [0xFB] = " ", [0xFE] = " " }
for i = 0, 25 do GLYPH[0xBB + i] = string.char(65 + i); GLYPH[0xD5 + i] = string.char(97 + i) end
for i = 0, 9 do GLYPH[0xA1 + i] = string.char(48 + i) end
local function decode(addr, max)
  local out = {}
  for i = 0, (max or 200) - 1 do
    local c = F.r8(addr + i)
    if c == 0xFF then break end
    out[#out + 1] = GLYPH[c] or "?"
  end
  return table.concat(out)
end
local function fieldText() return decode(S.gStringVar4, 200) end
local function battleText() return decode(S.gDisplayedStringBattle, 300) end

local function order(p)
  local o = {}
  for i = 0, 3 do o[i] = F.r8(S.sSubstructOffsets + i * 24 + p % 24) * 3 end
  return o
end
local function monSpecies(a)
  local key = F.r32(a) ~ F.r32(a + 4)
  local o = order(F.r32(a))
  return (F.r32(a + 32 + o[0] * 4) ~ key) & 0x7FF
end
local function partySpecies(slot) return monSpecies(S.gParties + slot * S.Pokemon.size) end

-- ---- setup (debug-only state; every behaviour under test is driven by real input) ------------
local function d(n) return (n // 100) % 10, (n // 10) % 10, n % 10 end
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end
local function runScript(bytes)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, 0)
  F.idle(20)
end
local function createMon(species, level, moves)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = PARTY_SIZE
  le16(b, species); le16(b, level)
  le32(b, (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
  for k = 1, 4 do le16(b, moves[k] or 0) end
  b[#b + 1] = 0x02
  runScript(b); F.idle(20)
  return F.r8(S.gPartiesCount)
end
local function addItem(id, qty)
  runScript({ 0x44, id & 0xFF, id >> 8, qty & 0xFF, qty >> 8, 0x02 }); F.idle(10)
end
local function clearParty()
  for off = 0, PARTY_SIZE * S.Pokemon.size - 4, 4 do F.w32(S.gParties + off, 0) end
  F.w8(S.gPartiesCount, 0)
end
local function flagAddr(id)
  if id >= FLAG_JOHTO_BASE then return F.sb3() + S.SaveBlock3.johtoFlags + ((id - FLAG_JOHTO_BASE) // 8) end
  return F.sb1() + S.SaveBlock1.flags + (id // 8)
end
local function setFlag(id, on)
  local a, m = flagAddr(id), 1 << (id % 8)
  F.w8(a, on and (F.r8(a) | m) or (F.r8(a) & ~m & 0xFF))
end
local function options() return F.sb2() + S.SaveBlock2.optionsU16 end
local function instantText() F.w16(options(), (F.r16(options()) & ~7) | 3) end
local function tapDown(n) for _ = 1, n do F.press("Down", 3); F.idle(16) end end

local function waitFree(frames)
  for _ = 1, (frames or 120) do
    if hasControl() then return true end
    F.press("B", 2); F.idle(10)
  end
  return hasControl()
end

local function warpAway(grp, map)
  if not (F.grp() == grp and F.mapn() == map) then return end
  for _ = 1, 4 do
    F.dbg(); F.sel(0); F.sel(1); F.idle(20)
    F.spin(d(GRP_HOENN)); F.spin(d(MAP_OLDALE))
    F.press("A", 2)
    for _ = 1, 400 do
      F.idle(1)
      if F.ow() and F.grp() == GRP_HOENN and F.mapn() == MAP_OLDALE then F.idle(90); return end
    end
    F.bOut(5)
  end
end
local function warpToCoords(grp, map, x, y, tag)
  waitFree(200)
  warpAway(grp, map)
  for _ = 1, 4 do
    F.dbg(); F.sel(0); F.sel(1); F.idle(20)
    F.spin(d(grp)); F.spin(d(map))
    F.press("A", 2)
    for _ = 1, 600 do
      F.w8(S.sWarpDestination + 2, 0xFF)
      F.w16(S.sWarpDestination + 4, x)
      F.w16(S.sWarpDestination + 6, y)
      F.idle(1)
      local px, py = F.pos()
      if F.ow() and F.grp() == grp and F.mapn() == map and px == x and py == y then
        F.idle(120); waitFree(120); return true
      end
    end
    F.bOut(5)
  end
  F.L(string.format("  warpfail %s: ow=%s cb2=%08X %s", tag, tostring(F.ow()), F.cb2(), where()))
  F.shot(tag .. "_warpfail")
  return false
end

local function fillBoxes(tag)
  if boxUsed() >= BOXES * PER_BOX then return true end
  F.dbg(); F.idle(60)
  for i, row in ipairs({ 1, 1, 0 }) do
    tapDown(row); F.press("A", 3); F.idle(i == 3 and 300 or 60)
  end
  waitFree(60)
  local n = boxUsed()
  F.L(string.format("  %s: box slots used %d/%d", tag, n, BOXES * PER_BOX))
  return n == BOXES * PER_BOX
end

local function partyOf(n)
  clearParty()
  createMon(SPECIES_PIDGEY, 20, { MOVE_HEADBUTT, MOVE_TACKLE })
  for _ = 2, n do createMon(SPECIES_PIDGEY, 5, { MOVE_TACKLE }) end
  return F.r8(S.gPartiesCount)
end

-- ---- the tree --------------------------------------------------------------------------------
-- One A at the faced tile, followed to the end of the script or into a battle.
-- Returns ran, texts, battle.
local function headbutt(tag, shotName)
  local ran, texts, seen, battle, firstText = false, {}, {}, false, nil
  F.w8(S.gStringVar4, 0xFF)
  F.press("A", 2)
  for f = 1, 1200 do
    F.idle(1)
    if inBattle() or not F.ow() then battle = true; break end
    if scriptRunning() then ran = true end
    local m = fieldText()
    if ran and m ~= "" and not seen[m] then seen[m] = true; texts[#texts + 1] = m; firstText = firstText or f end
    if shotName and firstText and f == firstText + 30 then F.shot(shotName); shotName = nil end
    if ran and not shotName and f % 24 == 0 and scriptRunning() then F.press("B", 2) end
    if f > 40 and hasControl() then break end
  end
  if battle then
    for _ = 1, 900 do
      if inBattle() then break end
      F.idle(1)
    end
  end
  F.reportCrash(tag)
  return ran, texts, battle
end

local function said(texts, needle)
  for _, t in ipairs(texts) do if t:find(needle, 1, true) then return true end end
  return false
end

-- Headbutt until a battle starts. Every miss must say only the one line and hand control back.
local function shakeUntilBattle(tag, tries, wantLine)
  local misses, badMiss = 0, nil
  for n = 1, tries do
    local ran, texts, battle = headbutt(tag .. "_" .. n, n == 1 and (tag .. "_used") or nil)
    if battle then
      F.L(string.format("  %s: battle on headbutt %d after %d misses (%s) texts=%s", tag, n, misses, clock(),
        table.concat(texts, " / ")))
      return true, misses, badMiss
    end
    if not ran then badMiss = badMiss or ("no script ran on try " .. n); break end
    misses = misses + 1
    local free = hasControl()
    if not (free and #texts == 1 and texts[1] == wantLine) then
      badMiss = badMiss or string.format("try %d free=%s texts=%s", n, tostring(free), table.concat(texts, " / "))
    end
    waitFree(60)
  end
  return false, misses, badMiss
end

-- ---- battle --------------------------------------------------------------------------------
local function ctrl(b) return F.r32(S.gBattlerControllerFuncs + b * 4) & ~1 end
local function isAction()
  for _, p in ipairs(S.ActionInputFunctions) do if ctrl(0) == (p & ~1) then return true end end
  return false
end
local function steer(want)
  for _ = 1, 8 do
    local cur = F.r8(S.gActionSelectionCursor)
    if cur == want then return true end
    local key
    if (cur & 1) ~= (want & 1) then key = (cur & 1) < (want & 1) and "Right" or "Left"
    else key = (cur & 2) < (want & 2) and "Down" or "Up" end
    F.press(key, 2); F.idle(10)
  end
  return F.r8(S.gActionSelectionCursor) == want
end
local function waitAction(frames)
  local gone = 0
  for i = 1, (frames or 2000) do
    if isAction() then return true end
    if inBattle() then gone = 0 else gone = gone + 1 end
    if gone > 120 then return false end
    if i % 12 == 0 then F.press("A", 2) else F.idle(1) end
  end
  return isAction()
end
local function inBag()
  local c = F.cb2()
  return c == (S.CB2_BagMenuRun & ~1) or c == (S.CB2_Bag & ~1)
end
local function foeSpecies() return F.r16(S.gBattleMons + S.BattlePokemon.size) end

-- BAG from the action menu, BALLS pocket, first ball. Records every battle line seen after it.
local function throwBall(tag)
  local r = { lines = {} }
  if not waitAction(4000) then
    F.L(string.format("  %s: no action menu, cb2=%08X ctl=%08X", tag, F.cb2(), ctrl(0)))
    return r
  end
  F.idle(20)
  r.foe = foeSpecies()
  steer(1)
  F.press("A", 2)
  local opened
  for _ = 1, 1200 do
    if inBag() then
      if F.r8(S.gBagPosition + 5) == POCKET_BALLS then opened = true; break end
      F.press("Right", 2); F.idle(30)
    else
      F.idle(1)
    end
    if F.reportCrash(tag .. "_bag") then return r end
  end
  if not opened then F.L(tag .. ": the BALLS pocket never opened"); return r end
  F.idle(30)
  local qty0 = itemQty(POCKET_BALLS, ITEM_MASTER_BALL)
  for i = 1, 900 do
    if not inBag() or itemQty(POCKET_BALLS, ITEM_MASTER_BALL) < qty0 then break end
    if i % 20 == 0 then F.press("A", 2) else F.idle(1) end
    if F.reportCrash(tag .. "_pick") then return r end
  end
  r.refused = inBag() and itemQty(POCKET_BALLS, ITEM_MASTER_BALL) == qty0
  if r.refused then
    F.shot(tag .. "_refusal")
    for i = 1, 1800 do
      if isAction() then break end
      if i % 15 == 0 then F.press("B", 2) else F.idle(1) end
      if F.reportCrash(tag .. "_refusal") then return r end
    end
    r.backAtMenu = isAction()
    return r
  end
  r.thrown = true
  -- B answers the nickname prompt NO and pages every message; record each distinct line.
  local seen, shotSent = {}, false
  for i = 1, 9000 do
    if hasControl() then break end
    local t = inBattle() and battleText() or ""
    if t ~= "" and not seen[t] then
      seen[t] = true; r.lines[#r.lines + 1] = t
      if not shotSent and (t:find("BOX", 1, true) or t:find("PC", 1, true)) then
        F.idle(20); F.shot(tag .. "_sent"); shotSent = true
      end
    end
    if i % 15 == 0 then F.press("B", 2) else F.idle(1) end
    if F.reportCrash(tag .. "_throw") then return r end
  end
  return r
end

local function runAway(tag)
  for _ = 1, 10 do
    if not inBattle() then break end
    if waitAction(1200) then
      F.w16(S.gBattleMons + 32, 50)          -- Run Away, so the escape cannot fail
      if steer(3) then F.press("A", 2) end
    end
    for i = 1, 600 do
      if not inBattle() or (i > 60 and isAction()) then break end
      F.idle(1)
      if i % 20 == 0 then F.press("B", 2) end
    end
  end
  for i = 1, 3000 do
    if hasControl() then break end
    F.idle(1)
    if i % 15 == 0 then F.press("B", 2) end
  end
  F.idle(30)
end

-- ---- cases -----------------------------------------------------------------------------------
local AZ_TREE_STAND = { 28, 13 }

local function prepare(tag, n, grp, map, stand)
  if not F.check(tag .. ": reaches the tree", warpToCoords(grp, map, stand[1], stand[2], tag), where()) then
    return false
  end
  instantText()
  setFlag(FLAG_GET_HEADBUTT, true)
  setFlag(FLAG_SYS_POKEMON_GET, true)
  F.check(tag .. ": the party holds " .. n, partyOf(n) == n, "n=" .. F.r8(S.gPartiesCount))
  F.L(string.format("%s: ready %s clock %s", tag, where(), clock()))
  return true
end

local function catchCase(tag, n, boxesFull)
  if not prepare(tag, n, MAP.azalea[1], MAP.azalea[2], AZ_TREE_STAND) then return end
  if boxesFull then
    if not F.check(tag .. ": every box slot is taken", fillBoxes(tag), "used=" .. boxUsed()) then return end
    if not F.check(tag .. ": back at the tree after the fill",
      warpToCoords(MAP.azalea[1], MAP.azalea[2], AZ_TREE_STAND[1], AZ_TREE_STAND[2], tag .. "_re")) then return end
  end
  addItem(ITEM_MASTER_BALL, 3)
  local balls0 = itemQty(POCKET_BALLS, ITEM_MASTER_BALL)
  local box0, empty0 = boxUsed(), firstEmptyBoxSlot()
  F.face("Up")
  F.shot(tag .. "_ready")
  local started, misses, badMiss = shakeUntilBattle(tag, 60, "Pidgey used Headbutt!")
  F.check(tag .. ": every miss says only \"Pidgey used Headbutt!\" and frees the player", badMiss == nil,
    tostring(badMiss) .. " misses=" .. misses)
  if not F.check(tag .. ": a wild battle starts within 60 headbutts", started, where()) then return end
  F.idle(60)
  local foe = foeSpecies()
  F.shot(tag .. "_battle")
  F.check(tag .. ": the foe is from Azalea's Headbutt table", TABLES.azalea[foe] ~= nil,
    string.format("species=%d (%s)", foe, clock()))
  local r = throwBall(tag)
  F.L(string.format("%s: throw refused=%s thrown=%s lines=%s", tag, tostring(r.refused), tostring(r.thrown),
    table.concat(r.lines, " | ")))
  if boxesFull then
    F.check(tag .. ": the full PC refuses the ball", r.refused == true, tostring(r.refused))
    F.check(tag .. ": the refused ball is not spent", itemQty(POCKET_BALLS, ITEM_MASTER_BALL) == balls0,
      balls0 .. " -> " .. itemQty(POCKET_BALLS, ITEM_MASTER_BALL))
    F.check(tag .. ": the action menu comes back", r.backAtMenu == true, string.format("cb2=%08X", F.cb2()))
    runAway(tag)
  else
    F.check(tag .. ": the ball is thrown", r.thrown == true, tostring(r.refused))
    F.check(tag .. ": the catch succeeds", F.outcome() == B_OUTCOME_CAUGHT, "outcome=" .. F.outcome())
    F.check(tag .. ": one ball is spent", itemQty(POCKET_BALLS, ITEM_MASTER_BALL) == balls0 - 1,
      balls0 .. " -> " .. itemQty(POCKET_BALLS, ITEM_MASTER_BALL))
    if n < PARTY_SIZE then
      F.check(tag .. ": the catch joins the party", F.r8(S.gPartiesCount) == n + 1 and partySpecies(n) == foe,
        string.format("count=%d slot%d=%d foe=%d", F.r8(S.gPartiesCount), n, partySpecies(n), foe))
      F.check(tag .. ": the boxes are untouched", boxUsed() == box0, box0 .. " -> " .. boxUsed())
    else
      F.check(tag .. ": the party stays at six", F.r8(S.gPartiesCount) == PARTY_SIZE, "n=" .. F.r8(S.gPartiesCount))
      F.check(tag .. ": the catch lands in the first empty box slot",
        boxUsed() == box0 + 1 and empty0 >= 0 and slotFilled(empty0) and monSpecies(boxSlot(empty0)) == foe,
        string.format("used %d -> %d slot %d species=%d foe=%d", box0, boxUsed(), empty0,
          empty0 >= 0 and monSpecies(boxSlot(empty0)) or -1, foe))
      F.check(tag .. ": the battle says where the Pokemon went", said(r.lines, "BOX") or said(r.lines, "PC"),
        table.concat(r.lines, " | "))
    end
  end
  for _ = 1, 600 do if hasControl() then break end F.idle(1) end
  local x, y = F.pos()
  F.shot(tag .. "_after")
  F.check(tag .. ": the field comes back on the tree's tile", hasControl() and x == AZ_TREE_STAND[1]
    and y == AZ_TREE_STAND[2], where())
end

local function caseSolo() catchCase("solo", 1, false) end
local function caseToPc() catchCase("topc", PARTY_SIZE, false) end
local function caseFullBox() catchCase("fullbox", PARTY_SIZE, true) end

local MASH_KEYS = { "A", "B", "Start", "Select", "L", "R", "Up", "Down", "Left", "Right", "A", "B" }
local function caseMash()
  local tag = "mash"
  if not prepare(tag, 3, MAP.azalea[1], MAP.azalea[2], AZ_TREE_STAND) then return end
  local seeds = { 11, 23, 31337, 4242, 777, 90210, 5, 61, 1999, 8086 }
  local battles, problems = 0, {}
  for _, seed in ipairs(seeds) do
    if not warpToCoords(MAP.azalea[1], MAP.azalea[2], AZ_TREE_STAND[1], AZ_TREE_STAND[2], tag .. seed) then
      problems[#problems + 1] = "warp " .. seed; break
    end
    F.face("Up")
    local party0, money0, bag0 = partyDigest(), F.money(), bagDigest()
    local bs0, ps0 = bagSnap(), partySnap()
    local rng = seed
    local function rand(n) rng = (rng * 1103515245 + 12345) & 0x7FFFFFFF; return rng % n end
    F.press("A", 2)
    local sawScript, battle = false, false
    for f = 1, 600 do
      if inBattle() or not F.ow() then battle = true; break end
      if scriptRunning() then sawScript = true end
      if sawScript and not scriptRunning() then break end
      local k = MASH_KEYS[rand(#MASH_KEYS) + 1]
      F.press(k, 1 + rand(3)); F.idle(rand(4))
      if F.reportCrash(tag .. seed) then problems[#problems + 1] = "crash " .. seed; break end
    end
    if battle then
      battles = battles + 1
      for _ = 1, 900 do if inBattle() then break end F.idle(1) end
      runAway(tag .. seed)
    end
    local free = waitFree(300)
    if F.reportCrash(tag .. seed .. "_after") then problems[#problems + 1] = "crash after " .. seed end
    local ok = free and partyDigest() == party0 and F.money() == money0 and bagDigest() == bag0 and sawScript
    F.L(string.format("  %s seed %d: script=%s battle=%s free=%s party=%s money=%s bag=%s %s %s", tag, seed,
      tostring(sawScript), tostring(battle), tostring(free), tostring(partyDigest() == party0),
      tostring(F.money() == money0), tostring(bagDigest() == bag0), where(), clock()))
    if not ok then
      problems[#problems + 1] = "seed " .. seed
      diffLog(tag .. seed, bs0, ps0)
      F.shot(tag .. "_seed" .. seed)
    end
  end
  F.check("mash: every seed hands control back with party, money and Bag intact", #problems == 0,
    table.concat(problems, ", ") .. " battles=" .. battles)
end

-- Walk the last tile with real input, face the tree and shake it until a battle (or 30 misses).
local function sideCase(tag, grp, map, approach, stand, face, tbl, line)
  if not warpToCoords(grp, map, approach[1], approach[2], tag) then
    F.check(tag .. ": reaches the approach tile", false, where()); return
  end
  local walked = F.leg(stand[1], stand[2])
  F.check(tag .. ": walks onto the stand tile with real input", walked, where())
  if not walked then return end
  F.face(face)
  local started, misses, badMiss = shakeUntilBattle(tag, 40, line)
  F.check(tag .. ": the tree answers with \"" .. line .. "\" and misses free the player", badMiss == nil,
    tostring(badMiss) .. " misses=" .. misses)
  if not F.check(tag .. ": a wild battle starts within 40 headbutts", started, where() .. " " .. clock()) then return end
  F.idle(60)
  local foe = foeSpecies()
  F.shot(tag .. "_battle")
  F.check(tag .. ": the foe is from the standing map's table", tbl[foe] ~= nil, string.format("species=%d", foe))
  runAway(tag)
  local x, y = F.pos()
  F.check(tag .. ": the field comes back on the stand tile", hasControl() and x == stand[1] and y == stand[2],
    where())
  if F.r8(S.gPartiesCount) ~= 1 then partyOf(1) end
end

local function caseSides()
  if not prepare("sides", 1, MAP.azalea[1], MAP.azalea[2], AZ_TREE_STAND) then return end
  local line = "Pidgey used Headbutt!"
  for _, s in ipairs({
    { "sides_mahogany_W", "mahogany", { 20, 6 }, { 21, 5 }, "Right" },
    { "sides_mahogany_S", "mahogany", { 22, 7 }, { 22, 6 }, "Up" },
    { "sides_mahogany_E", "mahogany", { 23, 5 }, { 23, 5 }, "Left" },
    { "sides_olivine_N", "olivine", { 17, 24 }, { 16, 25 }, "Down" },
  }) do
    local grp, map = table.unpack(s[2] == "mahogany" and MAP.mahogany or MAP.olivine)
    sideCase(s[1], grp, map, s[3], s[4], s[5], TABLES[s[2]], line)
  end
end

local function caseEdges()
  if not prepare("edges", 1, MAP.azalea[1], MAP.azalea[2], AZ_TREE_STAND) then return end
  local line = "Pidgey used Headbutt!"
  sideCase("edge_azalea", MAP.azalea[1], MAP.azalea[2], { 59, 24 }, { 61, 23 }, "Up", TABLES.azalea, line)
  sideCase("edge_route36", MAP.route36[1], MAP.route36[2], { 15, 26 }, { 15, 29 }, "Left", TABLES.route36, line)
  sideCase("edge_lakeofrage", MAP.lakeofrage[1], MAP.lakeofrage[2], { 18, 44 }, { 18, 46 }, "Left",
    TABLES.lakeofrage, line)
end

-- ---- trees with no Headbutt table (stress pass 19, lane headbutt2) ----------------------------------
-- The Johto Safari Zone's trees and the Goldenrod Department Store rooftop's tree are MB_HEADBUTT_TREE
-- on maps with no rock_smash_mons table, as in pokemonHnS (src/data/wild_encounters.json has no
-- Headbutt table for them either, and its EventScript_Headbutt ends silently when
-- RockSmashWildEncounter starts nothing). Each tree is shaken with a full party whose Headbutt user
-- is in the last slot, at four times of day; inside the Safari Zone the park's Safari mode runs.
local SPECIES_SPEAROW = 21
local SAFARI = { top_mid = { 96, 8 }, top_left = { 96, 3 }, top_right = { 96, 9 } }
local ROOFTOP = { 84, 10 }
local NO_TABLE_TREES = {
  { "safari_top_mid_N", SAFARI.top_mid, { 8, 7 }, "Up", true },
  { "safari_top_mid_E", SAFARI.top_mid, { 9, 8 }, "Right", true },
  { "safari_top_mid_W", SAFARI.top_mid, { 22, 5 }, "Left", true },
  { "safari_top_left_S", SAFARI.top_left, { 19, 26 }, "Down", true },
  { "safari_top_right_edge", SAFARI.top_right, { 2, 18 }, "Left", true },
  { "rooftop", ROOFTOP, { 23, 7 }, "Up", false },
}
-- Morning, day, evening (19:00-20:00 under GEN_LATEST, include/constants/rtc.h) and night.
local HOURS = { 7, 13, 19, 23 }
local TOD = { [7] = 0, [13] = 1, [19] = 2, [23] = 3 }
-- The local time is the RTC less SaveBlock2's offset (DexNavFogGrass.lua's setClock).
local function setClock(hour)
  local off = F.sb2() + S.SaveBlock2.localTimeOffset
  local h, m = F.rs8(S.gLocalTime + S.Time.hours), F.rs8(S.gLocalTime + S.Time.minutes)
  local delta = ((h * 60 + m) - (hour * 60 + 30)) % (24 * 60)
  local mins = F.rs8(off + S.Time.minutes) + delta % 60
  local carry = 0
  if mins >= 60 then mins, carry = mins - 60, 1 end
  F.w8(off + S.Time.minutes, mins % 60)
  F.w8(off + S.Time.hours, (F.rs8(off + S.Time.hours) + delta // 60 + carry) % 24)
  F.w8(S.sHoursOverride, 0)
  F.idle(90)
end
local function safariState()
  return string.format("safari=%s balls=%d steps=%d", tostring((F.r8(flagAddr(0x948 + 0x2C)) & (1 << ((0x948 + 0x2C) % 8))) ~= 0),
    F.r8(S.gNumSafariBalls), F.r16(S.gSafariZoneStepCounter))
end
local function fullPartyLastHeadbutt()
  clearParty()
  for _ = 1, PARTY_SIZE - 1 do createMon(SPECIES_PIDGEY, 5, { MOVE_TACKLE }) end
  createMon(SPECIES_SPEAROW, 20, { MOVE_HEADBUTT, MOVE_TACKLE })
  return F.r8(S.gPartiesCount)
end
local function caseNoTable()
  if not prepare("notable", 1, MAP.azalea[1], MAP.azalea[2], AZ_TREE_STAND) then return end
  F.check("notable: a full party with Headbutt in slot 6", fullPartyLastHeadbutt() == PARTY_SIZE
    and partySpecies(5) == SPECIES_SPEAROW, "n=" .. F.r8(S.gPartiesCount))
  local line = "Spearow used Headbutt!"
  for _, t in ipairs(NO_TABLE_TREES) do
    local tag, map, stand, face, safari = table.unpack(t)
    if F.check(tag .. ": reaches the tree", warpToCoords(map[1], map[2], stand[1], stand[2], tag), where()) then
      if safari then runScript({ 0x23, (S.EnterSafariMode | 1) & 0xFF, ((S.EnterSafariMode | 1) >> 8) & 0xFF,
        ((S.EnterSafariMode | 1) >> 16) & 0xFF, ((S.EnterSafariMode | 1) >> 24) & 0xFF, 0x02 }); waitFree(60) end
      F.face(face)
      local bad = {}
      for _, hour in ipairs(HOURS) do
        setClock(hour)
        -- An indoor map does not recompute the local time on its own; walk back in through a warp.
        if F.rs8(S.gLocalTime + S.Time.hours) ~= hour and warpToCoords(map[1], map[2], stand[1], stand[2], tag .. "_" .. hour) then
          F.face(face)
        end
        if F.rs8(S.gLocalTime + S.Time.hours) ~= hour or F.r8(S.gTimeOfDay) ~= TOD[hour] then
          bad[#bad + 1] = string.format("clock %s, wanted %02d:30 tod=%d", clock(), hour, TOD[hour])
        end
        local before, p0, b0 = safariState(), partyDigest(), bagDigest()
        local ran, texts, battle = headbutt(tag .. "_" .. hour, tag .. "_" .. hour)
        waitFree(60)
        local x, y = F.pos()
        local after = safariState()
        F.L(string.format("  %s at %s: ran=%s battle=%s texts=%s %s -> %s %s", tag, clock(), tostring(ran), tostring(battle),
          table.concat(texts, " / "), before, after, where()))
        if not ran or battle or #texts ~= 1 or texts[1] ~= line or not hasControl() or x ~= stand[1] or y ~= stand[2]
          or after ~= before or partyDigest() ~= p0 or bagDigest() ~= b0 then
          bad[#bad + 1] = string.format("%02d:30 ran=%s battle=%s texts=%s free=%s at (%d,%d) %s -> %s", hour, tostring(ran),
            tostring(battle), table.concat(texts, " / "), tostring(hasControl()), x, y, before, after)
        end
        if battle then runAway(tag) end
      end
      F.check(tag .. ": at 07:30, 13:30, 19:30 and 23:30 only \"" .. line .. "\", no battle, the field back on the stand tile"
        .. (safari and ", Safari balls and steps untouched" or ""), #bad == 0, table.concat(bad, "; "))
      if safari then runScript({ 0x23, (S.ExitSafariMode | 1) & 0xFF, ((S.ExitSafariMode | 1) >> 8) & 0xFF,
        ((S.ExitSafariMode | 1) >> 16) & 0xFF, ((S.ExitSafariMode | 1) >> 24) & 0xFF, 0x02 }); waitFree(60) end
    end
  end
end

local CASES = { solo = caseSolo, topc = caseToPc, fullbox = caseFullBox, mash = caseMash, sides = caseSides,
                edges = caseEdges, notable = caseNoTable }
local ORDER = { "solo", "topc", "mash", "sides", "edges", "fullbox" }
if (os.getenv("PW_CASE_NAME") or "") == "JohtoHeadbuttNoTable" then ORDER = { "notable" } end

F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot", false); F.finish(); return end
  instantText()
  setFlag(FLAG_SYS_PC_LANETTE, true)
  local run = ORDER
  local pick = os.getenv("PW_HB_CASE")
  if pick then run = {} for n in pick:gmatch("[^,]+") do run[#run + 1] = n end end
  F.L("clock at boot: " .. clock())
  for _, name in ipairs(run) do
    F.check("case " .. name .. " exists", CASES[name] ~= nil)
    if CASES[name] then
      F.L("== case " .. name .. " ==")
      CASES[name]()
      F.L(string.format("frames after %s: %d", name, emu.framecount()))
      if F.reportCrash(name .. "_end") then break end
    end
  end
  F.finish()
end)
