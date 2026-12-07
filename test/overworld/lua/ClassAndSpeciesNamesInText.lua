-- A trainer's line and a trader's line must name a trainer class and a Pokemon the way the game's
-- own tables do.
--
-- Two lines carried a slip from their source game that the screen beside them contradicts:
--   1. Route 125, BIRD KEEPER PRESLEY says "Why would a BIRDKEEPER like me come out to the sea?",
--      and the battle that follows prints the class from the trainer class table, BIRD KEEPER.
--   2. Blackthorn City, Emy offers "my Mr. Mime" through the species name buffer, and after the
--      trade asks "how's my old MR MIME doing?" without the period.
--
-- The oracle is not a hardcoded name: the suite asks the game with a real buffertrainerclassname
-- and bufferspeciesname, and every line of the scene that names the class or the Pokemon must
-- spell it that way, case aside.
--
-- Played with real input: Presley spots the player on his island, his intro and the battle's
-- opening line are read, and a level 100 Jolteon wins the battle with Thunderbolt (super
-- effective on both his Pokemon, 100% accurate; the eight Hoenn badges are set so it obeys).
-- Emy is talked to before the trade (NO to her offer) and with the trade flag set.
--
-- Run: test/overworld/mgba-run.sh test/overworld/lua/ClassAndSpeciesNamesInText.lua

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "ClassAndSpeciesNamesInText")

local HUB_GROUP = 100
local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local MAIN_VBLANK_COUNTER1 = 0x20
local TEXT_SPEED_INSTANT = 3
local OPTION_BATTLE_STYLE_SET, OPTION_BATTLE_SCENE_OFF = 1 << 9, 1 << 10
local REGION_JOHTO, REGION_HOENN = 2, 3
local SPECIES_MR_MIME, SPECIES_JOLTEON = 122, 135
local MOVE_THUNDERBOLT = 85
local TRAINER_PRESLEY = 403
local FLAG_BADGE01_GET = 0x948 + 0x07
local FLAG_BLACKTHORN_NPC_TRADE_COMPLETED = 0x6000 + 0x1B1
local B_OUTCOME_WON = 1

local ROUTE125, PRESLEY_SPOT = { 0, 40 }, { 42, 19 }   -- his island, left of his walk
local EMY_HOUSE, EMY = { 94, 2 }, 1

local function vblank() return F.r32(S.gMain + MAIN_VBLANK_COUNTER1) end
local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function options()
  local a = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(a, (F.r16(a) & ~7) | TEXT_SPEED_INSTANT | OPTION_BATTLE_STYLE_SET | OPTION_BATTLE_SCENE_OFF)
end
local function setRegion(r)
  F.w8(F.sb2() + S.SaveBlock2.currentRegion, r)
  F.w32(S.gCurrentRegion, r)
end

local function decode(addr, max)
  local out = {}
  for i = 0, (max or 500) - 1 do
    local c = F.r8(addr + i)
    if c == 0xFF then break end
    if c == 0x00 then out[#out + 1] = " "
    elseif c >= 0xBB and c <= 0xD4 then out[#out + 1] = string.char(65 + c - 0xBB)
    elseif c >= 0xD5 and c <= 0xEE then out[#out + 1] = string.char(97 + c - 0xD5)
    elseif c >= 0xA1 and c <= 0xAA then out[#out + 1] = string.char(48 + c - 0xA1)
    elseif c == 0xAB then out[#out + 1] = "!"
    elseif c == 0xAC then out[#out + 1] = "?"
    elseif c == 0xAD then out[#out + 1] = "."
    elseif c == 0xAE then out[#out + 1] = "-"
    elseif c == 0xB8 then out[#out + 1] = ","
    elseif c == 0xB4 then out[#out + 1] = "'"
    elseif c == 0x1B then out[#out + 1] = "e"
    elseif c == 0xFE or c == 0xFA or c == 0xFB or c == 0x39 then out[#out + 1] = " "   -- 0x39 is NBSP
    else out[#out + 1] = "~" end
  end
  return table.concat(out)
end

local SCRIPT_BUF = S.gStringVar4 + 960
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end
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
local function buffered(bytes)
  F.w8(S.gStringVar1, 0xFF)
  runScript(bytes)
  return decode(S.gStringVar1, 32)
end
local function className(trainer) local b = { 0xDD, 0 }; le16(b, trainer); b[#b + 1] = 0x02; return buffered(b) end
local function speciesName(species) local b = { 0x7D, 0 }; le16(b, species); b[#b + 1] = 0x02; return buffered(b) end
local function setFlag(id) local b = { 0x29 }; le16(b, id); b[#b + 1] = 0x02; runScript(b) end

-- Setup only: a party of one level 100 Jolteon that knows Thunderbolt.
local function jolteon()
  for off = 0, 6 * S.Pokemon.size - 4, 4 do F.w32(S.gParties + off, 0) end
  F.w8(S.gPartiesCount, 0)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = 6
  le16(b, SPECIES_JOLTEON); le16(b, 100)
  le32(b, (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
  le16(b, MOVE_THUNDERBOLT); le16(b, 0); le16(b, 0); le16(b, 0)
  b[#b + 1] = 0x02
  runScript(b)
end

local function warp(map, at, tag)
  local b = { 0x39, map[1], map[2], 0xFF }
  le16(b, at[1]); le16(b, at[2]); b[#b + 1] = 0x27; b[#b + 1] = 0x02
  runScript(b)
  for _ = 1, 500 do
    F.idle(4)
    if F.reportCrash(tag) then return false end
    local px, py = F.pos()
    if F.ow() and F.grp() == map[1] and F.mapn() == map[2] and px == at[1] and py == at[2] then
      return true
    end
  end
  return false
end

local function has(t, needle) return t:upper():find(needle:upper(), 1, true) ~= nil end
local function saying(seen, needle)
  for _, t in ipairs(seen) do if has(t, needle) then return t end end
  return nil
end
local function note(seen, tag, addr)
  local t = decode(addr)
  if t ~= "" and not seen[t] then seen[t] = true; seen[#seen + 1] = t; F.L("  " .. tag .. ": " .. t) end
end

-- Every line in `seen` that mentions `marker` spells `name`, at least one does.
local function namesIt(tag, seen, marker, name)
  local n = 0
  for _, t in ipairs(seen) do
    if has(t, marker) then
      n = n + 1
      F.check(string.format("%s: line %d spells it the table's way (%s)", tag, n, name), has(t, name), t)
    end
  end
  F.check(tag .. ": a line naming it was read", n > 0, table.concat(seen, " | "):sub(1, 400))
end

local function untilControl()
  for _ = 1, 80 do
    if hasControl() then return true end
    F.press("B", 2); F.idle(20)
  end
  return hasControl()
end

local function npc(localId)
  for i = 0, 15 do
    local b = S.gObjectEvents + i * S.ObjectEvent.stride
    if (F.r8(b) & 1) == 1 and F.r8(b + S.ObjectEvent.localId) == localId then
      return F.rs16(b + S.ObjectEvent.x) - 7, F.rs16(b + S.ObjectEvent.y) - 7
    end
  end
end
-- Stand below a person who wanders, face them and talk; `answer` pages the text and answers a
-- Yes/No (B is NO). Returns the lines read.
local function talkTo(tag, map, localId, answer)
  for _ = 1, 8 do
    local nx, ny = npc(localId)
    if nx then
      local px, py = F.pos()
      if px == nx and py == ny + 1 then
        F.face("Up")
        local nx2, ny2 = npc(localId)
        if nx2 == nx and ny2 == ny then
          F.w8(S.gStringVar4, 0xFF)
          F.press("A", 2)
          local seen, shot = {}, false
          for i = 1, 1500 do
            note(seen, tag, S.gStringVar4)
            if #seen > 0 and not shot then F.idle(20); F.shot(tag .. "_line"); shot = true end
            if i == 60 then F.shot(tag .. "_page2") end
            if i > 30 and hasControl() then break end
            if i % 40 == 0 then F.press(answer, 2) else F.idle(1) end
          end
          if #seen > 0 then untilControl(); return seen end
        end
      else
        warp(map, { nx, ny + 1 }, tag)
        F.idle(30)
      end
    end
    F.idle(10)
  end
  return {}
end

F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot to the hub", false); F.finish(); return end
  options()

  -- 1. Presley's intro and the battle's opening line.
  local birdKeeper = className(TRAINER_PRESLEY)
  F.L("presley: the class table names his class " .. birdKeeper)
  jolteon()
  for i = 0, 7 do setFlag(FLAG_BADGE01_GET + i) end
  setRegion(REGION_HOENN)
  F.check("setup: a party of one Jolteon", F.r8(S.gPartiesCount) == 1)
  if F.check("presley: on his island", warp(ROUTE125, PRESLEY_SPOT, "presley"), where()) then
    options()
    F.w8(S.gStringVar4, 0xFF)
    local seen, intro = {}, false
    for _ = 1, 3000 do
      note(seen, "presley", S.gStringVar4)
      if saying(seen, "sea") and not intro then intro = true; F.idle(20); F.shot("presley_intro") end
      if not F.ow() then break end
      if intro then F.press("A", 2) end
      F.idle(1)
    end
    F.check("presley: he spotted the player and spoke", intro, table.concat(seen, " | "))
    local opening, battled = false, false
    for i = 1, 20000 do
      if i % 8 == 0 and F.reportCrash("presley_battle") then break end
      if F.battlers() > 0 then battled = true end
      note(seen, "presley_battle", S.gDisplayedStringBattle)
      if not opening and saying(seen, "PRESLEY") and battled and decode(S.gDisplayedStringBattle):find("PRESLEY", 1, true) then
        opening = true; F.idle(30); F.shot("presley_battle_opening")
      end
      if battled and F.ow() and hasControl() then break end
      if F.ow() and battled then F.press("B", 2) end
      if i % 24 == 0 then F.press("A", 2) else F.idle(1) end
    end
    F.check("presley: the battle was won", battled and F.r8(S.gBattleOutcome) == B_OUTCOME_WON,
      "outcome=" .. F.r8(S.gBattleOutcome))
    namesIt("presley", seen, "KEEPER", birdKeeper)
    F.check("presley: control returned", untilControl(), where())
    F.check("presley: the field is walkable", F.ensureFree(), where())
  end

  -- 2. Emy, before and after her trade.
  local mime = speciesName(SPECIES_MR_MIME)
  F.L("emy: the species table names it " .. mime)
  setRegion(REGION_JOHTO)
  if F.check("emy: in her house", warp(EMY_HOUSE, { 4, 6 }, "emy"), where()) then
    options()
    F.idle(60)
    local offer = talkTo("emy_offer", EMY_HOUSE, EMY, "B")
    setFlag(FLAG_BLACKTHORN_NPC_TRADE_COMPLETED)
    local after = talkTo("emy_after", EMY_HOUSE, EMY, "B")
    F.check("emy: the offer names her Pokemon", saying(offer, "trade it for my") ~= nil, table.concat(offer, " | "))
    F.check("emy: after the trade she asks after it", saying(after, "doing") ~= nil, table.concat(after, " | "))
    local seen = {}
    for _, t in ipairs(offer) do seen[#seen + 1] = t end
    for _, t in ipairs(after) do seen[#seen + 1] = t end
    namesIt("emy", seen, "MIME", mime)
    F.check("emy: control returned", untilControl(), where())
  end

  F.check("no crash screen", not F.crashScreen(), F.crashScreen() or "")
  F.finish()
end)
