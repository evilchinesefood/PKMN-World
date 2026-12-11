-- The BW type icons show in the Kanto tutorial battle's move menu, as in every other battle.
--
-- The first rival battle in Oak's lab (`trainerbattle_earlyrival` with RIVAL_BATTLE_TUTORIAL, so
-- BATTLE_TYPE_FIRST_BATTLE in Kanto) runs the player on the Oak and old man controller. Its move menu
-- opens through `OakOldManHandleChooseMove`, which parks one frame in `OakHandleChooseMove_WaitDma3`
-- before `OakOldManHandleInputChooseMove`. The type icons (#1266) are destroyed on any frame their
-- battler's controller is not a move-menu function, and that wait was not one, so on master the icons
-- live for a single frame and the tutorial's move menu shows none.
--
-- By real input in a battle started by the same script command the lab uses: FIGHT, the move menu,
-- Select (which does nothing here), B to the action menu and FIGHT again, a second turn after Growl,
-- and a win by Swift. The player's Bulbasaur is "Flowerpowers" at level 100, the longest name and level.
-- On each move menu screen every icon sprite must be whole on screen and level with its box's HP bar,
-- and the same screen with the icons hidden must find none (the control). At the action menu none show.
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "KantoTutorialTypeIcons")

local HUB_GROUP = 100
local BP, SP = S.BattlePokemon, S.Sprite
local SPECIES_BULBASAUR = 1
local MOVE_TACKLE, MOVE_GROWL, MOVE_VINE_WHIP, MOVE_SWIFT = 33, 45, 22, 129
local TRAINER_RIVAL_OAKS_LAB_SQUIRTLE = 1322
local TRAINER_BATTLE_EARLY_RIVAL, RIVAL_BATTLE_TUTORIAL = 14, 3
local BATTLE_TYPE_FIRST_BATTLE = 1 << 4
local FLAG_KANTO_BADGE_1 = 0xA4B                    -- FLAG_KANTO_BASE + 0x0B: a level 100 obeys with all eight
local MOVE_MENU_BG0_Y = 320                         -- set by both move menus' DMA wait
local CONTEXT_RUNNING = 0
local TYPE_ICON_TAG, TYPE_ICON_TAG_2 = 0x2720, 0x2721
local OBJ_VRAM, OBJ_PAL = 0x06010000, 0x05000200
local HP_OUTLINE = 0x524A5A                         -- the HP bar's top and bottom rows

local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end
local SCRIPT_BUF = S.gStringVar4 + 960
local function runScript(bytes, frames)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
  F.idle(frames or 40)
end
local function partySlot(side, i) return S.gParties + (side * 6 + i) * S.Pokemon.size end
local function clearParty()
  for off = 0, 6 * S.Pokemon.size - 4, 4 do F.w32(S.gParties + off, 0) end
  F.w8(S.gPartiesCount, 0)
end
local function createMon(species, level, moves)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = 6
  le16(b, species); le16(b, level)
  le32(b, 1 | (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
  le16(b, 0)
  for i = 1, 4 do le16(b, moves[i]) end
  b[#b + 1] = 0x02
  runScript(b)
end
-- A nickname of up to 12 letters: letters 11 and 12 sit in the encrypted substructure 0.
local function setNickname(a, name)
  local t = {}
  for i = 1, #name do
    local n = name:byte(i)
    t[i] = (n >= 65 and n <= 90) and (0xBB + n - 65) or (0xD5 + n - 97)
  end
  for i = 0, 9 do F.w8(a + 8 + i, t[i + 1] or 0xFF) end
  local key = F.r32(a) ~ F.r32(a + 4)
  local w, o = {}, {}
  for i = 0, 11 do w[i] = F.r32(a + 32 + i * 4) ~ key end
  for i = 0, 3 do o[i] = F.r8(S.sSubstructOffsets + i * 24 + F.r32(a) % 24) * 3 end
  w[o[0] + 1] = (w[o[0] + 1] & ~(0xFF << 21)) | ((t[11] or 0xFF) << 21)
  w[o[0] + 2] = (w[o[0] + 2] & ~(0xFF << 22)) | ((t[12] or 0xFF) << 22)
  local sum = 0
  for i = 0, 11 do F.w32(a + 32 + i * 4, w[i] ~ key); sum = sum + (w[i] & 0xFFFF) + (w[i] >> 16) end
  F.w16(a + 28, sum & 0xFFFF)
end

local function mon(b) return S.gBattleMons + b * BP.size end
local function ctrl(b) return F.r32(S.gBattlerControllerFuncs + 4 * b) & ~1 end
local function inBattle() return F.cb2() == (S.BattleMainCB2 & ~1) end
local function fading() return (F.r32(S.gPaletteFade + S.PaletteFade.activeWord) & 0x80000000) ~= 0 end
local function actionReady()
  if not inBattle() or fading() then return false end
  local fn = ctrl(0)
  for _, a in ipairs(S.ActionInputFunctions) do if fn == (a & ~1) then return true end end
  return false
end
local function moveMenu() return inBattle() and not actionReady() and F.r16(S.gBattle_BG0_Y) == MOVE_MENU_BG0_Y end
local function waitFor(pred, n)
  for _ = 1, n or 600 do if pred() then F.idle(24); return true end; F.idle(1) end
  return false
end
local function k(btn, gap) F.press(btn, 2); F.idle(gap or 20) end
local function hasControl() return F.ow() and F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_RUNNING end

-- ---- the icons (as in BattleTypeIconsWhole.lua) ---------------------------------------------------
-- The type icon sprites in use; with `hidden`, the invisible ones too.
local function iconSprites(hidden)
  local out = {}
  for i = 0, SP.count - 1 do
    local a = S.gSprites + i * SP.stride
    local t = F.r32(a + SP.template)
    if (F.r8(a + SP.inUse) & (hidden and 1 or 5)) == 1 and t >= 0x08000000 and t < 0x0A000000 then
      local tag = F.r16(t)
      if tag == TYPE_ICON_TAG or tag == TYPE_ICON_TAG_2 then out[#out + 1] = a end
    end
  end
  return out
end
local function setIconsHidden(on)
  for _, a in ipairs(iconSprites(true)) do F.w8(a + SP.inUse, on and (F.r8(a + SP.inUse) | 4) or (F.r8(a + SP.inUse) & ~4)) end
end
local function rgb(c)
  local function e(v) return (v << 3) | (v >> 2) end
  return (e(c & 31) << 16) | (e((c >> 5) & 31) << 8) | e((c >> 10) & 31)
end
local function picture(a)
  local attr1, attr2 = F.r16(a + 2), F.r16(a + 4)
  local tile, pal, flip = attr2 & 0x3FF, attr2 >> 12, (attr1 >> 12) & 1
  local p = {}
  for r = 0, 11 do
    for c = 0, 7 do
      local byte = F.r8(OBJ_VRAM + (tile + r // 8) * 32 + (r % 8) * 4 + c // 2)
      local idx = (c % 2 == 0) and (byte & 15) or (byte >> 4)
      p[r * 8 + (flip == 1 and 7 - c or c)] = idx ~= 0 and rgb(F.r16(OBJ_PAL + pal * 32 + idx * 2))
    end
  end
  return p
end
local function drawnTop(img, a, p)
  local left = F.rs16(a + 0x20) + F.rs16(a + 0x24) + F.rs8(a + 0x28)
  local top0 = F.rs16(a + 0x22) + F.rs16(a + 0x26) + F.rs8(a + 0x29)
  if left < 0 or left + 7 > 239 then return nil, left end
  for _, dy in ipairs({ 0, 1, -1 }) do
    local top, ok = top0 + dy, top0 + dy >= 0 and top0 + dy + 11 <= 159
    for r = 0, 11 do
      if not ok then break end
      for c = 0, 7 do
        local want = p[r * 8 + c]
        if want and (img:getPixel(left + c, top + r) & 0xFFFFFF) ~= want then ok = false; break end
      end
    end
    if ok then return top, left end
  end
  return nil, left
end
local function barMiddle(img, battler)
  local hb = S.gSprites + F.r8(S.gHealthboxSpriteIds + battler) * SP.stride
  local x = F.rs16(hb + 0x20) + (battler % 2 == 1 and 28 or 45)
  local boxY = F.rs16(hb + 0x22) + F.rs16(hb + 0x26)
  for y = math.max(boxY - 16, 0), math.min(boxY + 14, 156) do
    if (img:getPixel(x, y) & 0xFFFFFF) == HP_OUTLINE and (img:getPixel(x, y + 3) & 0xFFFFFF) == HP_OUTLINE
      and (img:getPixel(x, y + 1) & 0xFFFFFF) ~= HP_OUTLINE then
      return y + 1.5
    end
  end
  return nil
end

-- Bulbasaur (Grass, Poison) and Squirtle (Water): three icons, each whole and level with its HP bar.
local function checkIcons(tag)
  F.idle(30)
  local sprites = iconSprites()
  F.check(tag .. ": the three type icons show", #sprites == 3, "icons=" .. #sprites)
  local img = client.screenshotImage()
  F.shot(tag)
  local found, sides = {}, { [0] = 0, [1] = 0 }
  for i, a in ipairs(sprites) do
    local p = picture(a)
    local top, left = drawnTop(img, a, p)
    local battler = F.r16(a + 0x2E)
    sides[battler % 2] = sides[battler % 2] + 1
    F.check(string.format("%s: icon %d (battler %d) is whole on screen", tag, i, battler), top ~= nil,
      string.format("left=%d y=%d", left, F.rs16(a + 0x22)))
    if top then
      local bar = barMiddle(img, battler)
      F.check(string.format("%s: icon %d's middle is level with the HP bar's middle", tag, i),
        bar ~= nil and top + 5.5 == bar, string.format("icon middle=%.1f bar middle=%s", top + 5.5, tostring(bar)))
    end
    found[i] = { a = a, p = p }
  end
  F.check(tag .. ": two icons on Bulbasaur's box and one on Squirtle's", sides[0] == 2 and sides[1] == 1,
    string.format("player=%d foe=%d", sides[0], sides[1]))
  setIconsHidden(true)
  F.idle(3)
  local off = client.screenshotImage()
  local still = 0
  for _, s in ipairs(found) do if drawnTop(off, s.a, s.p) then still = still + 1 end end
  F.check(tag .. ": with the icons hidden, no icon is found (the control)", still == 0, "found=" .. still)
  setIconsHidden(false)
  F.idle(4)
end

local function steerFight()
  for _ = 1, 4 do
    if F.r8(S.gActionSelectionCursor) == 0 then return true end
    k("Up", 10); k("Left", 10)
  end
  return F.r8(S.gActionSelectionCursor) == 0
end
local function openMoves(tag)
  if not F.check(tag .. ": the action menu is up", waitFor(actionReady, 3000)) then F.shot(tag .. "_no_action"); return false end
  steerFight()
  k("A", 6)
  return F.check(tag .. ": FIGHT opens the move menu", waitFor(moveMenu, 300), string.format("ctrl=%08X bg0y=%d", ctrl(0), F.r16(S.gBattle_BG0_Y)))
end
local function pickMove(slot)                         -- 0 top left, 1 top right, 2 bottom left, 3 bottom right
  k("Up", 8); k("Left", 8)
  if slot % 2 == 1 then k("Right", 8) end
  if slot >= 2 then k("Down", 8) end
  k("A", 24)
end
-- Through the turn's text and Oak's lines, A at a reader's pace, to the next action menu or the field.
local function playTurn(tag)
  for i = 1, 4000 do
    if actionReady() or hasControl() then return true end
    if F.reportCrash(tag) then return false end
    if i % 30 == 0 then F.press("A", 2) end
    F.idle(1)
  end
  return false
end

F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot to the hub", false); F.finish(); return end
  F.idle(40)
  local o = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(o, (F.r16(o) & ~0x207) | (1 << 9) | 3)  -- instant text, battle scene off
  F.ensureFree()
  if not F.check("warp to Pallet Town", F.warpTo(0,3,7,0,0,0,0,0,0,37,0,"pallet")) then F.finish(); return end
  F.idle(60)
  for i = 0, 7 do
    local a = F.sb1() + S.SaveBlock1.flags + (FLAG_KANTO_BADGE_1 + i) // 8
    F.w8(a, F.r8(a) | (1 << ((FLAG_KANTO_BADGE_1 + i) % 8)))
  end
  clearParty()
  createMon(SPECIES_BULBASAUR, 100, { MOVE_TACKLE, MOVE_GROWL, MOVE_VINE_WHIP, MOVE_SWIFT })
  setNickname(partySlot(0, 0), "Flowerpowers")

  -- trainerbattle_earlyrival TRAINER_RIVAL_OAKS_LAB_SQUIRTLE, RIVAL_BATTLE_TUTORIAL (as in the lab).
  local TEXT = SCRIPT_BUF + 80
  local b = { 0x5C, (TRAINER_BATTLE_EARLY_RIVAL << 4) | (1 << 2), 0 }; le16(b, TRAINER_RIVAL_OAKS_LAB_SQUIRTLE)
  le32(b, 0); le32(b, TEXT); le32(b, 0)
  b[#b + 1] = 0; le16(b, 0); le32(b, 0); le32(b, 0); le32(b, 0)
  le32(b, TEXT); le32(b, 0); b[#b + 1] = RIVAL_BATTLE_TUTORIAL
  while #b < 80 do b[#b + 1] = 0x02 end
  b[#b + 1] = 0xFF
  runScript(b, 60)
  if not F.check("the tutorial battle starts", playTurn("intro") and inBattle()) then F.finish(); return end
  F.check("it is Kanto's first battle (Oak's tutorial)", (F.battleFlags() & BATTLE_TYPE_FIRST_BATTLE) ~= 0,
    string.format("flags=%08X", F.battleFlags()))
  F.idle(30)
  F.shot("action")
  F.check("the action menu shows no type icon", #iconSprites() == 0, "icons=" .. #iconSprites())

  -- Turn 1: the move menu, move switching and back, the action menu and the move menu again.
  if openMoves("turn 1") then
    checkIcons("turn1_moves")
    k("Select", 30)                                     -- no move switching in the BW move menu
    F.check("turn 1: Select leaves the move menu up", moveMenu())
    checkIcons("turn1_after_select")
    k("B", 30)
    F.check("turn 1: B returns to the action menu", waitFor(actionReady, 120))
    F.check("turn 1: the action menu shows no type icon", #iconSprites() == 0, "icons=" .. #iconSprites())
  end
  if openMoves("turn 1 again") then
    checkIcons("turn1_moves_again")
    pickMove(1)                                         -- Growl
    F.check("turn 1: no type icon after the move is chosen", #iconSprites() == 0, "icons=" .. #iconSprites())
  end
  F.check("turn 1 plays out", playTurn("turn 1"))

  -- Turn 2: the move menu again, then Swift (it never misses) on a Squirtle left at 1 HP.
  if openMoves("turn 2") then
    checkIcons("turn2_moves")
    F.w16(mon(1) + BP.hp, 1)
    pickMove(3)                                         -- Swift
  end
  -- Oak's closing lines, then the Pallet Town arrival line the warp left pending: control must hold.
  local held = 0
  for i = 1, 6000 do
    held = hasControl() and held + 1 or 0
    if held >= 90 then break end
    if F.reportCrash("end") then break end
    if i % 30 == 0 then F.press(inBattle() and "A" or "B", 2) end
    F.idle(1)
  end
  F.check("the battle is won", F.outcome() == 1, "outcome=" .. F.outcome())
  F.check("control returns on the field", hasControl())
  F.shot("field")
  F.check("no crash screen", not F.crashScreen())
  F.finish()
end)
