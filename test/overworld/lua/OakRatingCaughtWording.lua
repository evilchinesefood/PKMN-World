-- Prof. Oak's Pokedex rating says "caught", as the Pokedex and Prof. Birch do (#1309, the owner's
-- choice B).
--
-- PokedexRating_Text_SeenXOwnedY and PokedexRating_Text_NationalDexSeenXOwnedY (FireRed's text)
-- ended "<n> POKeMON owned." while the Pokedex labels the same count CAUGHT and Birch says "you've
-- caught". Setup puts Oak's lab in its post-National-Dex state (scene 9, Oak home), turns the
-- National Dex on and writes the seen and caught flags; walking up to Oak and every page of the
-- rating are real input (A every 30 frames, instant text).
--   partial:  national 1-34 and Treecko to Torchic's line (252-260) seen, 1-15 and 252-254 caught:
--             Kanto 34 / 15, national 43 / 18, so the two lines print different counts.
--   largest:  every species seen and caught: Kanto 188 / 188 and national 1025 / 1025, the widest
--             counts the lines can print (then Oak's completion scene plays out).
-- Oracle: before each A the message box is searched for each line drawn in FONT_NORMAL from the
-- ROM's font, with a blank column after it. "<seen> POKeMON seen and" (the control) and "<caught>
-- POKeMON caught." must be on the screen whole, for the Kanto line and the national line, and
-- "<caught> POKeMON owned." never. A line that ran past the box would be cut and not found.
--
-- Run: test/overworld/mgba-run.sh test/overworld/lua/OakRatingCaughtWording.lua <rom>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "OakRatingCaughtWording")
local G = require("glyphtext").new(F, S)

local HUB = 100
local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local FLAG_SYS_POKEMON_GET, FLAG_SYS_POKEDEX_GET = 0x948, 0x949
local REGION_VARS_START = 0xA000
local VAR_OAKS_LAB_SCENE = REGION_VARS_START + 0x2E   -- VAR_KANTO_SLICE(0x2E)
local OAK = { x = 6, y = 3 }
local FLAG_HIDE_OAK_IN_HIS_LAB = 0xA40 + 0x2B
local NATIONAL_DEX_COUNT = 1025
-- FOREACH_SPECIES_IN_KANTO_DEX_ORDER: the 151 Kanto natives plus their cross-generation relatives.
local KANTO_ENTRIES = 188
-- The field message box's two text lines.
local BOX = { x0 = 0, y0 = 104, x1 = 239, y1 = 159 }
local CHAR_E_ACUTE = 0x1B

local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0
    and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function setFlag(n)
  local a = F.sb1() + S.SaveBlock1.flags + n // 8
  F.w8(a, F.r8(a) | (1 << (n % 8)))
end
local function clearFlag(n)
  local a = F.sb1() + S.SaveBlock1.flags + n // 8
  F.w8(a, F.r8(a) & ~(1 << (n % 8)))
end
local function dexBit(base, n, on)
  local a, m = F.sb1() + base + (n - 1) // 8, 1 << ((n - 1) % 8)
  F.w8(a, on and (F.r8(a) | m) or (F.r8(a) & ~m))
end
-- seen and caught are lists of { first, last } national number ranges.
local function inRanges(n, ranges)
  for _, r in ipairs(ranges) do if n >= r[1] and n <= r[2] then return true end end
  return false
end
local function setDex(seen, caught)
  for n = 1, NATIONAL_DEX_COUNT do
    dexBit(S.SaveBlock1.dexSeen, n, inRanges(n, seen))
    dexBit(S.SaveBlock1.dexCaught, n, inRanges(n, caught))
  end
end
local function regionVarSet(id, v)
  F.w16(F.sb3() + S.SaveBlock3.regionVars + (id - REGION_VARS_START) * 2, v)
end
local function instantText()
  local a = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(a, (F.r16(a) & ~7) | 3)
end

local SCRIPT_BUF = S.gStringVar4 + 960
local function runScript(bytes)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0); F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
  for _ = 1, 300 do F.idle(1); if F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN then break end end
end
local function enableNationalDex()
  local fn = S.EnableNationalPokedex | 1
  runScript({ 0x23, fn & 0xFF, (fn >> 8) & 0xFF, (fn >> 16) & 0xFF, fn >> 24, 0x02 })
end

local function awaitControl(tag, budget)
  local calm = 0
  for i = 1, budget or 2400 do
    calm = hasControl() and calm + 1 or 0
    if calm >= 20 then return true end
    if calm == 0 and i % 30 == 0 then F.press("B", 2) else F.idle(1) end
  end
  F.shot(tag .. "_nocontrol")
  return hasControl()
end

-- A line as character codes: "POKeMON" takes the game's e-acute.
local function codes(text)
  local t = {}
  for i = 1, #text do
    local ch = text:sub(i, i)
    if ch == "~" then t[#t + 1] = CHAR_E_ACUTE
    elseif ch == " " then t[#t + 1] = 0x00
    elseif ch == "." then t[#t + 1] = 0xAD
    elseif ch:match("%d") then t[#t + 1] = 0xA1 + tonumber(ch)
    elseif ch:match("%u") then t[#t + 1] = 0xBB + ch:byte() - 65
    else t[#t + 1] = 0xD5 + ch:byte() - 97 end
  end
  return t
end
-- The line's box has a blank column after it but none before: on the first line the bubble's rounded
-- edge reaches the column left of the text in the glyph's top rows.
local function onScreen(img, text)
  local c = codes(text)
  local w, h = G.width("normal", c) + 1, G.height("normal")
  return G.find(img, BOX.x0, BOX.y0, BOX.x1 - w, BOX.y1 - h, w, h, { { font = "normal", x = 0, y = 0, codes = c } }) ~= nil
end

-- Talk to Oak and page through to control, A every 30 frames. Just before each A the box is read
-- for every line in `lines`; the result says which were seen.
local function talkToOak(tag, lines)
  local seen = {}
  F.press("A", 2)
  local shots = 0
  for i = 1, 3000 do
    if i > 60 and hasControl() then break end
    if i % 30 == 28 then
      local img = client.screenshotImage()
      for _, l in ipairs(lines) do
        if not seen[l] and onScreen(img, l) then
          seen[l] = true
          if shots < 6 then shots = shots + 1; F.shot(tag .. "_" .. l:gsub("%W", "_")) end
        end
      end
    end
    joypad.set((i % 30 < 2) and { A = true } or {})
    emu.frameadvance()
  end
  joypad.set({})
  awaitControl(tag)
  return seen
end

local function rate(tag, seenRanges, caughtRanges, kanto, national)
  F.L("== " .. tag)
  setDex(seenRanges, caughtRanges)
  local seenCount, caughtCount = national[1], national[2]
  -- Through Pallet Town: warpTo onto the map the player is already on warps nobody.
  if not F.check(tag .. ": in Pallet Town", F.warpTo(0, 3, 7, 0, 0, 0, 0, 0, 0, 37, 0, tag .. "_pallet")) then return end
  awaitControl(tag .. "_pallet")
  -- Before the lab loads, so its ON_TRANSITION script places Oak for this state.
  regionVarSet(VAR_OAKS_LAB_SCENE, 9)
  clearFlag(FLAG_HIDE_OAK_IN_HIS_LAB)
  if not F.check(tag .. ": in Oak's lab", F.warpTo(0, 3, 8, 0, 0, 3, 0, 0, 0, 38, 3, tag)) then return end
  awaitControl(tag .. "_arrive")
  if not F.check(tag .. ": walked up to Oak", F.leg(OAK.x, OAK.y + 1)) then return end
  F.face("Up")
  local lines = {
    kanto[1] .. " POK~MON seen and", kanto[2] .. " POK~MON caught.", kanto[2] .. " POK~MON owned.",
    seenCount .. " POK~MON seen and", caughtCount .. " POK~MON caught.", caughtCount .. " POK~MON owned.",
  }
  local said = talkToOak(tag, lines)
  local function saw(l) return said[l] == true end
  F.check(tag .. ": Kanto line " .. kanto[1] .. " seen, on the screen whole", saw(lines[1]))
  F.check(tag .. ": Kanto line says " .. kanto[2] .. " caught, on the screen whole", saw(lines[2]))
  F.check(tag .. ": the Kanto line never says owned", not saw(lines[3]))
  F.check(tag .. ": national line " .. seenCount .. " seen, on the screen whole", saw(lines[4]))
  F.check(tag .. ": national line says " .. caughtCount .. " caught, on the screen whole", saw(lines[5]))
  F.check(tag .. ": the national line never says owned", not saw(lines[6]))
end

F.run(function()
  if not F.check("boots to the hub", F.boot(HUB)) then F.finish(); return end
  instantText()
  setFlag(FLAG_SYS_POKEMON_GET); setFlag(FLAG_SYS_POKEDEX_GET)
  awaitControl("setup")
  enableNationalDex()
  rate("partial", { { 1, 34 }, { 252, 260 } }, { { 1, 15 }, { 252, 254 } }, { 34, 15 }, { 43, 18 })
  local all = { { 1, NATIONAL_DEX_COUNT } }
  rate("largest", all, all, { KANTO_ENTRIES, KANTO_ENTRIES }, { NATIONAL_DEX_COUNT, NATIONAL_DEX_COUNT })
  F.check("the field is walkable at the end", F.ensureFree())
  F.check("no crash screen", not F.crashScreen())
  F.finish()
end)
