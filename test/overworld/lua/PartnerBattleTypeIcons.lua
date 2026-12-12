-- The BW type icons in the two partner battles: beside Steven at the Mossdeep Space Center (Hoenn) and
-- beside Lance in the Rocket hideout (Johto). Four health boxes under three trainers, the player choosing
-- for the left Pokemon only. Both are reached through their own party choosers: Steven's from the
-- debug menu's Steven Multi (which calls the Space Center's script), Lance's by walking onto Ariana's
-- trigger at the state the Murkrow gate leaves.
--
-- BattleTypeIconsWhole.lua (#1266) plays singles and doubles the player commands alone. Here the partner's
-- Pokemon is the box at the bottom right and its controller is the partner's, not the player's. The party
-- is a level 100 Venusaur named "Flowerpowers", poisoned and holding its Mega Stone (the Mega Ring is in the
-- Bag), with the foes' HP percentage on. By real input after the real party chooser (Steven) or the real
-- battle script (Lance): the move menu, Start lighting the Mega trigger, the target cursor on each foe and
-- on the partner. On every screen each type icon must be whole on screen and level with its box's HP bar,
-- and the same screen with the icons hidden must find none (the control). The battle is then won with
-- Swift against foes left at 1 HP and their benches fainted, and control must return on the field.
--
-- Cases: PartnerBattleTypeIcons (Steven, this file) and PartnerBattleTypeIconsLance (its own file).
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
-- PartnerBattleTypeIconsLance.lua sets PW_PBTI_CASE, so either case also runs under another case name.
local CASE = PW_PBTI_CASE or os.getenv("PW_CASE_NAME") or "PartnerBattleTypeIcons"
local F = require("lib").new(S, CASE)

local HUB_GROUP = 100
local BP, SP = S.BattlePokemon, S.Sprite
local BP_TYPES = BP.pp - 3                          -- types[3] (one byte each) sit just before pp[4]
local SPECIES_VENUSAUR, SPECIES_SNORLAX, SPECIES_CHANSEY = 3, 143, 113
local MOVES_VENUSAUR = { 202, 188, 137, 235 }       -- Giga Drain, Sludge Bomb, Glare, Synthesis
local MOVES_BULKY = { 150, 33, 45, 39 }             -- Splash, Tackle, Growl, Tail Whip
local MOVE_SWIFT = 129
local ITEM_VENUSAURITE, ITEM_MEGA_RING = 292, 703
local STATUS_PSN = 1 << 3
local FLAG_QOL_FOE_HP_PERCENT = 0x2F
local FLAG_BADGE01 = 0x94F                          -- Hoenn
local FLAG_JOHTO_BADGE_1 = 0x6000 + 0x3F8           -- FLAG_JOHTO_BASE + FLAG_JOHTO_BADGE_OFFSET (SaveBlock3)
local BATTLE_TYPE_INGAME_PARTNER = 0x400000
local CONTEXT_RUNNING = 0
local TYPE_ICON_TAG, TYPE_ICON_TAG_2 = 0x2720, 0x2721
local OBJ_VRAM, OBJ_PAL = 0x06010000, 0x05000200
local HP_OUTLINE = 0x524A5A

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
local function setFlag(n)
  local a = F.sb1() + S.SaveBlock1.flags + n // 8
  F.w8(a, F.r8(a) | (1 << (n % 8)))
end
local function partySlot(side, i) return S.gParties + (side * 6 + i) * S.Pokemon.size end
local function clearParty()
  for off = 0, 6 * S.Pokemon.size - 4, 4 do F.w32(S.gParties + off, 0) end
  F.w8(S.gPartiesCount, 0)
end
local function createMon(species, level, item, moves)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = 6
  le16(b, species); le16(b, level)
  le32(b, 1 | (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
  le16(b, item)
  for i = 1, 4 do le16(b, moves[i]) end
  b[#b + 1] = 0x02
  runScript(b)
end
local function addItem(id) local b = { 0x44 }; le16(b, id); le16(b, 1); b[#b + 1] = 0x02; runScript(b) end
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
local function moveMenu() return inBattle() and ctrl(0) == (S.HandleInputChooseMove & ~1) end
local function targeting() return ctrl(0) == (S.HandleInputChooseTarget & ~1) end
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
local barOffset = {}
local function barMiddle(img, battler)
  local hb = S.gSprites + F.r8(S.gHealthboxSpriteIds + battler) * SP.stride
  local x = F.rs16(hb + 0x20) + (battler % 2 == 1 and 28 or 45)
  local boxY = F.rs16(hb + 0x22) + F.rs16(hb + 0x26)
  for y = math.max(boxY - 16, 0), math.min(boxY + 14, 156) do
    if (img:getPixel(x, y) & 0xFFFFFF) == HP_OUTLINE and (img:getPixel(x, y + 3) & 0xFFFFFF) == HP_OUTLINE
      and (img:getPixel(x, y + 1) & 0xFFFFFF) ~= HP_OUTLINE then
      barOffset[battler] = y + 1.5 - boxY
      return y + 1.5, "on screen"
    end
  end
  if barOffset[battler] then return boxY + barOffset[battler], "row from an earlier screen" end
  return nil, "not found"
end

-- One or two icons per Pokemon on the field (two unless both its types are one), each on its own box.
local function expectedIcons()
  local n, per = 0, {}
  for b = 0, F.r8(S.gBattlersCount) - 1 do
    if F.r16(mon(b) + BP.hp) > 0 then
      local t1, t2 = F.r8(mon(b) + BP_TYPES), F.r8(mon(b) + BP_TYPES + 1)
      per[b] = (t1 == t2) and 1 or 2
      n = n + per[b]
    end
  end
  return n, per
end
local function checkIcons(tag)
  F.idle(30)
  local sprites = iconSprites()
  local want, per = expectedIcons()
  F.check(string.format("%s: %d type icons show", tag, want), #sprites == want, "icons=" .. #sprites)
  local img = client.screenshotImage()
  F.shot(tag)
  local found, got = {}, {}
  for i, a in ipairs(sprites) do
    local p = picture(a)
    local top, left = drawnTop(img, a, p)
    local battler = F.r16(a + 0x2E)
    got[battler] = (got[battler] or 0) + 1
    F.check(string.format("%s: icon %d (battler %d) is whole on screen", tag, i, battler), top ~= nil,
      string.format("left=%d y=%d", left, F.rs16(a + 0x22)))
    if top then
      local bar, how = barMiddle(img, battler)
      F.check(string.format("%s: icon %d's middle is level with the HP bar's middle", tag, i),
        bar ~= nil and top + 5.5 == bar, string.format("icon middle=%.1f bar middle=%s (%s)", top + 5.5, tostring(bar), how))
    end
    found[i] = { a = a, p = p }
  end
  for b, n in pairs(per) do
    F.check(string.format("%s: battler %d's box carries its %d icon(s)", tag, b, n), got[b] == n, "found=" .. tostring(got[b]))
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

local function openMoves(tag)
  if not F.check(tag .. ": the action menu is up", waitFor(function() return actionReady(0) end, 3000)) then return false end
  for _ = 1, 3 do if F.r8(S.gActionSelectionCursor) == 0 then break end; k("Up", 10); k("Left", 10) end
  k("A", 6)
  return F.check(tag .. ": FIGHT opens the move menu", waitFor(moveMenu, 300))
end
local function cursorOn(want)
  for _, d in ipairs({ "Left", "Right", "Up", "Down", "Left", "Right", "Up", "Down" }) do
    if F.r8(S.gMultiUsePlayerCursor) == want then F.idle(20); return true end
    k(d, 14)
  end
  return F.r8(S.gMultiUsePlayerCursor) == want
end

local function partyFor(tag)
  setFlag(FLAG_QOL_FOE_HP_PERCENT)
  clearParty()
  createMon(SPECIES_VENUSAUR, 100, ITEM_VENUSAURITE, MOVES_VENUSAUR)
  setNickname(partySlot(0, 0), "Flowerpowers"); F.w32(partySlot(0, 0) + S.Pokemon.status, STATUS_PSN)
  createMon(SPECIES_SNORLAX, 100, 0, MOVES_BULKY)
  createMon(SPECIES_CHANSEY, 100, 0, MOVES_BULKY)
  addItem(ITEM_MEGA_RING)
end

local function waitBattle(tag)
  for i = 1, 8000 do
    if inBattle() and F.r8(S.gBattlersCount) >= 4 and actionReady(0) then F.idle(30); return true end
    if F.reportCrash(tag) then return false end
    if i % 20 == 0 then F.press("A", 2) end
    F.idle(1)
  end
  return false
end

local function startSteven()
  F.dbg(); F.sel(0); F.sel(11)                        -- Utilities, Steven Multi: the Space Center's own chooser
  if not F.check("steven: the half-party screen opens", waitFor(function() return F.cb2() == (S.CB2_UpdatePartyMenu & ~1) end, 600)) then return false end
  F.idle(40)
  for slot = 1, 3 do
    F.press("A", 2); F.idle(30); F.press("A", 2); F.idle(40)
    if slot < 3 then F.press("Down", 2); F.idle(20) end
  end
  F.press("Start", 2)
  return waitBattle("steven start")
end
-- Johto flags live in SaveBlock3; Johto vars in its region bank.
local function johtoFlag(id)
  local a = F.sb3() + S.SaveBlock3.johtoFlags + (id - 0x6000) // 8
  F.w8(a, F.r8(a) | (1 << ((id - 0x6000) % 8)))
end
local VAR_MAHOGANY_TOWN_STATE = 0xA080 + 0x11
local HIDE_FLAGS_HQ = { 0x6000 + 0x175, 0x6000 + 0x176, 0x6000 + 0x177, 0x6000 + 0x178 } -- Ariana and Grunt, gate, Lance, Murkrow gate
-- Rocket HQ B2F as the Murkrow gate scene leaves it (as in LanceMultiOutcome.lua), a walk onto Ariana's
-- trigger, her and Lance's lines, and the first three Pokemon picked on the real half-party screen.
local function startLance()
  for i = 0, 7 do johtoFlag(FLAG_JOHTO_BADGE_1 + i) end
  F.w16(F.sb3() + S.SaveBlock3.regionVars + (VAR_MAHOGANY_TOWN_STATE - 0xA000) * 2, 12)
  for _, id in ipairs(HIDE_FLAGS_HQ) do johtoFlag(id) end
  if not F.check("warp to the Rocket hideout B2F", F.warpTo(0,9,2,0,1,4,0,0,0,92,14,"rocket_hq")) then return false end
  if not F.check("lance: walk onto Ariana's trigger", F.route({ { 3, 25 }, { 10, 25 }, { 10, 23 }, { 14, 23 }, { 14, 18 } }, "hq_walk")) then return false end
  local menu = false
  for _ = 1, 400 do
    if F.cb2() == S.CB2_UpdatePartyMenu then menu = true; break end
    F.press("A", 2); F.idle(20)
  end
  if not F.check("lance: the half-party screen opens", menu) then return false end
  F.idle(60)
  for slot = 1, 3 do
    F.press("A", 2); F.idle(30); F.press("A", 2); F.idle(40)
    if slot < 3 then F.press("Down", 2); F.idle(20) end
  end
  F.press("Start", 2)
  return waitBattle("lance start")
end

-- Swift hits both foes; their benches are fainted and the two on the field left at 1 HP.
local function win(tag)
  for i = 0, 5 do F.w16(partySlot(1, i) + S.Pokemon.hp, 0) end
  for _, f in ipairs({ 1, 3 }) do if F.r16(mon(f) + BP.hp) > 0 then F.w16(mon(f) + BP.hp, 1) end end
  F.w16(mon(0) + BP.moves, MOVE_SWIFT); F.w8(mon(0) + BP.pp, 20)
  if openMoves(tag .. " win") then
    k("Up", 8); k("Left", 8); k("A", 24)
    if targeting() then k("A", 20) end
  end
  local held = 0
  for i = 1, 9000 do
    held = hasControl() and held + 1 or 0
    if held >= 90 then break end
    if F.reportCrash(tag .. " end") then break end
    if i % 30 == 0 then F.press(inBattle() and "A" or "B", 2) end
    F.idle(1)
  end
  F.check(tag .. ": the battle is won", F.outcome() == 1, "outcome=" .. F.outcome())
  F.check(tag .. ": control returns on the field", hasControl())
  F.shot(tag .. "_field")
end

F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot to the hub", false); F.finish(); return end
  F.idle(40)
  local o = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(o, (F.r16(o) & ~0x207) | (1 << 9) | 3)  -- instant text, battle scene off
  for i = 0, 7 do setFlag(FLAG_BADGE01 + i) end
  F.ensureFree()
  local tag = CASE == "PartnerBattleTypeIconsLance" and "lance" or "steven"
  partyFor(tag)
  local started = (tag == "lance") and startLance() or startSteven()
  if F.check(tag .. ": the partner battle starts", started,
      string.format("flags=%08X battlers=%d", F.battleFlags(), F.r8(S.gBattlersCount))) then
    F.check(tag .. ": it is a partner battle against two trainers",
      (F.battleFlags() & BATTLE_TYPE_INGAME_PARTNER) ~= 0 and (F.battleFlags() & 0x8000) ~= 0, string.format("flags=%08X", F.battleFlags()))
    F.check(tag .. ": the action menu shows no type icon", #iconSprites() == 0, "icons=" .. #iconSprites())
    if openMoves(tag) then
      checkIcons(tag .. "_moves")
      k("Start", 30)
      checkIcons(tag .. "_moves_mega_lit")
      k("A", 30)                                      -- Giga Drain: one target
      if F.check(tag .. ": the target cursor is up", targeting()) then
        for _, t in ipairs({ 1, 3, 2 }) do
          if F.check(string.format("%s: the cursor reaches battler %d", tag, t), cursorOn(t)) then
            checkIcons(string.format("%s_target_%d", tag, t))
          end
        end
        k("B", 30)
      end
      k("B", 30)
      F.check(tag .. ": B returns to the action menu", waitFor(function() return actionReady(0) end, 120))
      F.check(tag .. ": the action menu shows no type icon", #iconSprites() == 0, "icons=" .. #iconSprites())
    end
    win(tag)
  end
  F.check("no crash screen", not F.crashScreen())
  F.finish()
end)
