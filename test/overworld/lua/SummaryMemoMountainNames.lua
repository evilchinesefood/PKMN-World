-- Every mountain's map section name reads "MT. <NAME>" (MT. CHIMNEY, MT. PYRE, MT. MOON, MT. EMBER,
-- MT. SILVER) except Mt. Mortar's, which pokemonHnS ships as "MT MORTAR"; the game's own NPC text and
-- Crystal spell it "MT.MORTAR". The name is what the summary's memo page prints for a Pokemon met
-- there (and what the region map, the Fly map and the map name pop-up show).
--
-- Setup builds a party of four (createmon) and writes each one's met location into substruct 3:
-- Mt. Mortar, Mt. Silver (a nine-bit Johto section), Mt. Moon and Mt. Chimney. The summary is opened
-- from the Start menu's party by real input, turned to the memo page with Right and scrolled with
-- Down; the suite reads the memo's encounter line (gStringVar3, BufferMonEncounter) for each.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/SummaryMemoMountainNames.lua <rom>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "SummaryMemoMountainNames")

local HUB_GROUP = 100
local MON = S.Pokemon.size
local USM_ICO_PARTY = 1
local FLAG_SYS_POKEMON_GET = 0x948
local SPECIES_KANGASKHAN, MOVE_TACKLE = 115, 33
local STATUS_POISON, STATUS_PARALYSIS = 0x08, 0x40

local function slot(i) return S.gParties + i * MON end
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
local function writeAll(a, w)
  local key = F.r32(a) ~ F.r32(a + 4)
  local sum = 0
  for i = 0, 11 do
    F.w32(a + 32 + i * 4, w[i] ~ key)
    sum = sum + (w[i] & 0xFFFF) + (w[i] >> 16)
  end
  F.w16(a + 28, sum & 0xFFFF)
end
local function encode(str)
  local t = {}
  for k = 1, #str do
    local b = str:byte(k)
    if b >= 65 and b <= 90 then t[#t + 1] = 0xBB + b - 65
    elseif b >= 97 and b <= 122 then t[#t + 1] = 0xD5 + b - 97
    else t[#t + 1] = 0x00 end
  end
  return t
end
-- Ten letters live in the box header, the 11th and 12th in substruct 0.
local function setNickname(i, name)
  local a = slot(i)
  local t = encode(name)
  for k = 0, 9 do F.w8(a + 8 + k, t[k + 1] or 0xFF) end
  local w, o = words(a)
  w[o[0] + 1] = (w[o[0] + 1] & ~(0xFF << 21)) | ((t[11] or 0xFF) << 21)
  w[o[0] + 2] = (w[o[0] + 2] & ~(0xFF << 22)) | ((t[12] or 0xFF) << 22)
  writeAll(a, w)
end

local SCRIPT_BUF = S.gStringVar4 + 960
local function runScript(bytes)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, 0)
  F.idle(20)
end
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end
local function createMon(species, level)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = 6
  le16(b, species); le16(b, level)
  le32(b, 1 << 17)
  le16(b, MOVE_TACKLE)
  b[#b + 1] = 0x02
  runScript(b)
end


local MOUNTAINS = {
  { 0xF9, "MT. MORTAR" },
  { 0x103, "MT. SILVER" },
  { 0x7F, "MT. MOON" },
  { 0x38, "MT. CHIMNEY" },
}

-- Store a nine-bit met location the way SwapMetLocationSpecials does (sections 0xFD..0xFF swap).
local function setMet(i, mapsec, level)
  local a = slot(i)
  local stored = ((mapsec & 0xFF) >= 0xFD) and (mapsec ~ 0x100) or mapsec
  local w, o = words(a)
  w[o[3]] = (w[o[3]] & ~0x7FFF00) | ((stored & 0xFF) << 8) | ((level & 0x7F) << 16)
  writeAll(a, w)
  local f = F.r8(a + 19)
  F.w8(a + 19, (stored >= 0x100) and (f | 8) or (f & ~8))
end

-- Gen 3 text to ASCII, enough for the memo line.
local function decode(addr, max)
  local s, i = {}, 0
  while i < max do
    local c = F.r8(addr + i)
    if c == 0xFF then break end
    if c >= 0xBB and c <= 0xD4 then s[#s + 1] = string.char(65 + c - 0xBB)
    elseif c >= 0xD5 and c <= 0xEE then s[#s + 1] = string.char(97 + c - 0xD5)
    elseif c >= 0xA1 and c <= 0xAA then s[#s + 1] = string.char(48 + c - 0xA1)
    elseif c == 0xAD then s[#s + 1] = "."
    elseif c == 0xF0 then s[#s + 1] = ":"
    elseif c == 0xFE then s[#s + 1] = "/"
    elseif c == 0xFC then
      local code = F.r8(addr + i + 1)
      i = i + ((code == 0x04) and 4 or 2)
    elseif c ~= 0xF9 then s[#s + 1] = " " end
    i = i + 1
  end
  return table.concat(s)
end

local function inSummary() return F.cb2() ~= (S.CB2_UpdatePartyMenu & ~1) and not F.ow() end
local function inParty() return F.cb2() == (S.CB2_UpdatePartyMenu & ~1) end

F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot to the hub", false); F.finish(); return end
  do local b = { 0x29 }; le16(b, FLAG_SYS_POKEMON_GET); b[#b + 1] = 0x02; runScript(b) end
  for i = 0, 5 do for o = 0, MON - 4, 4 do F.w32(slot(i) + o, 0) end end
  F.w8(S.gPartiesCount, 0)
  for i, m in ipairs(MOUNTAINS) do
    createMon(SPECIES_KANGASKHAN, 30)
    setMet(i - 1, m[1], 20)
  end
  F.check("setup: four in the party", F.r8(S.gPartiesCount) == #MOUNTAINS, tostring(F.r8(S.gPartiesCount)))
  F.idle(30); F.ensureFree()

  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_PARTY) then F.check("the Start menu offers the party", false); F.finish(); return end
  F.press("A", 2)
  for _ = 1, 200 do F.idle(3); if inParty() then break end end
  F.idle(60)
  F.press("A", 2); F.idle(40)           -- the lead's action menu; Summary is first
  F.press("A", 2)
  for _ = 1, 200 do F.idle(3); if inSummary() then break end end
  F.idle(120)
  F.check("the summary opened", inSummary(), string.format("cb2=%08X", F.cb2()))

  -- Right to the memo page: the encounter line is in gStringVar3 while it is up.
  F.w8(S.gStringVar3, 0xFF)
  for _ = 1, 6 do
    if decode(S.gStringVar3, 160):find("Location", 1, true) then break end
    F.press("Right", 2); F.idle(70)
  end
  for i, m in ipairs(MOUNTAINS) do
    local memo = decode(S.gStringVar3, 160)
    F.shot(string.format("memo_%d", i - 1))
    local place = memo:match("Location: (.*)$") or ""
    F.L(string.format("  [%d] memo: %s", i - 1, memo))
    F.check(string.format("the memo names %s", m[2]), place == m[2], "place=" .. place)
    F.w8(S.gStringVar3, 0xFF)
    F.press("Down", 2); F.idle(90)
  end

  for _ = 1, 30 do
    if F.ow() then break end
    F.press("B", 2); F.idle(30)
  end
  F.check("back on the field", F.ow())
  F.check("no crash screen", not F.crashScreen())
  F.finish()
end)
