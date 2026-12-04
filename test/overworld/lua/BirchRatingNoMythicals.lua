-- Prof. Birch rates the HOENN Pokedex over Match Call wherever the player calls him from.
--
-- BufferPokedexRatingForMatchCall (src/match_call.c) counts the Hoenn dex (GetRegionalPokedexCount
-- is GetHoennPokedexCount) and hands the caught count to GetPokedexRatingText (src/birch_pc.c).
-- That function drops the mythicals the rating does not require (Jirachi and Deoxys) from both
-- the count and the total, walking the dex through RegionalToNationalOrder, which follows the
-- region the player stands in. In Hoenn that is the Hoenn order. Called from Kanto or Johto it
-- walks the Kanto or Johto order instead: Mew or Celebi is dropped, Jirachi and Deoxys are kept,
-- and a Hoenn dex complete without the two mythicals is rated one step short of complete.
--
-- Setup: the PokeNav, Match Call and Birch's contact, and every species caught except the four
-- Gen 1-3 mythicals (Mew, Celebi, Jirachi, Deoxys), so the Hoenn dex is complete as Birch counts
-- it. Opening the PokeNav, the Match Call list and the call are real input. Oracle: in Oldale
-- (Hoenn), Cherrygrove (Johto) and Pallet Town (Kanto) the call says the same thing, and that is
-- "Your POKeDEX is complete!".
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/BirchRatingNoMythicals.lua <rom>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "BirchRatingNoMythicals")

local HUB = 100
local CONTEXT_RUNNING = 0
local FLAG_SYS_POKENAV_GET, FLAG_HAS_MATCH_CALL, FLAG_ADDED_MATCH_CALL_TO_POKENAV = 0x94A, 0x12F, 0x130
local FLAG_SYS_POKEDEX_GET, FLAG_ENABLE_PROF_BIRCH_MATCH_CALL = 0x949, 0x119
local USM_ICO_POKENAV = 3
local SUBSTRUCT_MATCH_CALL_MAIN = 5
local MC = { numRegistered = 10, initFinished = 16, callback = 24 }
local NATIONAL_DEX_COUNT = 1025
local MYTHICALS = { [151] = true, [251] = true, [385] = true, [386] = true }
local REGIONS = {
  { tag = "hoenn_oldale", m = { 0, 1 }, w = 0, region = 3 },
  { tag = "johto_cherrygrove", m = { 75, 1 }, w = 0, region = 2 },
  { tag = "kanto_pallet", m = { 37, 0 }, w = 0, region = 1 },
}

local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function flagSet(id) local a = F.sb1() + S.SaveBlock1.flags + id // 8; F.w8(a, F.r8(a) | (1 << (id % 8))) end
local function setBit(base, n)
  local a = F.sb1() + base + (n - 1) // 8
  F.w8(a, F.r8(a) | (1 << ((n - 1) % 8)))
end
local function d(n) return (n // 100) % 10, (n // 10) % 10, n % 10 end
local function warp(m, w, tag)
  local gh, gt, go = d(m[1]); local mh, mt, mo = d(m[2]); local wh, wt, wo = d(w)
  return F.warpTo(gh, gt, go, mh, mt, mo, wh, wt, wo, m[1], m[2], tag)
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
  F.idle(20)
end
local function createMon(species, level)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = 6
  le16(b, species); le16(b, level)
  le32(b, (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
  for _ = 1, 4 do le16(b, 0) end
  b[#b + 1] = 0x02
  runScript(b)
end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_RUNNING
end

local function decode(addr, max)
  local out = {}
  for i = 0, (max or 400) - 1 do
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
    elseif c == 0x1B then out[#out + 1] = "e"
    else out[#out + 1] = "?" end
  end
  return table.concat(out)
end
local function substruct(i)
  local res = F.r32(S.gPokenavResources)
  if res < 0x02000000 or res >= 0x02040000 then return nil end
  local p = F.r32(res + 16 + i * 4)
  if p < 0x02000000 or p >= 0x02040000 then return nil end
  return p
end
local function listReady()
  local p = substruct(SUBSTRUCT_MATCH_CALL_MAIN)
  return p and F.r32(p + MC.initFinished) ~= 0 and (F.r32(p + MC.callback) & ~1) == (S.CB2_HandleMatchCallInput & ~1)
end

local function openMatchCall(tag)
  for _ = 1, 10 do if hasControl() then break end F.press("B", 2); F.idle(20) end
  local offered = false
  for _ = 1, 3 do
    F.press("Start", 2); F.idle(60)
    offered = F.selectStartIcon(USM_ICO_POKENAV)
    if offered then break end
    for _ = 1, 4 do F.press("B", 2); F.idle(30) end
  end
  if not F.check(tag .. ": the Start menu offers the PokeNav", offered) then return false end
  F.press("A", 2); F.idle(240)
  F.press("Down", 2); F.idle(20); F.press("Down", 2); F.idle(20)
  F.press("A", 2)
  for _ = 1, 600 do if listReady() then break end F.idle(1) end
  F.idle(60)
  return F.check(tag .. ": the Match Call list opened", listReady(), where())
end

-- A, Call on the only row (Birch): the whole message, read from the buffer the call fills.
local function callBirch(tag)
  F.w8(S.gStringVar4, 0xFF)
  F.press("A", 2); F.idle(30)
  F.press("A", 2)
  for t = 1, 900 do
    if F.r8(S.gStringVar4) ~= 0xFF then break end
    if t % 40 == 0 then F.press("A", 2) else F.idle(1) end
  end
  local text = decode(S.gStringVar4)
  for _ = 1, 30 do F.press("A", 2); F.idle(30) end
  F.shot(tag .. "_birch_rating")
  for _ = 1, 40 do
    if listReady() then break end
    F.press("A", 2); F.idle(40)
  end
  F.L("  " .. tag .. " call: " .. text)
  return text
end

local function closePokenav()
  for _ = 1, 20 do if F.ow() then break end F.press("B", 2); F.idle(90) end
  for _ = 1, 10 do if hasControl() then break end F.press("B", 2); F.idle(20) end
  return F.ow() and hasControl()
end

F.run(function()
  if not F.boot(HUB) then F.check("boot", false); F.finish(); return end
  createMon(25, 30)
  for _, f in ipairs({ FLAG_SYS_POKENAV_GET, FLAG_HAS_MATCH_CALL, FLAG_ADDED_MATCH_CALL_TO_POKENAV,
                       FLAG_SYS_POKEDEX_GET, FLAG_ENABLE_PROF_BIRCH_MATCH_CALL }) do flagSet(f) end
  for n = 1, NATIONAL_DEX_COUNT do
    if not MYTHICALS[n] then setBit(S.SaveBlock1.dexSeen, n); setBit(S.SaveBlock1.dexCaught, n) end
  end

  local texts = {}
  for _, r in ipairs(REGIONS) do
    F.L("== " .. r.tag)
    if F.check(r.tag .. ": warped in", warp(r.m, r.w, r.tag), where()) then
      F.dismiss(20)
      F.L(string.format("  %s: gCurrentRegion=%d", r.tag, F.r32(S.gCurrentRegion)))
      if openMatchCall(r.tag) then
        local p = substruct(SUBSTRUCT_MATCH_CALL_MAIN)
        F.check(r.tag .. ": Birch is the only contact", F.r16(p + MC.numRegistered) == 1,
          "numRegistered=" .. F.r16(p + MC.numRegistered))
        local text = callBirch(r.tag)
        -- The Hoenn rating only: the nationwide line after it follows the National Dex being on.
        texts[r.tag] = (text:match("^(.-)%s*Hmhm%? On a nationwide") or text):gsub("%s+$", "")
        F.check(r.tag .. ": Birch rates the complete Hoenn dex as complete",
          text:find("is complete!", 1, true) ~= nil, text)
      end
      F.check(r.tag .. ": back on the field", closePokenav(), where())
      F.check(r.tag .. ": no crash screen", not F.reportCrash(r.tag))
    end
  end
  F.check("Birch gives the same Hoenn rating in all three regions",
    texts.hoenn_oldale ~= nil and texts.hoenn_oldale == texts.johto_cherrygrove
    and texts.hoenn_oldale == texts.kanto_pallet)
  F.finish()
end)
