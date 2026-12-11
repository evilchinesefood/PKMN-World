-- A gift Pokemon received with a full party, in each region, named at the prompt (stress pass 23, lane gifts).
--
-- The Weather Institute Castform (Hoenn, Emerald's script), the Silph Co. Lapras (Kanto, FireRed's) and the
-- Dragon's Den Dratini (Johto, HnS's) each go to the PC when the party is full. Each region's script asks the
-- nickname question before the transfer, and a YES names the Pokemon in its box (`Common_EventScript_NameReceivedBoxMon`,
-- `ChangePokemonNickname` with `PC_MON_CHOSEN`). A box Pokemon keeps letters 1 to 10 of its nickname in its header
-- and letters 11 and 12 in the encrypted growth substruct, so a name typed to the cap survives the box path only if
-- both writes land. GiftCompanions refuses these gifts with no room anywhere; nothing played the box path.
--
-- Setup per giver: six in the party, empty boxes, the giver's story state through setflag, clearflag and setvar,
-- and a warp beside the giver. The talk, every line, YES to the nickname question and the naming screen are real
-- input: A alone types until the field is full (the naming screen moves the cursor to OK itself) and confirms.
-- The Dratini is offered a second time with NO to the nickname question.
--
-- For each gift: the received line and the PC line name the species, the PC line names SOMEONE'S PC and box "BOX1",
-- the party is the same six, box 1 slot 0 holds the species and nothing else is boxed, the gift flag is set and
-- the Pokemon beside the giver is gone. With YES the boxed Pokemon carries the twelve letters typed; with NO it
-- carries its species name.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/GiftMonToPcRegions.lua
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "GiftMonToPcRegions")

local FLAG_JOHTO_BASE = 0x6000
local PARTY_SIZE, BOX_SLOTS = 6, 14 * 30
local NICKNAME, NAME_CAP = 8, 12

local SCRIPT_BUF = S.gStringVar4 + 960
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function scriptStatus() return F.r8(S.sGlobalScriptContextStatus) end
local function runScript(bytes)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, 0)
end
local function hasControl() return F.ow() and F.r8(S.sLockFieldControls) == 0 and scriptStatus() ~= 0 end
local function awaitControl(frames)
  for _ = 1, frames do
    if hasControl() then F.idle(8); if hasControl() then return true end end
    F.idle(1)
  end
  return false
end
local function warp(room, x, y)
  local b = { 0x39, room.g, room.n, 0xFF }; le16(b, x); le16(b, y); b[#b + 1] = 0x27; b[#b + 1] = 0x02
  runScript(b)
  for _ = 1, 900 do
    F.idle(1)
    local px, py = F.pos()
    if F.ow() and F.grp() == room.g and F.mapn() == room.n and px == x and py == y and scriptStatus() ~= 0 then break end
  end
  F.idle(60)
  F.w32(S.gCurrentRegion, room.region)
  F.w8(F.sb2() + S.SaveBlock2.currentRegion, room.region)
  local px, py = F.pos()
  return F.grp() == room.g and F.mapn() == room.n and px == x and py == y
end

local function flagAddr(id)
  if id >= FLAG_JOHTO_BASE then return F.sb3() + S.SaveBlock3.johtoFlags + ((id - FLAG_JOHTO_BASE) // 8) end
  return F.sb1() + S.SaveBlock1.flags + (id // 8)
end
local function flag(id) return (F.r8(flagAddr(id)) & (1 << (id % 8))) ~= 0 end
-- Story state goes through the game's own setflag, clearflag and setvar.
local function setup(ops)
  local b = {}
  for _, op in ipairs(ops) do
    b[#b + 1] = op[1] == "set" and 0x29 or op[1] == "clear" and 0x2A or 0x16
    le16(b, op[2]); if op[1] == "var" then le16(b, op[3]) end
  end
  b[#b + 1] = 0x02
  runScript(b); F.idle(12)
end
local function createmon(species, level)
  local b = { 0x23 }; le16(b, (S.ScrCmd_createmon | 1) & 0xFFFF); le16(b, (S.ScrCmd_createmon | 1) >> 16)
  b[#b + 1] = 0; b[#b + 1] = PARTY_SIZE; le16(b, species); le16(b, level); le16(b, 0); le16(b, 0); b[#b + 1] = 0x02
  runScript(b); F.idle(20)
end
local function partyCount() return F.r8(S.gPartiesCount) end
local function clearParty()
  for off = 0, PARTY_SIZE * S.Pokemon.size - 4, 4 do F.w32(S.gParties + off, 0) end
  F.w8(S.gPartiesCount, 0)
end
local function boxAddr(s) return F.r32(S.gPokemonStoragePtr) + 4 + s * S.BoxPokemon.size end
local function boxCount()
  local n = 0
  for s = 0, BOX_SLOTS - 1 do if (F.r8(boxAddr(s) + 19) & 2) ~= 0 then n = n + 1 end end
  return n
end
local function clearBoxes()
  for s = 0, BOX_SLOTS - 1 do
    for off = 0, S.BoxPokemon.size - 4, 4 do F.w32(boxAddr(s) + off, 0) end
  end
end

-- Box Pokemon data: substruct order from the personality, words XOR the personality and OT ID.
local function order(p)
  local o = {}
  for i = 0, 3 do o[i] = F.r8(S.sSubstructOffsets + i * 24 + p % 24) * 3 end
  return o
end
local function word(a, i) return F.r32(a + 32 + i * 4) ~ (F.r32(a) ~ F.r32(a + 4)) end
-- Substruct 0 word 0: species in bits 0-10, Tera type in bits 11-15.
local function speciesOf(a) return word(a, order(F.r32(a))[0]) & 0x7FF end
local CH = {}
for i = 0, 25 do CH[0xBB + i] = string.char(65 + i); CH[0xD5 + i] = string.char(97 + i) end
for i = 0, 9 do CH[0xA1 + i] = string.char(48 + i) end
CH[0x00] = " "; CH[0xAB] = "!"; CH[0xAC] = "?"; CH[0xAD] = "."; CH[0xB4] = "'"; CH[0xB1] = "\""; CH[0xB2] = "\""
CH[0xB8] = ","; CH[0xFE] = " "; CH[0x1B] = "e"
-- Ten letters in the header, the 11th and 12th in substruct 0 (word 1 bits 21-28, word 2 bits 22-29).
local function nickOf(a)
  local o0 = order(F.r32(a))[0]
  local c = {}
  for i = 0, 9 do c[#c + 1] = F.r8(a + NICKNAME + i) end
  c[11] = (word(a, o0 + 1) >> 21) & 0xFF
  c[12] = (word(a, o0 + 2) >> 22) & 0xFF
  local s = {}
  for i = 1, NAME_CAP do
    if c[i] == 0xFF then break end
    s[#s + 1] = CH[c[i]] or "~"
  end
  return table.concat(s)
end
local function text()
  local t = {}
  for i = 0, 299 do
    local b = F.r8(S.gStringVar4 + i)
    if b == 0xFF then break end
    t[#t + 1] = CH[b] or " "
  end
  return (table.concat(t):gsub("%s+", " "))
end
local function objectAt(lid)
  for i = 0, 15 do
    local b = S.gObjectEvents + i * S.ObjectEvent.stride
    if (F.r8(b) & 1) == 1 and F.r8(b + S.ObjectEvent.localId) == lid then return true end
  end
  return false
end
local function partyIds()
  local t = {}
  for i = 0, PARTY_SIZE - 1 do t[#t + 1] = string.format("%08X", F.r32(S.gParties + i * S.Pokemon.size)) end
  return table.concat(t, ",")
end

-- A on the giver, then A through every line. `nick` answers the nickname question: YES then A alone on the
-- naming screen until the field is full and confirmed, or NO.
local function talk(dir, tag, nick)
  F.face(dir); F.w8(S.gStringVar4, 0xFF)
  F.press("A", 2); F.idle(8)
  local said, last, named = {}, nil, false
  local started = scriptStatus() == 0 or F.r8(S.sLockFieldControls) ~= 0
  for i = 1, 900 do
    if not started or (i > 3 and hasControl()) then break end
    local t = text()
    if t ~= last then last = t; if #t > 1 then said[#said + 1] = t end end
    if F.reportCrash(tag) then break end
    if not F.ow() then
      if not named then F.idle(60); F.shot(tag .. "_naming"); named = true end
      F.press("A", 2); F.idle(24)
    else
      F.press((t:lower():find("nickname", 1, true) and not nick) and "B" or "A", 2); F.idle(12)
    end
  end
  awaitControl(600)
  F.L("  " .. tag .. ": " .. table.concat(said, " | "))
  return started, said, named
end
local function saidHas(said, s)
  for _, l in ipairs(said) do if l:lower():find(s:lower(), 1, true) then return l end end
  return nil
end

local HUB = { g = 100, n = 0, region = 3 }
local SITES = {
  { name = "Institute Castform", tag = "castform", g = 32, n = 1, region = 3, at = { 5, 6 }, face = "Left",
    species = 351, speciesName = "Castform", got = 0x97, pal = 9, nick = true,
    prep = { { "var", 0x40B3, 1 }, { "set", 0x37A }, { "clear", 0x97 } } },
  { name = "Silph Lapras", tag = "lapras", g = 35, n = 53, region = 1, at = { 1, 7 }, face = "Left",
    species = 131, speciesName = "Lapras", got = 0xC86, pal = 12, nick = true, prep = { { "clear", 0xC86 } } },
  { name = "Dragon's Den Dratini", tag = "dratini", g = 94, n = 14, region = 2, at = { 6, 10 }, face = "Up",
    species = 147, speciesName = "Dratini", got = 0x6162, pal = 5, nick = true,
    prep = { { "var", 0xA0AB, 4 }, { "var", 0xA0AD, 1 }, { "clear", 0x6162 } } },
  { name = "Dragon's Den Dratini, NO to the name", tag = "dratini_no", g = 94, n = 14, region = 2, at = { 6, 10 },
    face = "Up", species = 147, speciesName = "Dratini", got = 0x6162, pal = 5, nick = false,
    prep = { { "var", 0xA0AB, 4 }, { "var", 0xA0AD, 1 }, { "clear", 0x6162 } } },
}

F.run(function()
  if not F.check("fresh game boots in the hub", F.boot(100)) then F.finish(); return end
  local a = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(a, (F.r16(a) & ~7) | 3)                                -- instant text
  setup({ { "set", 0x948 } })                                 -- FLAG_SYS_POKEMON_GET

  for _, site in ipairs(SITES) do
    local t = site.name
    F.L("== " .. t)
    clearParty(); clearBoxes()
    for _, sp in ipairs({ 16, 19, 21, 10, 13, 41 }) do createmon(sp, 10) end
    local before = partyIds()
    setup(site.prep)
    warp(HUB, 16, 4)
    if F.check(t .. ": six in the party, boxes empty, beside the giver",
        partyCount() == 6 and boxCount() == 0 and warp(site, site.at[1], site.at[2]),
        string.format("party=%d boxed=%d at %d/%d", partyCount(), boxCount(), F.grp(), F.mapn())) then
      local started, said, named = talk(site.face, site.tag, site.nick)
      F.shot(site.tag .. "_after")
      F.check(t .. ": the giver answered and control came back", started and hasControl() and not F.crashScreen())
      local received = saidHas(said, " received ") or saidHas(said, " obtained ")
      F.check(t .. ": the received line names the species",
        received ~= nil and received:lower():find(site.speciesName:lower(), 1, true) ~= nil, tostring(received))
      F.check(t .. ": the nickname question was asked", saidHas(said, "nickname") ~= nil)
      local pc = saidHas(said, "was transferred to")
      F.check(t .. ": the PC line names the species, SOMEONE'S PC and BOX1",
        pc ~= nil and pc:lower():find(site.speciesName:lower() .. " was transferred to someone's pc", 1, true) ~= nil
          and pc:find('"BOX1', 1, true) ~= nil, tostring(pc))
      F.check(t .. ": the party is the same six", partyCount() == 6 and partyIds() == before,
        string.format("party=%d", partyCount()))
      local box0 = boxAddr(0)
      F.check(t .. ": box 1 slot 0 holds the gift and nothing else is boxed",
        boxCount() == 1 and speciesOf(box0) == site.species,
        string.format("boxed=%d species=%d", boxCount(), speciesOf(box0)))
      F.check(t .. ": the gift flag is set and the Pokemon beside the giver is gone",
        flag(site.got) and not objectAt(site.pal), string.format("flag=%s present=%s", tostring(flag(site.got)),
          tostring(objectAt(site.pal))))
      local nick = nickOf(box0)
      if site.nick then
        F.check(t .. ": YES opened the naming screen", named)
        F.check(t .. ": the boxed Pokemon carries all twelve letters typed",
          #nick == NAME_CAP and nick:match("^%a%l+$") ~= nil and nick ~= site.speciesName, "nickname=" .. nick)
      else
        F.check(t .. ": NO kept the naming screen shut", not named)
        F.check(t .. ": the boxed Pokemon carries its species name", nick == site.speciesName, "nickname=" .. nick)
      end
    end
  end
  F.finish()
end)
