-- The TEACHY TV is not in this game. FRLG's Viridian City tutorial old man hands it over after his
-- catching demonstration (pokefirered's ViridianCity_EventScript_DoTutorialBattle does `giveitem
-- ITEM_TEACHY_TV`), and the port dropped the gift: no script in the tree gives the item, its
-- fieldUseFunc is ItemUseOutOfBattle_CannotUse, and FRLG's TV show was never ported. The Fame
-- Checker's gift lines in CeruleanCity_Frlg were rewritten to stop naming the device the player no
-- longer gets; the old man's were not, so every Kanto player who earns the BOULDERBADGE and talks
-- to him again is asked "Incidentally, is my old TEACHY TV helping you?" about an item that cannot
-- exist in a save, with a YES/NO whose NO answer scolds them for being "too busy ... for TEACHY TV".
--
-- No suite had read what this NPC says, and no suite covers the TEACHY TV or the FAME CHECKER at all.
--
-- The badge branch is the FIRST test in ViridianCity_EventScript_TutorialOldMan, ahead of every
-- scene-state branch, so it answers for a badge-holder at any point in his tutorial.
--
-- The suite talks to him for real on one fresh save, three times. A: lying in the road with no
-- badge (VAR_MAP_SCENE_VIRIDIAN_CITY_OLD_MAN 0), where he must refuse to let the player past and
-- name no device. B: the same tile with the BOULDERBADGE the Pewter Gym gives (FLAG_KANTO_BADGE_1).
-- C: the state the finished catching tutorial leaves (scene 2, which the coord triggers beside him
-- reach once Oak's parcel is delivered), with the city reloaded so ON_TRANSITION moves him off the
-- road, talked to under a seeded mash of every button, which is also how a player answers NO.
-- Every field message the flow prints is read out of gStringVar4 and decoded, and none of them may
-- name the TEACHY TV. The device is also absent from the bag: the Key Items pocket must never hold
-- ITEM_TEACHY_TV or ITEM_FAME_CHECKER.
--
-- Run: test/overworld/mgba-run.sh test/overworld/lua/ViridianTeachyTvGone.lua <rom> --out <dir>
--      [--env PW_TTV_SEED=<n>] --timeout 1800

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(require("symbols"), "ViridianTeachyTvGone")

local HUB = 100
local VIRIDIAN, VIRIDIAN_HOUSE_DOOR = { 37, 1 }, 1
local SCHOOL = { 39, 2 }
local FLAG_KANTO_BADGE_1 = 0xA4B                 -- FLAG_KANTO_BASE(0xA40) + 0x0B
local VAR_OLD_MAN = 0xA02A                       -- VAR_KANTO_SLICE(0x2A), SaveBlock3.regionVars
local ITEM_TEACHY_TV, ITEM_FAME_CHECKER = 726, 725
local CONTEXT_RUNNING = 0
local seed = tonumber(os.getenv("PW_TTV_SEED") or "") or 7261

local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function varAddr(id)
  if id >= 0xA000 then return F.sb3() + S.SaveBlock3.regionVars + (id - 0xA000) * 2 end
  return F.sb1() + S.SaveBlock1.vars + (id - 0x4000) * 2
end
local function getVar(id) return F.r16(varAddr(id)) end
local function setVar(id, v) F.w16(varAddr(id), v) end
local function flagAddr(id) return F.sb1() + S.SaveBlock1.flags + id // 8, id % 8 end
local function flagSet(id) local a, b = flagAddr(id); F.w8(a, F.r8(a) | (1 << b)) end
local function d(n) return (n // 100) % 10, (n // 10) % 10, n % 10 end
local function warp(m, w, tag)
  local gh, gt, go = d(m[1]); local mh, mt, mo = d(m[2]); local wh, wt, wo = d(w)
  return F.warpTo(gh, gt, go, mh, mt, mo, wh, wt, wo, m[1], m[2], tag)
end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_RUNNING
end

-- ---------------------------------------------------------------------------
-- What the box says. ShowFieldMessage expands the script's string into
-- gStringVar4 (field_message_box.c), so the text actually printed is readable
-- without decoding glyphs out of VRAM. Charmap: 'A' = 0xBB, 'a' = 0xD5,
-- '0' = 0xA1, ' ' = 0x00, 0xFF = EOS (charmap.txt).
-- ---------------------------------------------------------------------------
local function decodeStr(addr, maxLen)
  local out = {}
  for i = 0, (maxLen or 400) - 1 do
    local b = F.r8(addr + i)
    if b == 0xFF then break end
    local c
    if b == 0x00 then c = " "
    elseif b >= 0xA1 and b <= 0xAA then c = string.char(48 + b - 0xA1)
    elseif b == 0xAB then c = "!"
    elseif b == 0xAC then c = "?"
    elseif b == 0xAD then c = "."
    elseif b == 0xB8 then c = ","
    elseif b >= 0xBB and b <= 0xD4 then c = string.char(65 + b - 0xBB)
    elseif b >= 0xD5 and b <= 0xEE then c = string.char(97 + b - 0xD5)
    elseif b == 0xFA or b == 0xFB or b == 0xFE then c = " / "
    else c = "~" end
    out[#out + 1] = c
  end
  return table.concat(out)
end

local seen, seenOrder = {}, {}
local function sampleText()
  if F.r8(S.gStringVar4) == 0xFF then return end
  local s = decodeStr(S.gStringVar4)
  if #s > 0 and not seen[s] then seen[s] = true; seenOrder[#seenOrder + 1] = s end
end
local function poisonText() F.w8(S.gStringVar4, 0xFF) end
local function sawPhrase(p)
  for _, s in ipairs(seenOrder) do if s:find(p, 1, true) then return true end end
  return false
end
local function namesTeachyTv()
  local hits = {}
  for _, s in ipairs(seenOrder) do
    if s:find("TEACHY") or s:find("Teachy") then hits[#hits + 1] = s end
  end
  return hits
end

local rng = seed
local function rand(n) rng = (rng * 1103515245 + 12345) & 0x7FFFFFFF; return rng % n end
local MASH = { "A", "B", "Start", "Select", "L", "R", "Up", "Down", "Left", "Right" }

-- Talk to whoever the player faces and page the whole scene, sampling every box it prints.
--
-- Paging with B, not A. Each of these scripts releases the player at its end, and an A press while
-- he still faces the old man re-opens the same script, so an A-spam driver re-prints the first box
-- of the scene instead of reaching the next one. B pages a message box just as well, starts
-- nothing, and answers a YES/NO as NO, which is the arm with the second TEACHY TV line in it.
local function talk(dir, budget, mash, tag)
  F.face(dir)
  poisonText()
  F.press("A", 2)
  local shot = false
  for i = 1, budget do
    sampleText()
    if not shot and F.r8(S.gStringVar4) ~= 0xFF then
      F.idle(100); F.shot(tag .. "_box"); shot = true     -- the first box with its page drawn
    end
    if F.reportCrash(tag .. "_" .. i) then return false end
    if i > 8 and hasControl() and F.r8(S.gStringVar4) == 0xFF then break end
    if mash then
      F.press(MASH[rand(#MASH) + 1], 1 + rand(3)); F.idle(4 + rand(14))
    else
      F.press("B", 2); F.idle(18)
    end
    if i % 7 == 0 then poisonText() end       -- let a repeat of the same box register again
  end
  for _ = 1, 40 do
    if hasControl() then break end
    sampleText(); F.press("B", 2); F.idle(16)
  end
  return hasControl()
end

-- keyItemSlot returns the slot index or a negative when the pocket does not hold the item.
local function bagHolds(id) return (F.keyItemSlot(id)) >= 0 end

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

F.run(function()
  if not F.boot(HUB) then F.check("boot", false); F.finish(); return end
  F.L("  seed=" .. seed)
  createMon(1, 10)                                     -- the tutorial battle parks the real party

  -- Segment A: no badge. He is lying across the road at (21,11) and must only refuse.
  F.check("A: warped into Viridian City", warp(VIRIDIAN, VIRIDIAN_HOUSE_DOOR, "viridianA"), where())
  F.dismiss(20)
  F.check("A: old man scene starts at 0", getVar(VAR_OLD_MAN) == 0, "var=" .. getVar(VAR_OLD_MAN))
  F.check("A: walked to the blocked road tile", F.route({ { 21, 12 } }, "toRoadman"), where())
  F.shot("A_before_talk")
  local okA = talk("Up", 60, false, "nobadge")
  F.shot("A_after_talk")
  F.check("A: control returned after the no-badge talk", okA, where())
  F.check("A: the field is walkable after the no-badge talk", F.ensureFree(), where())
  F.check("A: no device named before the badge", #namesTeachyTv() == 0, seenOrder[1] or "no boxes")

  -- Segment B: the same tile, the same man, with the BOULDERBADGE. The badge branch is tested
  -- before any scene-state branch, so this is the whole difference.
  flagSet(FLAG_KANTO_BADGE_1)
  F.check("B: walked back to the road tile", F.route({ { 21, 12 } }, "toRoadmanB"), where())
  -- sMenu is a static that keeps the last menu's fields, so zero them first or the YES/NO test
  -- below reads whatever drew last (see test/overworld/README.md section 7).
  F.w8(S.sMenu + S.Menu.cursorPos, 0); F.w8(S.sMenu + S.Menu.maxCursorPos, 0)
  local okB = talk("Up", 90, false, "postbadge")
  F.shot("B_post_badge_box")
  F.check("B: control returned after the post-badge talk", okB, where())
  local menuLive = F.r8(S.sMenu + S.Menu.maxCursorPos)
  F.check("B: no YES/NO was offered about a device the save cannot hold", menuLive ~= 1,
    "sMenu.maxCursorPos=" .. menuLive)
  F.check("B: the field is walkable after the post-badge talk", F.ensureFree(), where())

  -- Segment C: the state a finished tutorial leaves, which is where most badge-holders meet him.
  -- The city has to reload for ON_TRANSITION to move him off the road; warpTo waits for a standing
  -- player by itself, so nothing steps on the school's own door row.
  setVar(VAR_OLD_MAN, 2)
  F.check("C: stepped into the school", warp(SCHOOL, 0, "school"), where())
  F.check("C: back in Viridian City", warp(VIRIDIAN, VIRIDIAN_HOUSE_DOOR, "viridianC"), where())
  F.dismiss(20)
  F.check("C: walked up the road he no longer blocks", F.route({ { 21, 12 }, { 21, 7 } }, "toOldmanC"), where())
  local okC = talk("Up", 120, true, "mash")
  F.shot("C_after_mash")
  F.check("C: control returned after the mashed talk", okC, where())
  F.check("C: the field is walkable after the mashed talk", F.ensureFree(), where())

  -- The verdict: what the man actually said, and what the bag holds.
  for i, s in ipairs(seenOrder) do F.L(string.format("  box %2d: %s", i, s)) end
  local hits = namesTeachyTv()
  F.check("no field message names the TEACHY TV", #hits == 0, hits[1] or ("boxes=" .. #seenOrder))
  -- Guard against a vacuous pass: the assertion above is only worth anything if the reader saw
  -- this man's own words, so name one of them.
  F.check("the reader captured the old man's own lines",
    #seenOrder >= 2 and sawPhrase("private property"), "boxes=" .. #seenOrder)
  local _, pocket = F.keyItemSlot(ITEM_TEACHY_TV)
  F.check("the bag holds no TEACHY TV", not bagHolds(ITEM_TEACHY_TV), table.concat(pocket, ","))
  F.check("the bag holds no FAME CHECKER", not bagHolds(ITEM_FAME_CHECKER), table.concat(pocket, ","))
  F.finish()
end)
