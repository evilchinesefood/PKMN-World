-- Every in-game trade in the three regions, played through its own NPC with real input.
--
-- `src/data/trade.h` holds 17 `sIngameTrades` rows and every one of them is wired to a real NPC:
-- four in Hoenn (Rustboro, Fortree, Pacifidlog and the Battle Frontier lounge), nine ported from
-- FireRed (Route 2, Cerulean, Underground Path, Vermilion, Route 11, Route 18, the Cinnabar lab's
-- lounge twice and its experiment room) and four from HGSS (Violet, Goldenrod 6F, Olivine,
-- Blackthorn). No suite had ever talked to any of them. `JohtoTradeOddEgg.lua` drives Emy's
-- Mr. Mime and nothing else; `CeladonRoofDrinkTrade.lua` is an item trade, not a Pokemon one.
--
-- The two regions run different code. Hoenn and Johto use the `ingame_trade` macro
-- (`asm/macros/event.inc:2725`), whose `chooseboxmon SELECT_PC_MON_TRADE` opens the PC storage
-- picker because `OW_CHOOSE_FROM_PC_AND_PARTY` is TRUE, and whose completion line is preceded by
-- `bufferspeciesname STR_VAR_1, VAR_0x8009`. The nine FireRed NPCs instead run
-- `EventScript_ChooseMonForInGameTrade` (`data/event_scripts.s:1967`), which is `special
-- ChoosePartyMon`: the party menu only, no PC. Both end in `CreateInGameTradePokemon` and
-- `DoInGameTradeScene`, and both read `EventScript_ShowReceivedTradeMailToPcStatus` out of
-- `gSpecialVar_Result`, which `BufferInGameTradeMonName` writes on the way back to the field.
--
-- What each trade is measured on, against its own `sIngameTrades` row:
--   * the offer text names the species asked for and the species offered (STR_VAR_1 / STR_VAR_2),
--   * the Pokemon that arrives is the right species at the level of the one handed over, wearing
--     the row's nickname, OT name, OT ID, OT gender, ability number, held item and IVs,
--   * its met location is METLOC_IN_GAME_TRADE (0xFE) and its ball is a POKE BALL,
--   * the Pokemon handed over is gone: a census of party and all PC boxes holds no copy of it,
--   * the NPC's thanks line prints, control returns, no crash screen,
--   * a second visit takes the "already traded" branch and hands over nothing.
--
-- Then the branches that are not a straight trade, on the two script shapes:
--   wrong_mon_hoenn / wrong_mon_kanto   a MAGIKARP offered: the refusal names the wanted species,
--                                       nothing changes hands and the trade is still on offer after
--   egg_offered_hoenn / _kanto          an Egg offered (GetTradeSpecies returns SPECIES_NONE)
--   decline_then_accept                 NO at the offer, then a real trade on the next visit
--   mail_to_party                       PLUSLE's WOOD MAIL arrives attached, readable in the party
--   mail_to_pc                          the same trade taking a boxed VOLBEAT: the Mail cannot ride
--                                       a box mon, so it goes to the PC MAILBOX and the script says so
--   held_item_given_away                a held item on the offered Pokemon leaves with it
--   reset_after_trade                   save and soft reset after the trade, then Continue
--   mash                                a seeded mash of A, B, Start, Select, L, R and the D-pad
--                                       across one whole trade
--
-- Setup is coordinate warps, `createmon` and flag writes. Every A, every YES/NO, every pick in the
-- party menu and the storage picker and every mash key is real input.
--
-- `PW_TRADE_ONLY=<substring>` runs matching scenarios only; `PW_TRADE_SEED=<n>` reseeds the mash.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/IngameTradeRegionsStress.lua

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "IngameTradeRegionsStress")

local ONLY = os.getenv("PW_TRADE_ONLY")
local SEED = tonumber(os.getenv("PW_TRADE_SEED") or "18")

local CONTEXT_SHUTDOWN = 2
local PARTY_SIZE = 6
local BOXES, PER_BOX = 14, 30
local MON = S.Pokemon.size
local METLOC_IN_GAME_TRADE = 0xFE
local ITEM_POKE_BALL = 1
local SPECIES_MAGIKARP, SPECIES_WOBBUFFET = 129, 202

-- ---- memory ---------------------------------------------------------------------------------
local function slot(i) return S.gParties + i * MON end
local function boxAddr(i) return F.r32(S.gPokemonStoragePtr) + 4 + i * S.BoxPokemon.size end
local function partyCount() return F.r8(S.gPartiesCount) end

local function order(p)
  local o = {}
  for i = 0, 3 do o[i] = F.r8(S.sSubstructOffsets + i * 24 + p % 24) * 3 end
  return o
end
local function words(a)
  local key = F.r32(a) ~ F.r32(a + 4)
  local w = {}
  for i = 0, 11 do w[i] = F.r32(a + 32 + i * 4) ~ key end
  return w, order(F.r32(a))
end
local function checksumOk(a)
  local w = words(a)
  local sum = 0
  for i = 0, 11 do sum = sum + (w[i] & 0xFFFF) + (w[i] >> 16) end
  return (sum & 0xFFFF) == F.r16(a + 28)
end

-- Gen 3 text to ASCII.
local CH = {}
for i = 0, 9 do CH[0xA1 + i] = string.char(48 + i) end
for i = 0, 25 do CH[0xBB + i] = string.char(65 + i); CH[0xD5 + i] = string.char(97 + i) end
CH[0x00] = " "; CH[0xAB] = "!"; CH[0xAC] = "?"; CH[0xAD] = "."; CH[0xAE] = "-"; CH[0xB0] = "..."
CH[0xB4] = "'"; CH[0xB8] = ","; CH[0x1B] = "e"; CH[0xF0] = ":"; CH[0xB7] = "$"; CH[0xB5] = "'"
CH[0xFE] = " "; CH[0xFA] = " "; CH[0xFB] = " "
local function decode(base, max)
  local s, i = {}, 0
  while i < (max or 400) do
    local c = F.r8(base + i)
    if c == 0xFF then break end
    if c == 0xFC then
      local k = F.r8(base + i + 1)
      i = i + ((k == 0x04) and 4 or (k == 0x0B or k == 0x10) and 3
        or (k == 0x07 or k == 0x09 or k == 0x0A or k == 0x0F or k >= 0x15) and 1 or 2)
    else
      s[#s + 1] = CH[c] or "?"
    end
    i = i + 1
  end
  return (table.concat(s):gsub("%s+", " "))
end
local function text() return decode(S.gStringVar4, 400) end

-- Everything the summary screen would show about a party member, read from its own bytes.
local function info(a)
  local w, o = words(a)
  local g0, g2, m0, m1, m2 = w[o[0]], w[o[0] + 2], w[o[3]], w[o[3] + 1], w[o[3] + 2]
  return {
    present = (F.r8(a + 19) & 0x02) ~= 0,
    egg = (F.r8(a + 19) & 0x04) ~= 0,
    personality = F.r32(a),
    species = g0 & 0x7FF,
    heldItem = (g0 >> 16) & 0x3FF,
    ball = (g2 >> 16) & 0x3F,
    friendship = (g2 >> 8) & 0xFF,
    otId = F.r32(a + 4),
    nickname = decode(a + 8, 10),
    otName = decode(a + 20, 7),
    metLocation = (m0 >> 8) & 0xFF,
    metLevel = (m0 >> 16) & 0x7F,
    otGender = (m0 >> 31) & 1,
    ivs = { m1 & 31, (m1 >> 5) & 31, (m1 >> 10) & 31, (m1 >> 15) & 31, (m1 >> 20) & 31, (m1 >> 25) & 31 },
    abilityNum = (m2 >> 29) & 3,
    level = F.r8(a + S.Pokemon.level),
    mail = F.r8(a + S.Pokemon.level + 1),
    sum = checksumOk(a),
  }
end
local function describe(m)
  return string.format("sp=%d lv=%d nick=%s ot=%s otId=%08X otG=%d met=0x%02X ball=%d item=%d ab=%d mail=%d sum=%s",
    m.species, m.level, m.nickname, m.otName, m.otId, m.otGender, m.metLocation, m.ball, m.heldItem,
    m.abilityNum, m.mail, m.sum and "ok" or "BAD")
end

-- Every personality the player owns, party and all 14 boxes: a trade must remove exactly one and
-- add exactly one.
local function census()
  local c = {}
  for i = 0, PARTY_SIZE - 1 do
    local a = slot(i)
    if (F.r8(a + 19) & 0x02) ~= 0 then c[F.r32(a)] = (c[F.r32(a)] or 0) + 1 end
  end
  for i = 0, BOXES * PER_BOX - 1 do
    local a = boxAddr(i)
    if (F.r8(a + 19) & 0x02) ~= 0 then c[F.r32(a)] = (c[F.r32(a)] or 0) + 1 end
  end
  return c
end
local function countOf(c) local n = 0; for _, v in pairs(c) do n = n + v end; return n end

-- ---- script driving -------------------------------------------------------------------------
local SCRIPT_BUF = S.gStringVar4 + 960
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end
local function scriptLive()
  local p = F.r32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr)
  return F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_SHUTDOWN and p >= 0x08000000 and p < 0x0A000000
end
local function fieldFree() return F.ow() and not scriptLive() and F.r8(S.sLockFieldControls) == 0 end
local function runScript(bytes, frames)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, 0)
  for _ = 1, 400 do F.idle(2); if F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN then break end end
  F.idle(frames or 6)
end
local function createMon(slotId, species, level, moves)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = slotId
  le16(b, species); le16(b, level)
  if moves then
    le32(b, (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
    for k = 1, 4 do le16(b, moves[k] or 0) end
  else
    le32(b, 0)   -- no override: the species' own level-up moveset
  end
  b[#b + 1] = 0x02
  runScript(b)
end
local function addItem(id, qty)
  local b = { 0x44 }; le16(b, id); le16(b, qty or 1); b[#b + 1] = 0x02
  runScript(b)
end
local function clearParty()
  for i = 0, PARTY_SIZE - 1 do for o = 0, MON - 4, 4 do F.w32(slot(i) + o, 0) end end
  F.w8(S.gPartiesCount, 0)
end
local function clearBoxes()
  for i = 0, BOXES * PER_BOX - 1 do
    local a = boxAddr(i)
    for o = 0, S.BoxPokemon.size - 4, 4 do F.w32(a + o, 0) end
  end
end
local function flagAddr(id)
  if id >= 0x6000 then return F.sb3() + S.SaveBlock3.johtoFlags + ((id - 0x6000) // 8) end
  return F.sb1() + S.SaveBlock1.flags + (id // 8)
end
local function flagSet(id, on)
  local a, m = flagAddr(id), 1 << (id % 8)
  F.w8(a, on and (F.r8(a) | m) or (F.r8(a) & ~m & 0xFF))
end
local function flagGet(id) return (F.r8(flagAddr(id)) & (1 << (id % 8))) ~= 0 end
local function warpXY(g, m, x, y, tag)
  for _ = 1, 3 do
    runScript({ 0x39, g, m, 0xFF, x & 0xFF, x >> 8, y & 0xFF, y >> 8, 0x27, 0x02 }, 2)
    for _ = 1, 700 do
      F.idle(2)
      local px, py = F.pos()
      if F.ow() and F.grp() == g and F.mapn() == m and px == x and py == y and fieldFree() then F.idle(30); return true end
    end
  end
  F.shot(tag .. "_warpfail")
  return false
end
local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function giveEgg(species)
  runScript({ 0x7A, species & 0xFF, species >> 8, 0x02 })
  F.idle(20)
end
local function instantText()
  local a = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(a, (F.r16(a) & ~7) | 3)
end

-- Save from the Start wheel, the way a player does.
local USM_ICO_SAVE = 7
local SAVE_SENTINEL = 0x5A5A
local function driveSave()
  F.w16(S.gSaveAttemptStatus, SAVE_SENTINEL)
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_SAVE) then return "noicon" end
  for i = 1, 3000 do
    if F.r16(S.gSaveAttemptStatus) ~= SAVE_SENTINEL then
      F.idle(30)
      for _ = 1, 6 do F.press("B", 2); F.idle(20) end
      return F.r16(S.gSaveAttemptStatus) == 1 and "done" or "failed"
    end
    if i % 20 == 1 then joypad.set({ A = true }) else joypad.set({}) end
    emu.frameadvance()
  end
  return "timeout"
end

local function findTask(fn)
  for i = 0, S.Task.count - 1 do
    local a = S.gTasks + i * S.Task.stride
    if F.r8(a + S.Task.isActive) ~= 0 and (F.r32(a + S.Task.func) & ~1) == (fn & ~1) then return a end
  end
  return nil
end
local function yesNoUp() return findTask(S.Task_HandleYesNoInput) ~= nil end

-- ---- pickers ----------------------------------------------------------------------------------
-- The storage picker (Hoenn and Johto) opens on box 1 slot 0; the party column is `sCursorArea` 1.
-- The party menu (the nine FireRed NPCs) opens on slot 0 already. `where` is "party0" or "box0".
local function pickMon(tag, storage, where)
  return function()
    for _ = 1, 400 do F.idle(1); if not F.ow() then break end end
    F.idle(140)
    F.shot(tag .. "_picker")
    if storage then
      F.L(string.format("  %s picker opens area=%d pos=%d", tag, F.rs8(S.sCursorArea), F.rs8(S.sCursorPosition)))
      if where == "party0" then
        F.press("Left", 2); F.idle(30)
        for _ = 1, 10 do
          if F.rs8(S.sCursorArea) == 1 and F.rs8(S.sCursorPosition) == 0 then break end
          F.press("Up", 2); F.idle(20)
        end
      end
      F.L(string.format("  %s picks area=%d pos=%d", tag, F.rs8(S.sCursorArea), F.rs8(S.sCursorPosition)))
    end
    F.press("A", 2); F.idle(60)
    F.press("A", 2); F.idle(40)
  end
end

-- Talk to an NPC and answer its prompts. `answers` is a list of "yes"/"no" for each YES/NO box,
-- `screens` a list of functions, one per full-screen detour (the picker). The trade animation is
-- long, so the budget is generous and the driver only presses A when nothing else is up.
local function converse(o)
  local answers, screens = o.answers or {}, o.screens or {}
  local used, calm, last = 0, 0, nil
  o.said, o.prompts = o.said or {}, o.prompts or {}
  local function note()
    local s = text()
    if s ~= last then last = s; if #s > 0 then o.said[#o.said + 1] = s; F.L("  " .. o.tag .. " | " .. s) end end
  end
  for f = 1, o.budget or 9000 do
    note()
    if F.reportCrash(o.tag) then return false end
    if not F.ow() and screens[1] then
      o.prompts[#o.prompts + 1] = "screen"
      table.remove(screens, 1)()
      calm = 0
    elseif yesNoUp() then
      F.idle(10)
      used = used + 1
      local a = answers[used]
      o.prompts[#o.prompts + 1] = "yesno:" .. tostring(a)
      if a == "yes" then
        for _ = 1, 4 do if F.mcur() == 0 then break end F.press("Up", 2); F.idle(8) end
        F.press("A", 2)
      else
        F.press("B", 2)
      end
      for _ = 1, 160 do F.idle(1); if not yesNoUp() then break end end
      F.idle(20)
      calm = 0
    elseif fieldFree() then
      calm = calm + 1
      if calm >= 40 then return true end
      F.idle(1)
    else
      calm = 0
      if f % 16 == 0 then F.press("A", 2) else F.idle(1) end
    end
  end
  F.shot(o.tag .. "_stuck")
  return false
end
local function saidAll(o) return table.concat(o.said, " | ") end
local function saidHas(o, s) return saidAll(o):upper():find(s:upper(), 1, true) ~= nil end

-- Face whichever map object is standing next to the player. Two of the traders wander (Blackthorn's
-- Emy and Route 11's Turner), so a blind "face Up" can end up addressing the wall. The player's own
-- object and the follower (local id 254) are skipped.
local function faceNeighbour(tag, fallback)
  for _ = 1, 300 do
    local px, py = F.pos()
    for i = 0, 15 do
      local b = S.gObjectEvents + i * S.ObjectEvent.stride
      if (F.r8(b) & 1) == 1 and F.r8(b + S.ObjectEvent.localId) ~= 254 then
        local ox, oy = F.rs16(b + S.ObjectEvent.x) - 7, F.rs16(b + S.ObjectEvent.y) - 7
        if ox == px and oy == py - 1 then F.face("Up"); return true end
        if ox == px and oy == py + 1 then F.face("Down"); return true end
        if ox == px - 1 and oy == py then F.face("Left"); return true end
        if ox == px + 1 and oy == py then F.face("Right"); return true end
      end
    end
    F.idle(4)
  end
  F.L("  " .. tag .. ": nobody came to stand next to the player")
  F.face(fallback or "Up")
  return false
end

-- Stand below the NPC, face it and run the conversation.
local function visit(t, tag, answers, screens, budget)
  if not warpXY(t.grp, t.num, t.x, t.y, tag) then
    F.check(tag .. ": reach the trader", false, string.format("%d/%d", F.grp(), F.mapn()))
    return nil
  end
  faceNeighbour(tag)
  F.idle(10)
  -- Wipe the message buffer BEFORE the first A, not after: the NPC's opening line is already
  -- expanded into gStringVar4 by the time the script has taken the field, so a wipe inside the
  -- conversation driver would throw away the one line the offer is measured on.
  F.w8(S.gStringVar4, 0xFF)
  -- Press A until the NPC's script actually takes the field. Without this the conversation driver
  -- below sees a free field on its first frame and reports "done" before anyone has spoken.
  local talking = false
  for _ = 1, 6 do
    F.press("A", 2)
    for _ = 1, 90 do F.idle(1); if not fieldFree() then talking = true; break end end
    if talking then break end
    faceNeighbour(tag)
  end
  F.check(tag .. ": the trader answers A", talking, where())
  local o = { tag = tag, answers = answers, screens = screens, budget = budget }
  local ok = converse(o)
  F.check(tag .. ": control returns", ok, table.concat(o.prompts, ","))
  F.check(tag .. ": no crash screen", not F.crashScreen())
  return o
end


-- ---- the summary screen ------------------------------------------------------------------------
-- What the player actually reads about a traded Pokemon. The trade data is checked from RAM above;
-- this opens the real summary for party slot 0 through the Start wheel, shoots the info page and
-- then pages right to the trainer memo, which must read "Met in a trade" for METLOC_IN_GAME_TRADE
-- (`sText_MemoTraded`, src/swsh_summary_screen.c:500) because the Pokemon is an outsider.
local USM_ICO_PARTY = 1
local function inSummary()
  return F.cb2() ~= (S.CB2_UpdatePartyMenu & ~1) and not F.ow()
end
local FLAG_SYS_POKEMON_GET = 0x948
local function summaryOf(tag)
  local memo = ""
  -- The POKEMON icon only joins the Start wheel once the game thinks the player owns a Pokemon;
  -- a debug-built party does not set that flag, so set it the way a script would.
  runScript({ 0x29, FLAG_SYS_POKEMON_GET & 0xFF, FLAG_SYS_POKEMON_GET >> 8, 0x02 })
  F.w8(S.gStringVar3, 0xFF)
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_PARTY) then return "noicon" end
  F.press("A", 2)
  for _ = 1, 200 do F.idle(3); if F.cb2() == (S.CB2_UpdatePartyMenu & ~1) then break end end
  F.idle(60)
  F.press("A", 2); F.idle(40)
  F.press("A", 2)
  for _ = 1, 200 do F.idle(3); if inSummary() then break end end
  F.idle(140)
  F.shot(tag .. "_summary_info")
  for _ = 1, 6 do
    local t = decode(S.gStringVar3, 160)
    if t:find("trade", 1, true) or t:find("Met ", 1, true) or t:find("atched", 1, true) then memo = t; break end
    F.press("Right", 2); F.idle(80)
  end
  F.idle(40)
  F.shot(tag .. "_summary_memo")
  for _ = 1, 30 do
    if F.ow() then break end
    F.press("B", 2); F.idle(30)
  end
  for _ = 1, 400 do if fieldFree() then break end; F.press("B", 2); F.idle(6) end
  return memo
end

-- ---- the table --------------------------------------------------------------------------------
-- grp/num from data/maps/map_groups.json; x,y is the walkable tile below the NPC (collision
-- checked against the layout's blockdata); every field after that is the `sIngameTrades` row.
local TRADES = {
  { tag = "rustboro_seedot", flag = 0x099,   grp = 11, num = 10, x = 6,  y = 5,  box = true,
    want = 280, give = 273, nick = "DOTS",     ot = "KOBE",    otG = 0, otId = 38726, item = 515, ab = 1,
    ivs = { 5, 4, 5, 4, 4, 4 }, askOf = "RALTS",    askTo = "SEEDOT" },
  { tag = "fortree_plusle", flag = 0x09B,    grp = 12, num = 0,  x = 1,  y = 4,  box = true,
    want = 313, give = 311, nick = "PLUSES",   ot = "ROMAN",   otG = 0, otId = 73996, item = 203, ab = 0,
    ivs = { 4, 4, 4, 5, 5, 4 }, askOf = "VOLBEAT",  askTo = "PLUSLE",  mail = true },
  { tag = "pacifidlog_horsea", flag = 0x09A, grp = 7,  num = 4,  x = 4,  y = 3,  box = true,
    want = 371, give = 116, nick = "SEASOR",   ot = "SKYLAR",  otG = 0, otId = 46285, item = 204, ab = 0,
    ivs = { 5, 4, 4, 4, 5, 4 }, askOf = "BAGON",    askTo = "HORSEA",  mail = true },
  { tag = "frontier_meowth", flag = 0x09C,   grp = 26, num = 48, x = 2,  y = 5,  box = true,
    want = 300, give = 52,  nick = "MEOWOW",   ot = "ISIS",    otG = 1, otId = 91481, item = 210, ab = 0,
    ivs = { 4, 5, 4, 5, 4, 4 }, askOf = "SKITTY",   askTo = "MEOWTH",  mail = true },
  { tag = "route2_mrmime", flag = 0xC88,     grp = 49, num = 1,  x = 7,  y = 3,  box = false,
    want = 63,  give = 122, nick = "MIMIEN",   ot = "REYLEY",  otG = 0, otId = 1985,  item = 0,   ab = 0,
    ivs = { 20, 15, 17, 24, 23, 22 }, askOf = "ABRA", askTo = "MR. MIME" },
  { tag = "cerulean_jynx", flag = 0xC8A,     grp = 41, num = 2,  x = 2,  y = 3,  box = false,
    want = 61,  give = 124, nick = "ZYNX",     ot = "DONTAE",  otG = 0, otId = 36728, item = 209, ab = 0,
    ivs = { 18, 17, 18, 22, 25, 21 }, askOf = "POLIWHIRL", askTo = "JYNX", mail = true },
  { tag = "underground_nidoran", flag = 0xC8B, grp = 35, num = 30, x = 5, y = 7, box = false,
    want = 32,  give = 29,  nick = "MS. NIDO", ot = "SAIGE",   otG = 1, otId = 63184, item = 137, ab = 0,
    ivs = { 22, 18, 25, 19, 15, 22 }, askOf = "NIDORAN", askTo = "NIDORAN" },
  { tag = "vermilion_farfetchd", flag = 0xC8D, grp = 43, num = 4, x = 4, y = 5, box = false,
    want = 21,  give = 83,  nick = "CH'DING",  ot = "ELYSSA",  otG = 0, otId = 8810,  item = 393, ab = 0,
    ivs = { 20, 25, 21, 24, 15, 20 }, askOf = "SPEAROW", askTo = "FARFETCH" },
  { tag = "route11_nidorina", flag = 0xC91,  grp = 56, num = 1,  x = 7,  y = 4,  box = false,
    want = 33,  give = 30,  nick = "NINA",     ot = "TURNER",  otG = 0, otId = 13637, item = 0,   ab = 0,
    ivs = { 22, 25, 18, 19, 22, 15 }, askOf = "NIDORINO", askTo = "NIDORINA" },
  { tag = "route18_lickitung", flag = 0xC97, grp = 60, num = 1,  x = 5,  y = 4,  box = false,
    want = 55,  give = 108, nick = "MARC",     ot = "HADEN",   otG = 0, otId = 1239,  item = 0,   ab = 0,
    ivs = { 24, 19, 21, 15, 23, 21 }, askOf = "GOLDUCK", askTo = "LICKITUNG" },
  { tag = "cinnabar_electrode", flag = 0xCB4, grp = 46, num = 2, x = 4,  y = 7,  box = false,
    want = 26,  give = 101, nick = "ESPHERE",  ot = "CLIFTON", otG = 0, otId = 50298, item = 0,   ab = 1,
    ivs = { 19, 16, 18, 25, 25, 19 }, askOf = "RAICHU", askTo = "ELECTRODE" },
  { tag = "cinnabar_tangela", flag = 0xCB5,  grp = 46, num = 2,  x = 10, y = 6,  box = false,
    want = 48,  give = 114, nick = "TANGENY",  ot = "NORMA",   otG = 1, otId = 60042, item = 143, ab = 0,
    ivs = { 22, 17, 25, 16, 23, 20 }, askOf = "VENONAT", askTo = "TANGELA" },
  { tag = "cinnabar_seel", flag = 0xCB6,     grp = 46, num = 4,  x = 11, y = 9,  box = false,
    want = 77,  give = 86,  nick = "SEELOR",   ot = "GARETT",  otG = 0, otId = 9853,  item = 0,   ab = 0,
    ivs = { 24, 15, 22, 16, 23, 22 }, askOf = "PONYTA", askTo = "SEEL" },
  { tag = "goldenrod_machop", flag = 0x60C9,  grp = 84, num = 9,  x = 13, y = 11, box = true,
    want = 96,  give = 66,  nick = "MUSCLE",   ot = "MIKE",    otG = 0, otId = 37460, item = 418, ab = 0,
    ivs = { 20, 24, 18, 15, 17, 22 }, askOf = "DROWZEE", askTo = "MACHOP" },
  { tag = "olivine_voltorb", flag = 0x613F,   grp = 88, num = 2,  x = 4,  y = 5,  box = true,
    want = 98,  give = 100, nick = "VOLTY",    ot = "KYLE",    otG = 0, otId = 48926, item = 0,   ab = 0,
    ivs = { 19, 16, 18, 22, 20, 24 }, askOf = "KRABBY", askTo = "VOLTORB" },
  { tag = "violet_onix", flag = 0x6030,       grp = 78, num = 1,  x = 7,  y = 6,  box = true,
    want = 69,  give = 95,  nick = "ROCKY",    ot = "RUDY",    otG = 0, otId = 21847, item = 521, ab = 1,
    ivs = { 22, 17, 30, 13, 9, 21 }, askOf = "BELLSPROUT", askTo = "ONIX" },
  { tag = "blackthorn_mrmime", flag = 0x61B1, grp = 94, num = 2,  x = 2,  y = 5,  box = true,
    want = 85,  give = 122, nick = "MIMIEN",   ot = "EMY",     otG = 1, otId = 10283, item = 468, ab = 0,
    ivs = { 4, 4, 4, 5, 5, 4 }, askOf = "DODRIO", askTo = "MR. MIME" },
}

local function wanted(tag) return (not ONLY) or tag:find(ONLY, 1, true) ~= nil end

-- ---- one whole trade ---------------------------------------------------------------------------
local LEVEL = 23
local function playTrade(t)
  local tag = t.tag
  clearParty(); clearBoxes()
  flagSet(t.flag, false)
  createMon(0, t.want, LEVEL)
  F.idle(20)
  local givenPid = F.r32(slot(0))
  local before = census()

  local o = visit(t, tag, { "yes" }, { pickMon(tag, t.box, "party0") })
  if not o then return end
  F.shot(tag .. "_after")

  F.check(tag .. ": the offer names the " .. t.askOf .. " wanted", saidHas(o, t.askOf), saidAll(o))
  F.check(tag .. ": the offer names the " .. t.askTo .. " offered", saidHas(o, t.askTo), saidAll(o))

  local m = info(slot(0))
  F.L("  " .. tag .. " got: " .. describe(m))
  F.check(tag .. ": a " .. t.askTo .. " arrives with a valid checksum",
    m.present and m.species == t.give and m.sum, describe(m))
  F.check(tag .. ": it is the level of the Pokemon handed over", m.level == LEVEL, describe(m))
  F.check(tag .. ": nickname " .. t.nick, m.nickname:upper() == t.nick, m.nickname)
  F.check(tag .. ": OT " .. t.ot .. " (" .. (t.otG == 1 and "F" or "M") .. ")",
    m.otName:upper() == t.ot and m.otGender == t.otG, m.otName .. "/" .. m.otGender)
  F.check(tag .. ": OT ID " .. (t.otId & 0xFFFF), (m.otId & 0xFFFF) == (t.otId & 0xFFFF),
    string.format("%08X", m.otId))
  F.check(tag .. ": met as an in-game trade", m.metLocation == METLOC_IN_GAME_TRADE,
    string.format("0x%02X", m.metLocation))
  F.check(tag .. ": in a POKE BALL", m.ball == ITEM_POKE_BALL, "ball=" .. m.ball)
  F.check(tag .. ": holds item " .. t.item, m.heldItem == t.item, "item=" .. m.heldItem)
  F.check(tag .. ": ability number " .. t.ab, m.abilityNum == t.ab, "ab=" .. m.abilityNum)
  local ivOk = true
  for i = 1, 6 do if m.ivs[i] ~= t.ivs[i] then ivOk = false end end
  F.check(tag .. ": the row's IVs", ivOk, table.concat(m.ivs, "/"))
  if t.mail then
    F.check(tag .. ": the MAIL came with it", m.mail ~= 0xFF and m.heldItem == t.item,
      "mail=" .. m.mail .. " item=" .. m.heldItem)
  end

  local after = census()
  F.check(tag .. ": the Pokemon handed over is gone", after[givenPid] == nil,
    "copies left=" .. tostring(after[givenPid]))
  F.check(tag .. ": one Pokemon in, one out", countOf(after) == countOf(before),
    string.format("%d -> %d", countOf(before), countOf(after)))
  F.check(tag .. ": the NPC thanks the player", #o.said >= 2, saidAll(o))
  F.check(tag .. ": the trade's own flag is set", flagGet(t.flag), string.format("flag 0x%03X", t.flag))

  -- Second visit: the "already traded" branch, and nothing more handed over.
  local o2 = visit(t, tag .. "_again", {}, {}, 2500)
  if o2 then
    F.check(tag .. "_again: the NPC says something and offers nothing",
      #o2.said > 0 and #o2.prompts == 0, saidAll(o2) .. " // " .. table.concat(o2.prompts, ","))
    F.check(tag .. "_again: no second Pokemon", partyCount() == 1 and info(slot(0)).species == t.give,
      "party=" .. partyCount())
  end
end

-- ---- run ----------------------------------------------------------------------------------------
F.run(function()
  if not F.boot(100) then F.check("boot", false); F.finish(); return end
  instantText()

  for _, t in ipairs(TRADES) do
    if wanted(t.tag) then playTrade(t) end
  end

  -- ---- the branches that are not a straight trade ------------------------------------------------
  local HOENN = TRADES[1]   -- Rustboro, the storage picker
  local KANTO = TRADES[5]   -- Route 2, the party menu

  for _, c in ipairs({ { HOENN, "hoenn" }, { KANTO, "kanto" } }) do
    local t, which = c[1], c[2]

    if wanted("wrong_mon_" .. which) then
      local tag = "wrong_mon_" .. which
      clearParty(); clearBoxes()
      flagSet(t.flag, false)
      createMon(0, SPECIES_MAGIKARP, LEVEL)
      F.idle(20)
      local pid = F.r32(slot(0))
      local o = visit(t, tag, { "yes" }, { pickMon(tag, t.box, "party0") }, 4000)
      if o then
        F.check(tag .. ": the refusal names the " .. t.askOf .. " wanted", saidHas(o, t.askOf), saidAll(o))
        F.check(tag .. ": the MAGIKARP is still here",
          partyCount() == 1 and F.r32(slot(0)) == pid and info(slot(0)).species == SPECIES_MAGIKARP,
          describe(info(slot(0))))
        -- The trade is still on offer: the next visit asks again rather than taking the done branch.
        local o2 = visit(t, tag .. "_still_offered", { "no" }, {}, 3000)
        if o2 then
          F.check(tag .. ": the trade is still on offer afterwards", saidHas(o2, t.askTo), saidAll(o2))
        end
      end
    end

    if wanted("egg_offered_" .. which) then
      local tag = "egg_offered_" .. which
      clearParty(); clearBoxes()
      flagSet(t.flag, false)
      -- A real Egg, from the game's own `giveegg` script command.
      createMon(0, t.want, LEVEL)
      F.idle(20)
      giveEgg(SPECIES_MAGIKARP)
      local n = partyCount()
      F.L(string.format("  %s: party=%d slot1 egg=%s", tag, n, tostring(info(slot(1)).egg)))
      if n >= 2 and info(slot(1)).egg then
        -- Put the Egg in slot 0 so both pickers land on it with no navigation.
        for o = 0, MON - 4, 4 do
          local a, b = slot(0) + o, slot(1) + o
          local x = F.r32(a); F.w32(a, F.r32(b)); F.w32(b, x)
        end
        local o = visit(t, tag, { "yes" }, { pickMon(tag, t.box, "party0") }, 4000)
        if o then
          F.check(tag .. ": an Egg is refused, not traded", info(slot(0)).egg, describe(info(slot(0))))
          F.check(tag .. ": the refusal names the " .. t.askOf .. " wanted", saidHas(o, t.askOf), saidAll(o))
        end
      else
        F.check(tag .. ": the debug Give Egg produced an Egg", false, "party=" .. n)
      end
    end
  end

  -- Decline, then come back and trade for real.
  if wanted("decline_then_accept") then
    local t = TRADES[15]    -- Olivine, Voltorb for Krabby
    clearParty(); clearBoxes()
    flagSet(t.flag, false)
    createMon(0, t.want, LEVEL); F.idle(20)
    local o = visit(t, "decline_then_accept_no", { "no" }, {}, 3000)
    if o then
      F.check("decline_then_accept: NO leaves the Pokemon alone",
        partyCount() == 1 and info(slot(0)).species == t.want, describe(info(slot(0))))
      local o2 = visit(t, "decline_then_accept_yes", { "yes" },
        { pickMon("decline_then_accept", t.box, "party0") })
      if o2 then
        F.check("decline_then_accept: the trade still works on the next visit",
          info(slot(0)).species == t.give, describe(info(slot(0))))
      end
    end
  end

  -- A boxed Pokemon handed over for a Mail trade: the Mail cannot ride a box mon, so TradeMons
  -- sends it to the PC MAILBOX and the script must say which of the two lines applies.
  if wanted("mail_to_pc") then
    local t = TRADES[2]     -- Fortree, PLUSLE with WOOD MAIL for a VOLBEAT
    clearParty(); clearBoxes()
    flagSet(t.flag, false)
    createMon(0, SPECIES_WOBBUFFET, LEVEL)   -- a party member so the player is not left empty
    createMon(1, t.want, LEVEL)
    F.idle(20)
    -- Move the VOLBEAT into box 1 slot 0 and leave the party at one.
    local src, dst = slot(1), boxAddr(0)
    for o = 0, S.BoxPokemon.size - 4, 4 do F.w32(dst + o, F.r32(src + o)) end
    for o = 0, MON - 4, 4 do F.w32(src + o, 0) end
    F.w8(S.gPartiesCount, 1)
    F.w8(F.r32(S.gPokemonStoragePtr), 0)   -- the picker opens on the current box: make it box 1
    F.idle(10)
    local o = visit(t, "mail_to_pc", { "yes" }, { pickMon("mail_to_pc", true, "box0") })
    if o then
      F.shot("mail_to_pc_after")
      F.check("mail_to_pc: the script reports where the MAIL went",
        saidHas(o, "MAIL was sent to your PC") or saidHas(o, "MAIL couldn't be saved"), saidAll(o))
      -- The PLUSLE lands in the box the VOLBEAT left, and carries no Mail of its own there.
      local b = info(boxAddr(0))
      F.L("  mail_to_pc box slot: " .. describe(b))
      F.check("mail_to_pc: the PLUSLE is in the box", b.species == t.give, describe(b))
      F.check("mail_to_pc: nothing was lost", countOf(census()) == 2, "owned=" .. countOf(census()))
    end
  end

  -- A held item on the Pokemon handed over leaves with it.
  if wanted("held_item_given_away") then
    local t = TRADES[14]    -- Goldenrod, MACHOP for a DROWZEE
    clearParty(); clearBoxes()
    flagSet(t.flag, false)
    createMon(0, t.want, LEVEL); F.idle(20)
    addItem(143, 1)         -- STARDUST
    local before = F.itemCount(143)
    -- No script command gives a held item here, so the Growth word is written straight and the
    -- checksum fixed up. The item then leaves with the Pokemon through the real trade.
    local a = slot(0)
    local key = F.r32(a) ~ F.r32(a + 4)
    local o0 = order(F.r32(a))[0]
    local old = F.r32(a + 32 + o0 * 4) ~ key
    local new = (old & ~(0x3FF << 16)) | (143 << 16)
    F.w32(a + 32 + o0 * 4, new ~ key)
    local d = (new & 0xFFFF) + (new >> 16) - (old & 0xFFFF) - (old >> 16)
    F.w16(a + 28, (F.r16(a + 28) + d) & 0xFFFF)
    F.idle(10)
    F.check("held_item_given_away: the offered Pokemon holds a STARDUST", info(slot(0)).heldItem == 143,
      "item=" .. info(slot(0)).heldItem)
    local conv = visit(t, "held_item_given_away", { "yes" }, { pickMon("held_item_given_away", t.box, "party0") })
    if conv then
      local m = info(slot(0))
      F.check("held_item_given_away: the MACHOP arrives holding its own MACHO BRACE",
        m.species == t.give and m.heldItem == t.item, describe(m))
      F.check("held_item_given_away: the STARDUST did not come back to the Bag",
        F.itemCount(143) == before, string.format("%d -> %d", before, F.itemCount(143)))
    end
  end

  -- Save and soft reset right after the trade, then Continue: the trade is neither lost nor doubled.
  if wanted("reset_after_trade") then
    local t = TRADES[16]    -- Violet, ONIX for a BELLSPROUT
    clearParty(); clearBoxes()
    flagSet(t.flag, false)
    createMon(0, t.want, LEVEL); F.idle(20)
    local conv = visit(t, "reset_after_trade", { "yes" }, { pickMon("reset_after_trade", t.box, "party0") })
    if conv then
      local m = info(slot(0))
      F.check("reset_after_trade: the ONIX arrived", m.species == t.give, describe(m))
      local pid = m.personality
      F.check("reset_after_trade: the file saved from the Start wheel", driveSave() == "done")
      F.shot("reset_after_trade_saved")
      -- Soft reset with the real key chord, then Continue.
      for _ = 1, 8 do joypad.set({ A = true, B = true, Start = true, Select = true }); emu.frameadvance() end
      joypad.set({})
      F.idle(60)
      F.check("reset_after_trade: continued to the field", F.boot(nil, true))
      F.idle(120)
      F.shot("reset_after_trade_continued")
      local m2 = info(slot(0))
      F.L("  after Continue: " .. describe(m2))
      F.check("reset_after_trade: the ONIX survived the reset",
        m2.species == t.give and m2.personality == pid and m2.sum, describe(m2))
      F.check("reset_after_trade: it was not doubled", countOf(census()) == 1, "owned=" .. countOf(census()))
    end
  end

  -- The summary screen of a traded Pokemon, read on the real page.
  if wanted("summary_screen") then
    local t = TRADES[2]     -- Fortree, PLUSLE with WOOD MAIL
    clearParty(); clearBoxes()
    flagSet(t.flag, false)
    createMon(0, t.want, LEVEL); F.idle(20)
    local conv = visit(t, "summary_screen", { "yes" }, { pickMon("summary_screen", t.box, "party0") })
    if conv then
      local m = info(slot(0))
      F.check("summary_screen: the PLUSLE arrived with its MAIL",
        m.species == t.give and m.heldItem == t.item and m.mail ~= 0xFF, describe(m))
      local memo = summaryOf("summary_screen")
      F.L("  summary memo: " .. memo)
      F.check("summary_screen: the memo reads \"Met in a trade\"",
        memo:lower():find("met in a trade", 1, true) ~= nil, memo)
      F.check("summary_screen: the field comes back", fieldFree(), where())
    end
  end

  -- A seeded mash across one whole trade.
  if wanted("mash") then
    local t = TRADES[11]    -- Cinnabar lounge, ELECTRODE for a RAICHU, the party-menu path
    clearParty(); clearBoxes()
    flagSet(t.flag, false)
    createMon(0, t.want, LEVEL); F.idle(20)
    if warpXY(t.grp, t.num, t.x, t.y, "mash") then
      faceNeighbour("mash")
      local keys = { "A", "B", "Start", "Select", "L", "R", "Up", "Down", "Left", "Right" }
      local rnd = SEED
      local function nextKey()
        rnd = (rnd * 1103515245 + 12345) & 0x7FFFFFFF
        return keys[((rnd >> 16) % #keys) + 1]
      end
      F.press("A", 2)
      for i = 1, 9000 do
        if F.crashScreen() then break end
        if i % 7 == 0 then
          local k = nextKey()
          -- Start alone dismisses a crash screen, so never press it blind before the check above.
          joypad.set({ [k] = true })
        else
          joypad.set({})
        end
        emu.frameadvance()
        if i > 2000 and fieldFree() and i % 7 ~= 0 then
          local still = true
          for _ = 1, 60 do F.idle(1); if not fieldFree() then still = false; break end end
          if still then break end
        end
      end
      joypad.set({})
      F.idle(60)
      F.shot("mash_end")
      F.check("mash: no crash screen (seed " .. SEED .. ")", not F.crashScreen(), tostring(F.crashScreen()))
      F.check("mash: control returns", fieldFree(), string.format("ow=%s", tostring(F.ow())))
      local m = info(slot(0))
      F.check("mash: the party is intact and decrypts", partyCount() == 1 and m.sum and m.present, describe(m))
      F.check("mash: the slot holds either the Pokemon offered or the one traded for",
        m.species == t.want or m.species == t.give, describe(m))
      local sx, sy = F.pos()
      local walked = F.step("Down") and F.step("Up")
      local ex, ey = F.pos()
      F.check("mash: the field is walkable", walked and ex == sx and ey == sy,
        string.format("(%d,%d)->(%d,%d)", sx, sy, ex, ey))
    end
  end

  F.finish()
end)
