-- The type icons beside the BW health boxes are whole and level with the HP bar (issue #1266).
--
-- With the BW battle UI the expansion's type icons kept their classic places, which now lie under the
-- new health boxes: on master each icon is hidden behind a box, or shows as a sliver. They should sit
-- on the box's arrow tip, every pixel visible, each icon's middle on the middle of that box's HP bar.
--
-- By real input (the battles start from a script, the menus, the moves, the target cursor and Start
-- are pressed): a wild single (Venusaur against Magikarp, 12-letter nicknames, poisoned and paralysed,
-- the foe's HP percentage on), a wild double (Venusaur and Arcanine against Pidgey and Magikarp: the
-- left move menu, the target cursor, the right move menu), the same double with 12-letter nicknames,
-- four status badges and the HP numbers shown with Start, and a trainer single. On every screen each
-- type icon sprite is cut from the screenshot and must equal, pixel for pixel, the picture its own
-- tiles and palette draw (so nothing covers it and it covers nothing of itself), and its middle row
-- must match the middle of its box's HP bar found on the same screen. The same frame with the icons
-- hidden is the control: there the check must find no icon.
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "BattleTypeIconsWhole")

local HUB_GROUP = 100
local BP, SP = S.BattlePokemon, S.Sprite
local SPECIES_VENUSAUR, SPECIES_PIDGEY, SPECIES_ARCANINE, SPECIES_MAGIKARP = 3, 16, 59, 129
local MOVE_SPLASH, MOVE_SWIFT = 150, 129
local MOVES_VENUSAUR = { 202, 188, 137, 235 }       -- Giga Drain, Sludge Bomb, Glare, Synthesis
local MOVES_ARCANINE = { 53, 245, 137, 242 }        -- Flamethrower, Extreme Speed, Glare, Crunch
local STATUS_PSN, STATUS_BRN, STATUS_PAR = 1 << 3, 1 << 4, 1 << 6
local FLAG_QOL_FOE_HP_PERCENT = 0x2F
local FLAG_BADGE01 = 0x94F
local TRAINER_SAWYER_1 = 1
local ACTION_RUN = 3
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
local function flag(n, on)
  local a = F.sb1() + S.SaveBlock1.flags + n // 8
  F.w8(a, on and (F.r8(a) | (1 << (n % 8))) or (F.r8(a) & ~(1 << (n % 8))))
end
local function partySlot(side, i) return S.gParties + (side * 6 + i) * S.Pokemon.size end
local function clearParty()
  for off = 0, 6 * S.Pokemon.size - 4, 4 do F.w32(S.gParties + off, 0) end
  F.w8(S.gPartiesCount, 0)
end
local function createMon(species, moves)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = 6
  le16(b, species); le16(b, 50)
  le32(b, 1 | (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
  le16(b, 0)
  for i = 1, 4 do le16(b, moves[i]) end
  b[#b + 1] = 0x02
  runScript(b)
end
-- A nickname of up to 12 letters: BoxPokemon +8 holds letters 1-10, letters 11 and 12 sit in the
-- encrypted substructure 0, so it is re-encrypted and its checksum redone.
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
local function actionReady(b)
  if not inBattle() or fading() then return false end
  local fn = ctrl(b)
  for _, a in ipairs(S.ActionInputFunctions) do if fn == (a & ~1) then return true end end
  return false
end
local function moveMenu(b) return inBattle() and ctrl(b) == (S.HandleInputChooseMove & ~1) end
local function targeting(b) return ctrl(b) == (S.HandleInputChooseTarget & ~1) end
local function waitFor(pred, n)
  for _ = 1, n or 600 do if pred() then F.idle(24); return true end; F.idle(1) end
  return false
end
local function k(btn, gap) F.press(btn, 2); F.idle(gap or 20) end
local function hasControl() return F.ow() and F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_RUNNING end
local function foesSplash()
  for f = 1, F.r8(S.gBattlersCount) - 1, 2 do
    for s = 0, 3 do F.w16(mon(f) + BP.moves + 2 * s, MOVE_SPLASH); F.w8(mon(f) + BP.pp + s, 30) end
  end
end

-- setwildbattle, then names and statuses on the wild Pokemon, then dowildbattle.
local function startWild(sp1, sp2, lv, foes)
  local b = { 0xB6 }
  le16(b, sp1); b[#b + 1] = lv; le16(b, 0); le16(b, sp2 or 0); b[#b + 1] = sp2 and lv or 0; le16(b, 0)
  b[#b + 1] = 0x02
  runScript(b)
  for i, foe in ipairs(foes or {}) do
    setNickname(partySlot(1, i - 1), foe.nick)
    F.w32(partySlot(1, i - 1) + S.Pokemon.status, foe.status)
  end
  runScript({ 0xB7, 0x02 })
  local need = sp2 and 4 or 2
  for i = 1, 3000 do
    if inBattle() and F.r8(S.gBattlersCount) >= need and actionReady(0) then foesSplash(); F.idle(20); return true end
    if F.reportCrash("battle start") then return false end
    if i % 20 == 0 then F.press("B", 2) else F.idle(1) end
  end
  return false
end
-- trainerbattle_no_intro_no_reveal against Sawyer.
local function startTrainer()
  local b = { 0x5C, (15 << 4) | (1 << 2), 0 }; le16(b, TRAINER_SAWYER_1)
  le32(b, 0); le32(b, SCRIPT_BUF + 60); le32(b, 0)
  b[#b + 1] = 0; le16(b, 0); le32(b, 0); le32(b, 0); le32(b, 0)
  le32(b, 0); le32(b, 0); b[#b + 1] = 0
  b[#b + 1] = 0x02
  while #b < 60 do b[#b + 1] = 0x02 end
  b[#b + 1] = 0xFF
  runScript(b, 60)
  for i = 1, 4000 do
    if actionReady(0) then F.idle(20); return (F.battleFlags() & 8) ~= 0 end
    if F.reportCrash("trainer start") then return false end
    if i % 30 == 0 then F.press("B", 2) else F.idle(1) end
  end
  return false
end
local function openMoves(b)
  if not waitFor(function() return actionReady(b) end, 900) then return false end
  for _ = 1, 3 do if F.r8(S.gActionSelectionCursor + b) == 0 then break end; k("Up", 10); k("Left", 10) end
  k("A", 6)
  return waitFor(function() return moveMenu(b) end, 300)
end
local function pickMove(n)                           -- 0 top left, 1 top right, 2 bottom left
  k("Up", 8); k("Left", 8)
  if n == 1 then k("Right", 8) end
  if n == 2 then k("Down", 8) end
  k("A", 24)
end
local function cursorOn(want)
  for _, d in ipairs({ "Left", "Right", "Up", "Down", "Left", "Right" }) do
    if F.r8(S.gMultiUsePlayerCursor) == want then F.idle(20); return true end
    k(d, 14)
  end
  return F.r8(S.gMultiUsePlayerCursor) == want
end
-- A wild battle ends by Swift (it never misses and no foe here is immune) against foes left at 1 HP.
local function winWild(tag)
  for _ = 1, 6 do
    for f = 1, F.r8(S.gBattlersCount) - 1, 2 do if F.r16(mon(f) + BP.hp) > 0 then F.w16(mon(f) + BP.hp, 1) end end
    local b
    for _ = 1, 3000 do
      if F.ow() or not inBattle() then break end
      b = actionReady(0) and 0 or (actionReady(2) and 2 or nil)
      if b then break end
      if moveMenu(0) or moveMenu(2) then F.press("B", 2); F.idle(20) else F.idle(1) end
    end
    if not b then break end
    F.w16(mon(b) + BP.moves, MOVE_SWIFT); F.w8(mon(b) + BP.pp, 20)
    if openMoves(b) then
      pickMove(0)
      local fn = ctrl(b)
      if fn == (S.HandleInputShowTargets & ~1) or fn == (S.HandleInputChooseTarget & ~1) then k("A", 20) end
    end
  end
  for _ = 1, 1500 do if hasControl() then break end; F.press("B", 2); F.idle(8) end
  F.idle(60)
  F.check(tag .. ": the battle is won and control returns on the field", hasControl())
end
local function steer(want)
  for _ = 1, 8 do
    local cur = F.r8(S.gActionSelectionCursor)
    if cur == want then return true end
    local key
    if (cur & 1) ~= (want & 1) then key = (cur & 1) < (want & 1) and "Right" or "Left"
    else key = (cur & 2) < (want & 2) and "Down" or "Up" end
    k(key, 10)
  end
  return F.r8(S.gActionSelectionCursor) == want
end
local function forfeit(tag)
  F.check(tag .. ": the cursor is on RUN", steer(ACTION_RUN))
  k("A", 30)
  for i = 1, 900 do
    if ctrl(0) == (S.PlayerHandleYesNoInput & ~1) then break end
    if i % 20 == 0 then F.press("B", 2) end
    F.idle(2)
  end
  F.idle(20)
  k("Up", 20); k("A", 20)
  for i = 1, 6000 do
    if i % 30 == 0 and hasControl() then break end
    joypad.set((i % 24 < 2) and { B = true } or {}); emu.frameadvance()
  end
  F.check(tag .. ": control returns on the field", hasControl())
end

-- ---- the icons -------------------------------------------------------------------------------------
local function iconSprites()
  local out = {}
  for i = 0, SP.count - 1 do
    local a = S.gSprites + i * SP.stride
    local t = F.r32(a + SP.template)
    if (F.r8(a + SP.inUse) & 5) == 1 and t >= 0x08000000 and t < 0x0A000000 then
      local tag = F.r16(t)
      if tag == TYPE_ICON_TAG or tag == TYPE_ICON_TAG_2 then out[#out + 1] = a end
    end
  end
  return out
end
local function setIconsHidden(on)
  for i = 0, SP.count - 1 do
    local a = S.gSprites + i * SP.stride
    local t = F.r32(a + SP.template)
    if (F.r8(a + SP.inUse) & 1) == 1 and t >= 0x08000000 and t < 0x0A000000
      and (F.r16(t) == TYPE_ICON_TAG or F.r16(t) == TYPE_ICON_TAG_2) then
      F.w8(a + SP.inUse, on and (F.r8(a + SP.inUse) | 4) or (F.r8(a + SP.inUse) & ~4))
    end
  end
end
local function rgb(c)
  local function e(v) return (v << 3) | (v >> 2) end
  return (e(c & 31) << 16) | (e((c >> 5) & 31) << 8) | e((c >> 10) & 31)
end
-- What one icon sprite draws in rows 0-11 of its 8x16 frame (false where it is clear), read from its
-- own tiles in OBJ VRAM and its own palette, flipped as its OAM says.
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
-- The screen row where the sprite's picture is drawn whole, or nil. The log reads the sprite a frame
-- away from the one on screen and the active box (the icons with it) bounces a row, so the row the
-- sprite gives and the rows beside it are tried; the picture must match all 96 pixels at one of them.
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
-- The middle of the HP bar of the box beside the icon, found on screen: a column through the bar
-- holds the bar's outline colour on its top and bottom rows. Where Start has put a double's HP
-- numbers in place of the player's bar, the bar's row in the box comes from an earlier screen.
local barOffset = {}
local function barMiddle(img, battler)
  local side = battler % 2
  local hb = S.gSprites + F.r8(S.gHealthboxSpriteIds + battler) * SP.stride
  local x = F.rs16(hb + 0x20) + (side == 1 and 28 or 45)
  local boxY = F.rs16(hb + 0x22) + F.rs16(hb + 0x26)
  for y = math.max(boxY - 16, 0), math.min(boxY + 14, 156) do
    if (img:getPixel(x, y) & 0xFFFFFF) == HP_OUTLINE and (img:getPixel(x, y + 3) & 0xFFFFFF) == HP_OUTLINE
      and (img:getPixel(x, y + 1) & 0xFFFFFF) ~= HP_OUTLINE then
      barOffset[side] = y + 1.5 - boxY
      return y + 1.5, "on screen"
    end
  end
  if barOffset[side] then return boxY + barOffset[side], "row from an earlier screen" end
  return nil, "not found"
end
-- tMonPosition (data[0]) is the icon's Pokemon's position, which is its battler in these battles.
local function iconBattler(a) return F.r16(a + 0x2E) end

-- Every icon on this screen whole and level with its box's HP bar; none when they are hidden.
local function checkIcons(tag, expected)
  F.idle(30)
  local sprites = iconSprites()
  F.check(tag .. ": " .. expected .. " type icons show", #sprites == expected, "icons=" .. #sprites)
  local img = client.screenshotImage()
  F.shot(tag)
  local found = {}
  for i, a in ipairs(sprites) do
    local p = picture(a)
    local top, left = drawnTop(img, a, p)
    local battler = iconBattler(a)
    F.check(string.format("%s: icon %d (battler %d) is whole on screen", tag, i, battler), top ~= nil,
      string.format("left=%d y=%d", left, F.rs16(a + 0x22)))
    if top then
      local bar, how = barMiddle(img, battler)
      F.check(string.format("%s: icon %d's middle is level with the HP bar's middle", tag, i),
        bar ~= nil and top + 5.5 == bar, string.format("icon middle=%.1f bar middle=%s (%s)", top + 5.5, tostring(bar), how))
    end
    found[i] = { a = a, p = p }
  end
  setIconsHidden(true)
  F.idle(3)
  local off = client.screenshotImage()
  local still = 0
  for _, s in ipairs(found) do if drawnTop(off, s.a, s.p) then still = still + 1 end end
  F.check(tag .. ": with the icons hidden, no icon is found (the control)", still == 0, "found=" .. still)
  setIconsHidden(false)
  F.idle(4)
end

F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot to the hub", false); F.finish(); return end
  F.idle(40)
  local o = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(o, (F.r16(o) & ~0x207) | (1 << 9) | 3)  -- instant text, battle scene off
  for i = 0, 7 do flag(FLAG_BADGE01 + i, true) end
  F.ensureFree()

  -- 1. A wild single at its most crowded: 12-letter names, both status badges, the foe's HP %.
  flag(FLAG_QOL_FOE_HP_PERCENT, true)
  clearParty(); createMon(SPECIES_VENUSAUR, MOVES_VENUSAUR)
  setNickname(partySlot(0, 0), "Flowerpowers"); F.w32(partySlot(0, 0) + S.Pokemon.status, STATUS_PSN)
  if F.check("single: the battle starts", startWild(SPECIES_MAGIKARP, nil, 30, { { nick = "Splashmaster", status = STATUS_PAR } })) then
    F.check("single: the foe is paralysed", (F.r32(mon(1) + BP.status1) & STATUS_PAR) ~= 0)
    if F.check("single: the move menu opens", openMoves(0)) then checkIcons("single_moves", 3) end
    k("B", 30)
    winWild("single")
  end
  flag(FLAG_QOL_FOE_HP_PERCENT, false)

  -- 2. A wild double with one-type and two-type Pokemon on both sides, through the target cursor.
  clearParty(); createMon(SPECIES_VENUSAUR, MOVES_VENUSAUR); createMon(SPECIES_ARCANINE, MOVES_ARCANINE)
  if F.check("double: the battle starts", startWild(SPECIES_PIDGEY, SPECIES_MAGIKARP, 30)) then
    if F.check("double: the left move menu opens", openMoves(0)) then
      checkIcons("double_left_moves", 6)
      pickMove(0)
      if F.check("double: the target cursor is up", targeting(0)) then
        checkIcons("double_target", 6)
        k("A", 30)
      end
    end
    if F.check("double: the right move menu opens", openMoves(2)) then checkIcons("double_right_moves", 6) end
    k("B", 30); k("B", 30)
    winWild("double")
  end

  -- 3. The same double with 12-letter names, four status badges and the HP numbers shown by Start.
  flag(FLAG_QOL_FOE_HP_PERCENT, true)
  clearParty(); createMon(SPECIES_VENUSAUR, MOVES_VENUSAUR); createMon(SPECIES_ARCANINE, MOVES_ARCANINE)
  setNickname(partySlot(0, 0), "Flowerpowers"); F.w32(partySlot(0, 0) + S.Pokemon.status, STATUS_PSN)
  setNickname(partySlot(0, 1), "Blazingcomet"); F.w32(partySlot(0, 1) + S.Pokemon.status, STATUS_BRN)
  if F.check("crowded double: the battle starts", startWild(SPECIES_PIDGEY, SPECIES_MAGIKARP, 30,
      { { nick = "Wingedbeauty", status = STATUS_PAR }, { nick = "Splashmaster", status = STATUS_PAR } })) then
    waitFor(function() return actionReady(0) end, 300)
    k("Start", 30)
    if F.check("crowded double: the left move menu opens", openMoves(0)) then
      checkIcons("crowded_left_moves", 6)
      pickMove(2)
      if F.check("crowded double: the target cursor is up", targeting(0)) then
        cursorOn(1); checkIcons("crowded_target_left_foe", 6)
        cursorOn(3); checkIcons("crowded_target_right_foe", 6)
        k("A", 30)
      end
    end
    if F.check("crowded double: the right move menu opens", openMoves(2)) then checkIcons("crowded_right_moves", 6) end
    k("B", 30); k("B", 30)
    winWild("crowded double")
  end
  flag(FLAG_QOL_FOE_HP_PERCENT, false)

  -- 4. A trainer single.
  clearParty(); createMon(SPECIES_VENUSAUR, MOVES_VENUSAUR)
  if F.check("trainer: a trainer battle starts", startTrainer()) then
    if F.check("trainer: the move menu opens", openMoves(0)) then
      local n = #iconSprites()
      F.check("trainer: the foe's and Venusaur's icons show", n >= 3 and n <= 4, "icons=" .. n)
      checkIcons("trainer_moves", n)
    end
    k("B", 30)
    forfeit("trainer")
  end
  F.check("no crash screen", not F.crashScreen())
  F.finish()
end)
