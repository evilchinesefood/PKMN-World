-- BagInfoViewMenuReturn.lua -- stress pass 21, lane bagmart3, issues #1212 and the sort prompt in the
-- Select info views (the owner chose "hide the info, then restore").
--
-- The TM pocket has four box views (Select cycles: description, battle info, contest text, contest
-- info) and the Berries pocket three (description, flavors, berry text). Every Bag menu that opens over
-- the list must leave the player in the view they were in:
--   * while the sort menu (Start) is open, its prompt replaces the info: the box looks exactly as it
--     does with the sort menu open in the plain description view (and the same for the toss prompts);
--   * while the item menu (A) is open, no box sprite (move type, category, flavor mark) draws over the
--     menu's window;
--   * after B, the Cancel entry, or finishing the action (a sort, a toss, closing the party column),
--     the box looks exactly as it did before the menu opened, BG0 holds no window over it, and the
--     next Select shows the next view, exactly as it looked before.
-- "Looks" is read from VRAM and OAM: BG1's cells over the box (tile pixels and palette) and every
-- displayed sprite over it (place, size, priority, pixels and colours). The plain pockets (Items, Poke
-- Balls, Key Items) run the same menus in their only view.
-- Setup: the game's own debug fills for every pocket, a sort by name in the plain pockets so a later
-- sort keeps the first row, and a party of two for Give and Use. The Bag, the views, the menus and every answer
-- are real input.
-- Cases: BagInfoViewMenuReturn (field, every pocket, default) and BagInfoViewMenuReturnBattle (the
-- battle Bag's TM and Berries views with the sort menu, the item menu and a berry's Use; its own file,
-- BagInfoViewMenuReturnBattle.lua, runs this driver). The runner's case name picks the case.

local S = require("symbols")
local CASE = os.getenv("PW_CASE_NAME") or BAG_INFO_CASE or "BagInfoViewMenuReturn"
local F = require("lib").new(S, CASE)

local HUB = 100
local USM_ICO_BAG = 2
local CONTEXT_RUNNING = 0
local VRAM, OAM, OBJ_PAL = 0x06000000, 0x07000000, 0x05000200
local POCKETS = { [0] = "Items", "Poke Balls", "TMs", "Berries", "Key Items" }
local P_ITEMS, P_BALLS, P_TMS, P_BERRIES, P_KEY = 0, 1, 2, 3, 4
local VIEWS = { [P_TMS] = 4, [P_BERRIES] = 3 }
local BOX_L, BOX_R, BOX_T, BOX_B = 11, 29, 16, 19          -- BG1 cells of the description box
local ACTION_BAG = 1

-- ---------------------------------------------------------------- the screen
local function bgcnt(bg) return F.r16(0x04000008 + bg * 2) end
local function mapEntry(bg, x, y) return F.r16(VRAM + ((bgcnt(bg) >> 8) & 31) * 0x800 + 2 * (y * 32 + x)) end
local function tileAddr(bg, tile) return VRAM + ((bgcnt(bg) >> 2) & 3) * 0x4000 + tile * 32 end
local function blankCell(bg, x, y)
  local a = tileAddr(bg, mapEntry(bg, x, y) & 0x3FF)
  for off = 0, 28, 4 do if F.r32(a + off) ~= 0 then return false end end
  return true
end

local DIMS = { [0] = { { 8, 8 }, { 16, 16 }, { 32, 32 }, { 64, 64 } },
               [1] = { { 16, 8 }, { 32, 8 }, { 32, 16 }, { 64, 32 } },
               [2] = { { 8, 16 }, { 8, 32 }, { 16, 32 }, { 32, 64 } } }
-- Displayed sprites whose box meets the pixel rectangle [x0,x1) x [y0,y1).
local function sprites(x0, y0, x1, y1)
  local out = {}
  for i = 0, 127 do
    local a0, a1, a2 = F.r16(OAM + i * 8), F.r16(OAM + i * 8 + 2), F.r16(OAM + i * 8 + 4)
    local affine, hide = (a0 >> 8) & 1, (a0 >> 9) & 1
    local shape = a0 >> 14
    if not (affine == 0 and hide == 1) and shape < 3 then
      local d = DIMS[shape][(a1 >> 14) + 1]
      local w, h = d[1], d[2]
      local x, y = a1 & 0x1FF, a0 & 0xFF
      if x >= 256 then x = x - 512 end
      if y >= 160 then y = y - 256 end
      if x < x1 and x + w > x0 and y < y1 and y + h > y0 then
        out[#out + 1] = { x = x, y = y, w = w, h = h, tile = a2 & 0x3FF, prio = (a2 >> 10) & 3, pal = a2 >> 12 }
      end
    end
  end
  return out
end

-- What the box shows: BG1's cells over it and the sprites over it.
local function boxSig()
  local parts = {}
  for y = BOX_T, BOX_B do
    for x = BOX_L, BOX_R do
      local e = mapEntry(1, x, y)
      local a = tileAddr(1, e & 0x3FF)
      local cell = { string.format("%x", e >> 10) }
      for off = 0, 28, 4 do cell[#cell + 1] = string.format("%x", F.r32(a + off)) end
      parts[#parts + 1] = table.concat(cell, ".")
    end
  end
  local spr = {}
  for _, s in ipairs(sprites(64, 120, 240, 160)) do
    local px = {}
    for t = 0, (s.w // 8) * (s.h // 8) - 1 do
      for off = 0, 28, 4 do px[#px + 1] = string.format("%x", F.r32(VRAM + 0x10000 + (s.tile + t) * 32 + off)) end
    end
    for c = 0, 15 do px[#px + 1] = string.format("%x", F.r16(OBJ_PAL + s.pal * 32 + c * 2)) end
    spr[#spr + 1] = string.format("%d,%d,%dx%d,p%d:", s.x, s.y, s.w, s.h, s.prio) .. table.concat(px, ".")
  end
  table.sort(spr)
  return { cells = parts, spr = spr }
end
local function sameSig(a, b)
  local cells = 0
  for i = 1, #a.cells do if a.cells[i] ~= b.cells[i] then cells = cells + 1 end end
  local sa, sb = table.concat(a.spr, "|"), table.concat(b.spr, "|")
  return cells == 0 and sa == sb, string.format("%d cells differ, sprites %d vs %d%s", cells, #a.spr, #b.spr,
    sa == sb and "" or " (sprites differ)")
end
local function boxClearOnBg0()
  for y = BOX_T - 1, BOX_B do for x = BOX_L - 1, BOX_R do if not blankCell(0, x, y) then return false, x .. "," .. y end end end
  return true, ""
end

-- Sprites over the box that draw above a window on BG0 (a menu, a message, a yes/no box): BG0 holds
-- every window that opens over the Bag, so a box sprite must sit under it.
-- A window is on screen when BG0's map shows its tiles in its cells.
local function onScreen(l, t, w, h, base)
  for y = t, t + h - 1 do
    for x = l, l + w - 1 do
      local tile = mapEntry(0, x, y) & 0x3FF
      if tile >= base and tile < base + w * h then return true end
    end
  end
  return false
end
local function spritesOverWindows()
  local bg0 = bgcnt(0) & 3
  local over = {}
  for i = 0, 31 do
    local b = S.gWindows + i * S.Window.stride
    local l, t = F.r8(b + S.Window.tilemapLeft), F.r8(b + S.Window.tilemapTop)
    local w, h = F.r8(b + S.Window.width), F.r8(b + S.Window.height)
    if F.r8(b + S.Window.bg) == 0 and F.r32(b + S.Window.tileData) ~= 0 and onScreen(l, t, w, h, F.r16(b + S.Window.baseBlock)) then
      for _, s in ipairs(sprites((l - 1) * 8, (t - 1) * 8, (l + w + 1) * 8, (t + h + 1) * 8)) do
        if s.prio <= bg0 then over[#over + 1] = string.format("%dx%d at %d,%d over window %d", s.w, s.h, s.x, s.y, i) end
      end
    end
  end
  return over
end
local function noSpriteOverWindows(tag)
  local over = spritesOverWindows()
  F.check(tag .. ": no box sprite draws over a window", #over == 0, table.concat(over, ", "))
end

-- ---------------------------------------------------------------- driving
local function inBag() return F.cb2() == (S.CB2_BagMenuRun & ~1) end
local function inBattle() return F.cb2() == (S.BattleMainCB2 & ~1) end
local function freeOnField()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_RUNNING
end
local function drainField(tries)
  for i = 1, tries or 40 do
    F.press("B", 3); F.idle(20)
    if i % 5 == 0 and freeOnField() then return true end
  end
  return freeOnField()
end
local function debugAction(path, tag)
  F.dbg(); F.idle(60)
  for i, rows in ipairs(path) do
    for _ = 1, rows do F.press("Down", 3); F.idle(16) end
    F.press("A", 3); F.idle(i == #path and 240 or 60)
  end
  return F.check("setup: " .. tag, drainField(20))
end
local function onList() return F.taskLive(S.Task_BagMenu_HandleInput) end
local function onMenu() return F.taskLive(S.Task_ItemContext_MultipleRows) or F.taskLive(S.Task_ItemContext_SingleRow) end
local function waitFor(pred, n) for _ = 1, n or 300 do if pred() then F.idle(16); return true end; F.idle(2) end; return false end
local function k(btn, n, gap) for _ = 1, (n or 1) do F.press(btn, 2); F.idle(gap or 18) end end
local function pocket() return F.r8(S.gBagPosition + 5) end
local function key() return F.r32(F.sb2() + S.SaveBlock2.encryptionKey) & 0xFFFF end
local function slotQty(p, s) return F.r16(F.r32(S.gBagPockets + p * S.BagPocket.stride) + s * 4 + 2) ~ key() end
-- The list entry under the cursor: the pocket's scroll plus the cursor's row on screen.
local POS_CURSOR, POS_SCROLL = 8, 18      -- struct BagPosition: cursorPosition[5], then scrollPosition[5]
local function hovered(p) return F.r16(S.gBagPosition + POS_CURSOR + 2 * p) + F.r16(S.gBagPosition + POS_SCROLL + 2 * p) end

local function openFieldBag()
  for _ = 1, 60 do if freeOnField() then break end; F.idle(5) end
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_BAG) then return false end
  F.press("A", 2)
  for _ = 1, 200 do if inBag() then break end; F.idle(2) end
  return inBag() and waitFor(onList)
end
local function closeBag()
  for _ = 1, 30 do
    if not inBag() and freeOnField() then return true end
    F.press("B", 2); F.idle(30)
  end
  return freeOnField()
end
local function toPocket(p)
  for _ = 1, 6 do
    if pocket() == p then break end
    local before = pocket()
    k("Right", 1, 10)
    for _ = 1, 80 do if pocket() ~= before and onList() then break end; F.idle(3) end
    waitFor(onList)
  end
  F.idle(30)
  return pocket() == p
end
local function select(n) for _ = 1, n do k("Select", 1, 30) end; F.idle(20) end
-- The last entry of the open menu (its Cancel), by the grid's own shape.
-- A 2x2 grid with a blank cell is crossed round it: Right then Down, else Down then Right.
local function toLastEntry()
  local last = F.r8(S.sMenu + S.Menu.maxCursorPos)
  if last == 1 then k("Down", 1, 20) elseif last == 3 then
    k("Right", 1, 20); k("Down", 1, 20)
    if F.mcur() ~= last then k("Down", 1, 20); k("Right", 1, 20) end
  end
  return F.mcur() == last
end
local function backToList()
  for _ = 1, 40 do if onList() and not onMenu() then F.idle(30); return true end; k("A", 1, 30) end
  return false
end

-- ---------------------------------------------------------------- one pocket
local function references(tag, p, n)
  local ref = {}
  for v = 0, n - 1 do
    ref[v] = boxSig()
    F.shot(tag .. "_view" .. v)
    if n > 1 then select(1) end
  end
  if n > 1 then
    local ok, d = sameSig(boxSig(), ref[0])
    F.check(tag .. ": Select comes round to the description", ok, d)
  end
  k("Start", 1, 4)
  if F.check(tag .. ": Start opens the sort menu (reference)", waitFor(onMenu)) then
    F.idle(20)
    ref.prompt = boxSig()
    F.shot(tag .. "_prompt")
    k("B", 1, 4)
    waitFor(onList)
  end
  return ref
end

local function yesNoUp() return F.taskLive(S.Task_CallYesOrNoCallback) end
local function untilYesNo()
  for i = 1, 600 do if yesNoUp() then F.idle(20); return true end; if i % 40 == 0 then F.press("A", 2) else F.idle(1) end end
  return false
end

-- A prompt the Bag prints in the box (toss amount, toss question) replaces the info too: the box must
-- look as it does at the same prompt in the description view (recorded there, view 0 runs first).
local function promptReplacesInfo(tag, ctx, key)
  if ctx.v == 0 then ctx.ref[key] = boxSig(); return end
  if not ctx.ref[key] then return end
  local ok, d = sameSig(boxSig(), ctx.ref[key])
  F.check(tag .. ": the prompt replaces the info", ok, d)
end

-- Close kinds: how the open menu is left.
local CLOSE = {}
CLOSE.B = function() k("B", 1, 4); return true end
CLOSE.Cancel = function(tag) return F.check(tag .. ": the cursor is on the last entry", toLastEntry()) and (k("A", 1, 4) or true) end
-- A real sort that keeps the first row: by Index in TMs and Berries (any list refresh puts those two
-- pockets back in index order), by Name in the others (sorted by name at setup).
CLOSE.sort = function(tag, p)
  F.check(tag .. ": the cursor starts on Name", F.mcur() == 0, "cursor=" .. F.mcur())
  if VIEWS[p] then k("Down", 1, 20); F.check(tag .. ": the cursor is on Index", F.mcur() == 2, "cursor=" .. F.mcur()) end
  k("A", 1, 90)
  noSpriteOverWindows(tag .. " (sorted message)")
  return backToList()
end
CLOSE.tossB = function(tag, p, ctx)      -- Toss (row 2), then B on the amount
  k("Down", 1, 20); k("A", 1, 40)
  F.shot(tag .. "_amount")
  promptReplacesInfo(tag .. " (toss amount)", ctx, "tossAmount")
  k("B", 1, 4); return true
end
CLOSE.tossNo = function(tag, p, ctx)
  k("Down", 1, 20); k("A", 1, 40); k("A", 1, 4)
  if not F.check(tag .. ": the toss question comes up", untilYesNo()) then return false end
  F.shot(tag .. "_confirm")
  promptReplacesInfo(tag .. " (toss question)", ctx, "tossAsk")
  noSpriteOverWindows(tag .. " (toss question)")
  k("B", 1, 4); return true
end
CLOSE.tossYes = function(tag, p)
  local slot = hovered(p)
  local q0 = slotQty(p, slot)
  k("Down", 1, 20); k("A", 1, 40); k("A", 1, 4)
  if not F.check(tag .. ": the toss question comes up", untilYesNo()) then return false end
  k("A", 1, 60)
  F.shot(tag .. "_tossed")
  local back = backToList()
  F.check(tag .. ": one is thrown away", slotQty(p, slot) == q0 - 1, q0 .. " -> " .. slotQty(p, slot))
  return back
end
CLOSE.useNo = function(tag)               -- TMs: Use, its messages, then No to "Teach it?"
  k("A", 1, 4)
  if not F.check(tag .. ": the teach question comes up", untilYesNo()) then return false end
  F.shot(tag .. "_teach")
  noSpriteOverWindows(tag .. " (teach question)")
  k("B", 1, 4); return true
end
CLOSE.giveB = function(tag)               -- Give (entry 1): the party column, then B
  k("Right", 1, 20); k("A", 1, 60)
  F.shot(tag .. "_party")
  k("B", 1, 4); return true
end
CLOSE.useB = function(tag)                -- battle Berries: Use (entry 0), the party column, then B
  k("A", 1, 60)
  F.shot(tag .. "_party")
  k("B", 1, 4); return true
end
CLOSE.register = function(tag)            -- Key Items: Register (entry 1) registers it and closes the menu
  k("Right", 1, 20); k("A", 1, 40)
  return true
end

local function scenario(tag, p, n, ref, v, menu, close)
  tag = string.format("%s view %d %s %s", POCKETS[p], v, menu, close)
  if v > 0 then select(v) end
  local ok, d = sameSig(boxSig(), ref[v])
  F.check(tag .. ": the view shows before the menu", ok, d)
  k(menu == "sort" and "Start" or "A", 1, 4)
  if not F.check(tag .. ": the menu opens", waitFor(onMenu)) then F.shot(tag .. "_nomenu"); return end
  F.idle(20)
  if menu == "sort" then
    ok, d = sameSig(boxSig(), ref.prompt)
    F.check(tag .. ": the prompt replaces the info", ok, d)
  end
  noSpriteOverWindows(tag)
  F.shot(tag .. "_open")
  if not CLOSE[close](tag, p, { ref = ref, v = v }) then F.check(tag .. ": the action finishes", false) end
  F.check(tag .. ": the list comes back", waitFor(function() return onList() and not onMenu() end, 600))
  F.idle(30)
  local clear, at = boxClearOnBg0()
  F.check(tag .. ": no window is left over the box", clear, at)
  ok, d = sameSig(boxSig(), ref[v])
  F.check(tag .. ": the view is redrawn", ok, d)
  F.shot(tag .. "_after")
  if n > 1 then
    select(1)
    ok, d = sameSig(boxSig(), ref[(v + 1) % n])
    F.check(tag .. ": Select goes on to the next view", ok, d)
    select((n - (v + 1) % n) % n)
  end
  ok, d = sameSig(boxSig(), ref[0])
  F.check(tag .. ": back on the description", ok, d)
end

-- Aspear Berry (fifth in index order) is sour, so its flavor mark sits where the item menu opens.
local function toAspear()
  k("Down", 4, 24); waitFor(onList)
  F.check("Berries: the cursor is on the fifth entry", hovered(P_BERRIES) == 4, "entry " .. hovered(P_BERRIES))
end

local function sortByName(tag)
  k("Start", 1, 4)
  if F.check(tag .. ": sort menu for the setup sort", waitFor(onMenu)) then
    F.idle(20); k("A", 1, 90)
    F.check(tag .. ": setup sort by name", backToList())
  end
end

-- ---------------------------------------------------------------- setup
local SCRIPT_BUF = S.gStringVar4 + 960
local function runScript(bytes)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
  F.idle(20)
end
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end
local function createMon(species, level, moves)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = 6
  le16(b, species); le16(b, level)
  le32(b, (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
  for i = 1, 4 do le16(b, moves[i] or 0) end
  b[#b + 1] = 0x02
  runScript(b)
end
local function setup()
  if not F.boot(HUB) then F.check("boot", false); return false end
  F.idle(40)
  createMon(25, 50, { 84 })      -- Pikachu, Thunder Shock
  createMon(129, 20, { 150 })    -- Magikarp, Splash
  F.check("setup: a party of two", F.r8(S.gPartiesCount) >= 2, tostring(F.r8(S.gPartiesCount)))
  drainField(10)
  debugAction({ 1, 1, 3 }, "fill Items")
  debugAction({ 1, 1, 4 }, "fill Poke Balls")
  debugAction({ 1, 1, 5 }, "fill TMs and HMs")
  debugAction({ 1, 1, 6 }, "fill Berries")
  debugAction({ 1, 1, 7 }, "fill Key Items")
  return true
end

-- ---------------------------------------------------------------- cases
local function fieldCase()
  if not F.check("the Bag opens", openFieldBag()) then return end
  for _, p in ipairs({ P_TMS, P_BERRIES, P_ITEMS, P_BALLS, P_KEY }) do
    if F.check(POCKETS[p] .. ": the pocket opens", toPocket(p)) then
      if not VIEWS[p] then sortByName(POCKETS[p]) end
      if p == P_BERRIES then toAspear() end
      local n = VIEWS[p] or 1
      local ref = references(POCKETS[p], p, n)
      for v = 0, n - 1 do
        scenario(nil, p, n, ref, v, "sort", "B")
        scenario(nil, p, n, ref, v, "sort", "Cancel")
        scenario(nil, p, n, ref, v, "sort", "sort")
        scenario(nil, p, n, ref, v, "item", "B")
        scenario(nil, p, n, ref, v, "item", "Cancel")
        if p == P_TMS then scenario(nil, p, n, ref, v, "item", "useNo") end
        if p == P_BERRIES or p == P_ITEMS or p == P_BALLS then
          if p ~= P_BALLS then scenario(nil, p, n, ref, v, "item", "giveB") end
          scenario(nil, p, n, ref, v, "item", "tossB")
          scenario(nil, p, n, ref, v, "item", "tossNo")
          scenario(nil, p, n, ref, v, "item", "tossYes")
        end
        if p == P_KEY then scenario(nil, p, n, ref, v, "item", "register") end
      end
    end
  end
  F.check("the Bag closes", closeBag())
end

local function battleCase()
  local b = { 0xB6 }
  le16(b, 129); b[#b + 1] = 5; le16(b, 0); le16(b, 0); b[#b + 1] = 0; le16(b, 0)
  b[#b + 1] = 0xB7; b[#b + 1] = 0x02
  runScript(b)
  local up = false
  for _ = 1, 900 do if inBattle() and F.battlers() >= 2 then up = true; break end; F.idle(2) end
  if not F.check("battle: a wild battle starts", up) then return end
  local ready = false
  for i = 1, 2400 do
    local fn = F.r32(S.gBattlerControllerFuncs) & ~1
    for _, a in ipairs(S.ActionInputFunctions) do if fn == (a & ~1) then ready = true end end
    if ready then break end
    if i % 12 == 0 then F.press("A", 2) else F.idle(1) end
  end
  if not F.check("battle: the action menu is up", ready) then return end
  F.idle(20)
  for _ = 1, 4 do if F.r8(S.gActionSelectionCursor) == ACTION_BAG then break end; k("Right", 1, 12) end
  k("A", 1, 4)
  if not F.check("battle: the Bag opens", waitFor(function() return inBag() and onList() end, 900)) then return end
  F.idle(40)
  for _, p in ipairs({ P_TMS, P_BERRIES }) do
    if F.check("battle " .. POCKETS[p] .. ": the pocket opens", toPocket(p)) then
      if p == P_BERRIES then toAspear() end
      local n = VIEWS[p]
      local ref = references("battle " .. POCKETS[p], p, n)
      for v = 0, n - 1 do
        scenario(nil, p, n, ref, v, "sort", "B")
        scenario(nil, p, n, ref, v, "sort", "Cancel")
        scenario(nil, p, n, ref, v, "sort", "sort")
        scenario(nil, p, n, ref, v, "item", "B")
        scenario(nil, p, n, ref, v, "item", "Cancel")
        if p == P_BERRIES then scenario(nil, p, n, ref, v, "item", "useB") end
      end
    end
  end
  k("B", 1, 60)
  F.check("battle: B leaves the Bag for the battle", waitFor(inBattle, 600))
end

F.run(function()
  if setup() then
    if CASE == "BagInfoViewMenuReturnBattle" then battleCase() else fieldCase() end
  end
  F.check("no crash screen", not F.reportCrash("end"))
  F.L("  frames: " .. emu.framecount())
  F.finish()
end)
