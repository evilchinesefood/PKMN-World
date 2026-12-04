-- Prof. Oak rates a complete Kanto Pokedex as complete.
--
-- GetProfOaksRatingMessageByCount (src/birch_pc.c) takes Mew off the Kanto caught count and calls
-- the dex complete at KANTO_DEX_COUNT - 1. FRLG's KANTO_DEX_COUNT was the dex's 151 entries, so
-- 150 without Mew was complete. Here KANTO_DEX_COUNT is KANTO_DEX_MEW + 1, one more than the
-- entries (the dex enum starts at KANTO_DEX_NONE), so the most the count can reach without Mew is
-- one short of that bar and Oak never says the dex is complete: a full Kanto dex gets the
-- "less than 150" line and the ordinary rating jingle.
--
-- Setup: a party, the Kanto region, Oak's lab scene where he rates on talk (scene 6), and the
-- caught flags. Walking up to Oak and talking through the rating is real input. GetProfOaksRating-
-- Message leaves its verdict in VAR_RESULT, which nothing after it in the script touches when the
-- National Dex is off.
--   complete:     every species caught except Mew. Oracle: VAR_RESULT TRUE (the complete line).
--   with_mew:     the same plus Mew. Oracle: TRUE.
--   short:        the Kanto dex minus Mew and one more (Bulbasaur). Oracle: FALSE (the control).
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/OakRatingKantoComplete.lua <rom>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "OakRatingKantoComplete")

local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local REGION_VARS_START = 0xA000
local VAR_OAKS_LAB_SCENE = 0xA02E
local LAB = { 38, 3 }
local NATIONAL_DEX_COUNT = 1025
local NATIONAL_DEX_MEW, NATIONAL_DEX_BULBASAUR = 151, 1

local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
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
local function setDex(n, on)
  for _, base in ipairs({ S.SaveBlock1.dexSeen, S.SaveBlock1.dexCaught }) do
    local a, m = F.sb1() + base + (n - 1) // 8, 1 << ((n - 1) % 8)
    F.w8(a, on and (F.r8(a) | m) or (F.r8(a) & ~m))
  end
end
local function flagPut(n, on)
  local a, m = F.sb1() + S.SaveBlock1.flags + n // 8, 1 << (n % 8)
  F.w8(a, on and (F.r8(a) | m) or (F.r8(a) & ~m))
end
local FLAG_HIDE_OAK_IN_HIS_LAB, FLAG_HIDE_RIVAL_IN_LAB = 0xA40 + 0x2B, 0xA40 + 0x2D
local function regionVarSet(id, v) F.w16(F.sb3() + S.SaveBlock3.regionVars + (id - REGION_VARS_START) * 2, v) end
local function setRegion(r) F.w32(S.gCurrentRegion, r); F.w8(F.sb2() + S.SaveBlock2.currentRegion, r) end

local function rate(tag)
  if not F.check(tag .. ": warp into Oak's lab", F.warpTo(0, 3, 8, 0, 0, 3, 0, 0, 0, LAB[1], LAB[2], tag), where()) then return end
  setRegion(1)
  for _ = 1, 600 do if hasControl() then break end F.idle(1) end
  if not F.check(tag .. ": walk up to Oak", F.route({ { 6, 11 }, { 7, 11 }, { 7, 5 }, { 6, 5 }, { 6, 4 } }, tag), where()) then return end
  F.face("Up")
  F.w16(S.gSpecialVar_Result, 0xFFFF)
  F.w8(S.gStringVar2, 0xFF)
  F.press("A", 2)
  local shots = 0
  for i = 1, 3000 do
    if i > 60 and hasControl() then break end
    if i % 40 == 0 then
      if shots < 10 then shots = shots + 1; F.shot(string.format("%s_page%d", tag, shots)) end
      F.press("A", 2)
    else F.idle(1) end
  end
  -- STR_VAR_2 holds the Kanto caught count the script buffered for "seen X, owned Y".
  local digits = {}
  for k = 0, 5 do
    local c = F.r8(S.gStringVar2 + k)
    if c < 0xA1 or c > 0xAA then break end
    digits[#digits + 1] = tostring(c - 0xA1)
  end
  local caught, verdict = tonumber(table.concat(digits)), F.r16(S.gSpecialVar_Result)
  F.L(string.format("  %s: Kanto caught=%s rating complete=%d", tag, tostring(caught), verdict))
  F.check(tag .. ": control returns after the rating", hasControl(), where())
  F.check(tag .. ": no crash screen", not F.reportCrash(tag))
  return caught, verdict
end

F.run(function()
  if not F.boot(100) then F.check("boot", false); F.finish(); return end
  createMon(25, 30)
  local opt = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(opt, (F.r16(opt) & ~7) | 3) -- Instant text
  regionVarSet(VAR_OAKS_LAB_SCENE, 6)
  flagPut(FLAG_HIDE_OAK_IN_HIS_LAB, false) -- Oak at his desk, as he stands once he is back in the lab
  flagPut(FLAG_HIDE_RIVAL_IN_LAB, true)
  for n = 1, NATIONAL_DEX_COUNT do setDex(n, n ~= NATIONAL_DEX_MEW) end

  local c1, v1 = rate("complete")
  F.check("complete: every Kanto species but Mew is rated complete", v1 == 1, "VAR_RESULT " .. tostring(v1) .. " caught " .. tostring(c1))

  setDex(NATIONAL_DEX_MEW, true)
  local c2, v2 = rate("with_mew")
  F.check("with_mew: the whole Kanto dex is rated complete", v2 == 1, "VAR_RESULT " .. tostring(v2) .. " caught " .. tostring(c2))
  F.check("with_mew: Mew adds one to the Kanto count", c1 and c2 and c2 == c1 + 1, tostring(c1) .. " -> " .. tostring(c2))

  setDex(NATIONAL_DEX_MEW, false)
  setDex(NATIONAL_DEX_BULBASAUR, false)
  local c3, v3 = rate("short")
  F.check("short: one species short of complete is not complete", v3 == 0, "VAR_RESULT " .. tostring(v3) .. " caught " .. tostring(c3))
  F.finish()
end)
