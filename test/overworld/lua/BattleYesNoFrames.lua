-- The battle Yes/No box at every place it opens, played with real input.
--
-- 5fac7e7f4d rebuilt the box as a framed window: B_WIN_YESNO on BG0 at tile 0x3C9 with its text in
-- palette 14, the selected Options frame at BG0 0x3C0 in palette 15 (BattleShowYesNoMenu /
-- BattleSetYesNoCursor / BattleHideYesNoMenu in src/battle_script_commands.c). Each scenario reaches
-- a prompt through the game's own flow (a real Tackle KO that earns the EXP, a real throw, the real
-- summary screen) and, every time the box is on screen, reads it straight out of VRAM:
--   * the 6x6 tilemap block: frame tiles 0x3C0..0x3C8 in palette 15, window tiles 0x3C9.. in 14;
--   * the frame tiles and palette 15 against the selected frame's art, palette 14 against the
--     message box palette the window is drawn for;
--   * the window pixels: only white, dark grey and light grey (no transparent holes, no stray
--     colour), both answers inked, and exactly one cursor, on the row the game's state says;
--   * no other BG0 cell using 0x3C0..0x3D8 and no BG1/BG2 cell using 0x1C0..0x1D8 (the same VRAM
--     through char block 1) while the box is up;
--   * B_WIN_MSG still holding only its own colours (a printer resumed after the box draws in the
--     box's colours, see LevelUpSummary.lua).
-- When the box closes the block must be blank again. Up and Down are mashed on the box (seeded),
-- including on the first frame it is seen, and A+B chords answer some prompts.
--
-- Knobs: PW_YN_FRAME=<0..19> Options frame type, PW_YN_SEED=<n> mash seed, PW_YN_ONLY=<text>.
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "BattleYesNoFrames")

local VRAM, PLTT = 0x06000000, 0x05000000
local FRAME_TILE, FRAME_PAL, TEXT_PAL = 0x3C0, 15, 14
local frameType = tonumber(os.getenv("PW_YN_FRAME") or "0")
local seed = tonumber(os.getenv("PW_YN_SEED") or "1")
local only = os.getenv("PW_YN_ONLY")
local TRACE = os.getenv("PW_YN_TRACE")
-- PW_YN_TAMPER=1 is the suite's own control: before the first look at each box it plants a stray
-- BG0 cell on a box tile, a wrong frame colour and a foreign colour in B_WIN_MSG, and every
-- inspection must then fail.
local TAMPER = os.getenv("PW_YN_TAMPER") == "1"
local rng = seed
local function rand(n) rng = (rng * 1103515245 + 12345) & 0x7FFFFFFF; return (rng >> 16) % n end

local SPECIES_BULBASAUR, SPECIES_IVYSAUR, SPECIES_PIDGEY, SPECIES_CHANSEY = 1, 2, 16, 113
local MOVE_TACKLE, MOVE_GROWL, MOVE_VINE_WHIP, MOVE_GROWTH = 33, 45, 22, 74
local MASTER_BALL = 4

-- ---------------------------------------------------------------- reading the screen
local function bgcnt(bg) return F.r16(0x04000008 + bg * 2) end
local function mapEntry(bg, x, y)
  local ctrl = bgcnt(bg)
  local base = VRAM + ((ctrl >> 8) & 31) * 0x800
  local size = (ctrl >> 14) & 3
  local blk = 0
  if size == 1 then blk = x // 32 elseif size == 2 then blk = y // 32
  elseif size == 3 then blk = (y // 32) * 2 + x // 32 end
  return F.r16(base + blk * 0x800 + 2 * ((y % 32) * 32 + x % 32))
end
local function mapDims(bg)
  local size = (bgcnt(bg) >> 14) & 3
  return (size == 1 or size == 3) and 64 or 32, (size >= 2) and 64 or 32
end
local function tileAddr(bg, tile) return VRAM + ((bgcnt(bg) >> 2) & 3) * 0x4000 + tile * 32 end
local function pixelIndex(bg, tile, x, y)
  return (F.r8(tileAddr(bg, tile) + y * 4 + x // 2) >> (4 * (x % 2))) & 15
end

local function decode(addr, max)
  local t = {}
  for i = 0, (max or 300) - 1 do
    local b = F.r8(addr + i)
    if b == 255 then break end
    if b >= 161 and b <= 170 then t[#t + 1] = string.char(48 + b - 161)
    elseif b >= 187 and b <= 212 then t[#t + 1] = string.char(65 + b - 187)
    elseif b >= 213 and b <= 238 then t[#t + 1] = string.char(97 + b - 213)
    elseif b == 0 or b == 254 or b == 250 or b == 251 then t[#t + 1] = " " end
  end
  return table.concat(t)
end
local function battleText() return decode(S.gDisplayedStringBattle, 400) end

-- The box's own cells, read from the displayed BG0 tilemap. Frame position k follows
-- WindowFunc_DrawStandardFrame: 0 1 2 / 3 _ 5 / 6 7 8.
local BOX_L, BOX_T = 24, 8
local function frameIndex(x, y)
  local col = x == BOX_L and 0 or (x == BOX_L + 5 and 2 or 1)
  local row = y == BOX_T and 0 or (y == BOX_T + 5 and 2 or 1)
  if row == 1 and col == 1 then return nil end
  return row * 3 + col
end

local function boxVisible()
  if F.r16(S.gBattle_BG0_Y) ~= 0 then return false end
  if F.r16(0x04000000) & 0x100 == 0 then return false end
  local e = mapEntry(0, BOX_L + 1, BOX_T + 1)
  return (e & 0x3FF) == FRAME_TILE + 9 and (e >> 12) == TEXT_PAL
end

-- Closed means every cell of the block shows a fully transparent tile. ClearWindowTilemap leaves
-- tile 0 in the window's palette, which is as blank as palette 0 when tile 0 has no pixels.
local function boxBlank()
  for y = BOX_T, BOX_T + 5 do
    for x = BOX_L, BOX_L + 5 do
      local e = mapEntry(0, x, y)
      local tile = e & 0x3FF
      for off = 0, 28, 4 do
        if F.r32(tileAddr(0, tile) + off) ~= 0 then return false, string.format("(%d,%d)=%04X", x, y, e) end
      end
    end
  end
  return true, ""
end

local MSG_LEGAL = { [1] = true, [6] = true, [15] = true }
local function msgIllegal()
  local w = S.gWindows -- B_WIN_MSG
  local bg, width, height = F.r8(w + S.Window.bg), F.r8(w + S.Window.width), F.r8(w + S.Window.height)
  local base = F.r16(w + S.Window.baseBlock)
  local addr = tileAddr(bg, base)
  local bad = {}
  for off = 0, width * height * 32 - 4, 4 do
    local v = F.r32(addr + off)
    for n = 0, 7 do
      local idx = (v >> (n * 4)) & 15
      if not MSG_LEGAL[idx] then bad[idx] = (bad[idx] or 0) + 1 end
    end
  end
  local parts = {}
  for idx = 0, 15 do if bad[idx] then parts[#parts + 1] = "idx" .. idx .. "=" .. bad[idx] end end
  return table.concat(parts, " ")
end

local seen = 0
-- The window's pixels for each cursor row, from the first time this prompt showed that row. Any
-- later look at the same row must match it exactly: a cursor that leaves a trail, a stale glyph
-- or a partly redrawn window changes the digest.
local rowDigest = {}
local function windowDigest()
  local d = 0
  for i = 0, 15 do
    local a = tileAddr(0, FRAME_TILE + 9 + i)
    for off = 0, 28, 4 do d = (d * 31 + F.r32(a + off)) & 0xFFFFFFFF end
  end
  return d
end
-- The frame art must already be in VRAM on the first frame the tilemap shows the box.
local function frameArtReady()
  local framePtr = S.sWindowFrames + frameType * 8
  local artTiles = F.r32(framePtr)
  for k = 0, 8 do
    for off = 0, 28, 4 do
      if F.r32(tileAddr(0, FRAME_TILE + k) + off) ~= F.r32(artTiles + k * 32 + off) then return false, k end
    end
  end
  return true
end

-- Every check of a box that is on screen. expectCursor is the row the game's state holds.
local function inspectBox(tag, expectCursor, msgCheck)
  local bad = {}
  local function fail(s) bad[#bad + 1] = s end
  -- Tilemap block.
  for y = BOX_T, BOX_T + 5 do
    for x = BOX_L, BOX_L + 5 do
      local e = mapEntry(0, x, y)
      local k = frameIndex(x, y)
      local wantTile = k and FRAME_TILE + k or FRAME_TILE + 9 + (y - BOX_T - 1) * 4 + (x - BOX_L - 1)
      local wantPal = k and FRAME_PAL or TEXT_PAL
      if (e & 0x3FF) ~= wantTile or (e >> 12) ~= wantPal or (e & 0xC00) ~= 0 then
        fail(string.format("map(%d,%d)=%04X", x, y, e)); break
      end
    end
  end
  -- Frame art and both palettes.
  local framePtr = S.sWindowFrames + frameType * 8
  local artTiles, artPal = F.r32(framePtr), F.r32(framePtr + 4)
  for k = 0, 8 do
    for off = 0, 28, 4 do
      if F.r32(tileAddr(0, FRAME_TILE + k) + off) ~= F.r32(artTiles + k * 32 + off) then
        fail("frame tile " .. k); break
      end
    end
  end
  for c = 1, 15 do
    if F.r16(PLTT + FRAME_PAL * 32 + c * 2) ~= F.r16(artPal + c * 2) then fail("frame pal color " .. c); break end
  end
  for c = 1, 15 do
    if F.r16(PLTT + TEXT_PAL * 32 + c * 2) ~= F.r16(S.gMessageBox_Pal + c * 2) then fail("text pal color " .. c); break end
  end
  -- Window pixels: 32x32, cursor column 0..7.
  local illegal, ink = {}, { 0, 0 }
  local textInk = { 0, 0 }
  for py = 0, 31 do
    for px = 0, 31 do
      local tile = FRAME_TILE + 9 + (py // 8) * 4 + px // 8
      local idx = pixelIndex(0, tile, px % 8, py % 8)
      if idx ~= 1 and idx ~= 2 and idx ~= 3 then illegal[idx] = (illegal[idx] or 0) + 1 end
      local row = py <= 16 and 1 or 2
      if idx ~= 1 then
        if px < 8 then ink[row] = ink[row] + 1 else textInk[row] = textInk[row] + 1 end
      end
    end
  end
  for idx, n in pairs(illegal) do fail("pixel idx" .. idx .. "=" .. n) end
  if textInk[1] == 0 or textInk[2] == 0 then fail("answer text missing " .. textInk[1] .. "/" .. textInk[2]) end
  if expectCursor then
    if ink[expectCursor + 1] == 0 or ink[2 - expectCursor] ~= 0 then
      fail(string.format("cursor ink row0=%d row1=%d want row %d", ink[1], ink[2], expectCursor))
    end
  elseif (ink[1] == 0) == (ink[2] == 0) then
    fail(string.format("cursor ink row0=%d row1=%d, want exactly one row", ink[1], ink[2]))
  end
  local row = ink[1] > 0 and 0 or 1
  local d = windowDigest()
  if rowDigest[row] and rowDigest[row] ~= d then
    fail(string.format("window pixels for cursor row %d changed (%08X -> %08X)", row, rowDigest[row], d))
  end
  rowDigest[row] = rowDigest[row] or d
  -- Aliasing: the box's VRAM used by anything else on screen.
  local dispcnt = F.r16(0x04000000)
  local w, h = mapDims(0)
  for y = 0, h - 1 do
    for x = 0, w - 1 do
      local t = mapEntry(0, x, y) & 0x3FF
      if t >= FRAME_TILE and t <= FRAME_TILE + 24 and not (x >= BOX_L and x <= BOX_L + 5 and y >= BOX_T and y <= BOX_T + 5) then
        fail(string.format("BG0 (%d,%d) uses box tile %03X", x, y, t)); break
      end
    end
  end
  -- Nothing else on screen may draw with the box's two palettes while it is up.
  for bg = 0, 3 do
    if dispcnt & (0x100 << bg) ~= 0 then
      local bw, bh = mapDims(bg)
      for y = 0, bh - 1 do
        for x = 0, bw - 1 do
          local e = mapEntry(bg, x, y)
          local pal = e >> 12
          local inBox = bg == 0 and x >= BOX_L and x <= BOX_L + 5 and y >= BOX_T and y <= BOX_T + 5
          if (pal == FRAME_PAL or pal == TEXT_PAL) and not inBox and (e & 0x3FF) ~= 0 then
            fail(string.format("BG%d (%d,%d)=%04X draws with a box palette", bg, x, y, e)); goto nextbg
          end
        end
      end
    end
    ::nextbg::
  end
  for bg = 1, 2 do
    if dispcnt & (0x100 << bg) ~= 0 then
      local bw, bh = mapDims(bg)
      local charBase = (bgcnt(bg) >> 2) & 3
      for y = 0, bh - 1 do
        for x = 0, bw - 1 do
          local t = mapEntry(bg, x, y) & 0x3FF
          local abs = charBase * 0x200 + t -- in BG0 (char block 0) tile units
          if abs >= FRAME_TILE and abs <= FRAME_TILE + 24 then
            fail(string.format("BG%d (%d,%d) tile %03X shares the box VRAM", bg, x, y, t)); break
          end
        end
      end
    end
  end
  if msgCheck then
    local m = msgIllegal()
    if m ~= "" then fail("B_WIN_MSG recoloured " .. m) end
  end
  seen = seen + 1
  return F.check(tag .. ": box drawn cleanly (frame " .. frameType .. ")", #bad == 0, table.concat(bad, " "))
end

-- ---------------------------------------------------------------- driving
local function actionReady()
  local fn = F.r32(S.gBattlerControllerFuncs) & ~1
  for _, p in ipairs(S.ActionInputFunctions) do if fn == p then return true end end
  return false
end

local function runFieldScript(bytes)
  local addr = S.gStringVar4 + 960
  for i, b in ipairs(bytes) do F.w8(addr + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, addr)
  F.w8(S.sGlobalScriptContextStatus, 0)
end
local function le16(v) return v & 255, (v >> 8) & 255 end
local function createMon(species, level, moves)
  local fn = S.ScrCmd_createmon | 1
  local b = { 0x23, fn & 255, (fn >> 8) & 255, (fn >> 16) & 255, fn >> 24, 0, 6 }
  local s1, s2 = le16(species); b[#b + 1] = s1; b[#b + 1] = s2
  b[#b + 1] = level; b[#b + 1] = 0
  if moves then
    b[#b + 1] = 0; b[#b + 1] = 0; b[#b + 1] = 0x1E; b[#b + 1] = 0
    for i = 1, 4 do local m1, m2 = le16(moves[i]); b[#b + 1] = m1; b[#b + 1] = m2 end
  else
    b[#b + 1] = 0; b[#b + 1] = 0; b[#b + 1] = 0; b[#b + 1] = 0
  end
  b[#b + 1] = 0x02
  runFieldScript(b); F.idle(45)
end
local function clearParty()
  for off = 0, 6 * S.Pokemon.size - 4, 4 do F.w32(S.gParties + off, 0) end
  F.w8(S.gPartiesCount, 0)
end
local function giveItem(id, qty)
  local i1, i2 = le16(id)
  runFieldScript({ 0x44, i1, i2, qty, 0, 0x02 }); F.idle(30)
end
local function startWild(species, level)
  local s1, s2 = le16(species)
  runFieldScript({ 0xB6, s1, s2, level, 0, 0, 0, 0, 0, 0, 0, 0xB7, 0x02 })
  for i = 1, 1500 do
    if F.cb2() == S.BattleMainCB2 and actionReady() then F.idle(20); return true end
    if F.reportCrash("start") then return false end
    if i % 20 == 0 then F.press("A", 2) end
    F.idle(1)
  end
  F.shot("start_failed")
  return false
end
local function setOptions()
  local o = F.sb2() + S.SaveBlock2.optionsU16
  local speed = tonumber(os.getenv("PW_YN_TEXT") or tostring(seed % 4)) -- Slow, Mid, Fast, Instant
  F.w16(o, (F.r16(o) & ~((31 << 3) | 7)) | (frameType << 3) | speed)
  local r = F.sb2() + S.SaveBlock2.ratesU16
  F.w16(r, F.r16(r) & ~(1 << 5)) -- nicknames on
  local flagByte = F.sb1() + S.SaveBlock1.flags + 0x948 // 8
  F.w8(flagByte, F.r8(flagByte) | 3)
end

-- Answers: {match, tag, keys}. A prompt takes the first unused entry whose match is in the text on
-- screen. Each prompt is first mashed with seeded Up/Down presses (one possibly on the very frame it
-- is seen; the cursor is checked after the moves), then answered; Up/Down keep being mashed while
-- it closes.
local prompts, promptLog
local cursorSource
local function cursorNow(kind)
  if kind == "evo" or cursorSource == "none" then return nil end -- sEvoCursorPos is static
  if cursorSource == "controller" then return F.r8(S.gMultiUsePlayerCursor) end
  return F.r8(S.gBattleCommunication + 1)
end

local function answer(tag, kind, keys)
  rowDigest = {}
  local ready, k = frameArtReady()
  F.check(tag .. ": frame art loaded on the first frame the box shows", ready, "tile " .. tostring(k))
  if rand(2) == 0 then F.press(rand(2) == 0 and "Up" or "Down", 1) end
  F.idle(3)
  if TAMPER then
    local ctrl = bgcnt(0)
    F.w16(VRAM + ((ctrl >> 8) & 31) * 0x800, FRAME_TILE + 5)
    for _, buf in ipairs({ PLTT, S.gPlttBufferFaded, S.gPlttBufferUnfaded }) do
      F.w16(buf + FRAME_PAL * 32 + 6, F.r16(buf + FRAME_PAL * 32 + 6) ~ 0x1F)
    end
    local w = S.gWindows
    local a = tileAddr(F.r8(w + S.Window.bg), F.r16(w + S.Window.baseBlock))
    F.w32(a, 0x22222222)
  end
  local text = battleText()
  promptLog[#promptLog + 1] = text
  F.L("  prompt [" .. tag .. "] " .. text)
  inspectBox(tag .. " opened", cursorNow(kind), true)
  F.shot(tag .. "_open")
  local moves = 3 + rand(6)
  for i = 1, moves do
    local k = rand(2) == 0 and "Up" or "Down"
    F.press(k, 1 + rand(2)); F.idle(1 + rand(4))
    if not boxVisible() then F.check(tag .. ": box stays up while the cursor moves", false, "after " .. k); return end
    F.idle(2)
    if i == moves or rand(3) == 0 then inspectBox(tag .. " cursor " .. i, cursorNow(kind), true) end
  end
  -- Every frame from the first answer key on is sampled: the block must go blank at least once
  -- before anything else is drawn there. With Instant text the next prompt can be up a few
  -- frames after this one closes, so a single look afterwards would see the next box.
  local erased, sampled = false, false
  local function sample()
    local inScene = F.cb2() == S.BattleMainCB2 or F.cb2() == S.CB2_EvolutionSceneUpdate
    if not inScene or F.r16(S.gBattle_BG0_Y) ~= 0 then return end
    sampled = true
    if boxBlank() then erased = true end
  end
  local function frames(n, held)
    for _ = 1, n do joypad.set(held or {}); emu.frameadvance(); sample() end
  end
  for _, k in ipairs(keys) do
    if k == "AB" then frames(2, { A = true, B = true }) else frames(2, { [k] = true }) end
    frames(6)
  end
  for _ = 1, 40 do
    if erased then break end
    frames(1, { [rand(2) == 0 and "Up" or "Down"] = true })
  end
  if sampled then
    local _, where = boxBlank()
    F.check(tag .. ": box erased on close", erased, where)
  end
  return erased
end

local function takePrompt(text)
  for i, p in ipairs(prompts) do
    if not p.match or text:find(p.match, 1, true) then return table.remove(prompts, i) end
  end
end

-- A to page text, but never onto a box drawn this frame: the tilemap reaches VRAM a frame after
-- the box is drawn, so the window's pixel buffer (filled when it is drawn, zeroed when it is
-- hidden) is checked as well, and a fresh box is left to the prompt handler.
local function boxDrawnInRam()
  local tiles = F.r32(S.gWindows + 12 * S.Window.stride + S.Window.tileData) -- B_WIN_YESNO
  return tiles >= 0x02000000 and tiles < 0x02040000 and F.r32(tiles) ~= 0
end
local function pageText()
  F.idle(1)
  if not boxVisible() and not boxDrawnInRam() then F.press("A", 2) end
end

local function evoTask(n)
  for t = 0, 15 do
    local a = S.gTasks + t * 40
    if (F.r32(a) & ~1) == (S.Task_EvolutionScene & ~1) and F.r8(a + 4) ~= 0 then return F.rs16 and F.rs16(a + 8 + n * 2) or F.r16(a + 8 + n * 2) end
  end
  return -1
end

-- Drive until the field returns: A through text, scenario handlers for the summary/naming/party
-- screens and the battle menu, and the prompt answers above whenever the box is up.
local function drive(tag, handlers, maxFrames)
  local lastBox, extra, erasedNow = false, 0, false
  for i = 1, maxFrames or 20000 do
    if F.reportCrash(tag) then return false end
    local cb = F.cb2()
    if TRACE and i % 600 == 0 then
      F.L(string.format("  trace %s %d cb=%08X ctrl=%08X text=%s", tag, i, cb, F.r32(S.gBattlerControllerFuncs), battleText()))
      F.shot(tag .. "_trace" .. i)
    end
    if cb == S.CB2_Overworld and i > 60 and F.r32(S.sEvoStructPtr) == 0 then
      F.idle(30)
      if F.cb2() == S.CB2_Overworld then return true end
    end
    local up = (cb == S.BattleMainCB2 or cb == S.CB2_EvolutionSceneUpdate) and boxVisible()
    if TRACE and cb == S.CB2_EvolutionSceneUpdate and battleText():find("Should", 1, true) then
      F.L(string.format("    evo i=%d task=%d/%d keys=%04X bg0y=%d disp=%04X (24,8)=%04X (25,9)=%04X up=%s text=%s", i, evoTask(0), evoTask(6), F.r16(S.gMain + 0x2C), F.r16(S.gBattle_BG0_Y), F.r16(0x04000000), mapEntry(0, 24, 8), mapEntry(0, 25, 9), tostring(up), battleText():sub(1, 30)))
    end
    if up and not lastBox then
      local kind = cb == S.CB2_EvolutionSceneUpdate and "evo" or "battle"
      local p = takePrompt(battleText())
      cursorSource = nil
      if not p then
        cursorSource = "none"
        extra = extra + 1
        erasedNow = answer(tag .. "_extra" .. extra, kind, { "B" })
      else
        cursorSource = p.cursor
        erasedNow = answer(p.tag, kind, p.keys)
      end
      lastBox = not erasedNow and boxVisible()
    else
      lastBox = up
      local inScene = cb == S.BattleMainCB2 or cb == S.CB2_EvolutionSceneUpdate
      if inScene and handlers.leftScreen then handlers.leftScreen() end
      if not inScene and cb ~= S.CB2_Overworld and i % 20 == 0 then
        handlers.screen(cb)
      elseif i % 24 == 0 and not up then
        if handlers.battle and cb == S.BattleMainCB2 and actionReady() then handlers.battle()
        else pageText() end
      end
    end
    F.idle(1)
  end
  return false
end

-- ---------------------------------------------------------------- scenarios
local function fading() return (F.r32(S.gPaletteFade + S.PaletteFade.activeWord) & 0x80000000) ~= 0 end

local function holdFoesAtOne()
  for b = 1, F.r8(S.gBattlersCount) - 1, 2 do
    if F.r16(S.gBattleMons + b * S.BattlePokemon.size + S.BattlePokemon.hp) > 1 then
      F.w16(S.gBattleMons + b * S.BattlePokemon.size + S.BattlePokemon.hp, 1)
    end
  end
end

local function tackle()
  -- BW action menu: Fight is top-left, the first move is top-left; doubles take A for the target.
  -- The first move is made Swift (never misses) and the player's side kept healthy, so every
  -- turn is a KO and nothing on the player's side faints.
  holdFoesAtOne()
  for b = 0, F.r8(S.gBattlersCount) - 1, 2 do
    local m = S.gBattleMons + b * S.BattlePokemon.size
    F.w16(m + S.BattlePokemon.moves, 129); F.w8(m + S.BattlePokemon.pp, 20)
    F.w16(m + S.BattlePokemon.hp, F.r16(m + S.BattlePokemon.maxHP))
  end
  F.press("Up", 2); F.idle(8); F.press("Left", 2); F.idle(8); F.press("A", 2)
  for _ = 1, 200 do if (F.r32(S.gBattlerControllerFuncs + 0) & ~1) == S.HandleInputChooseMove
    or (F.r32(S.gBattlerControllerFuncs + 8) & ~1) == S.HandleInputChooseMove then break end F.idle(1) end
  F.idle(10); F.press("Up", 2); F.idle(8); F.press("Left", 2); F.idle(8); F.press("A", 2); F.idle(30)
end

local function throwBall()
  F.w16(S.gLastThrownBall, MASTER_BALL)
  F.w16(S.gBallToDisplay, MASTER_BALL)
  if F.r8(S.gLastUsedBallMenuPresent) ~= 0 then F.press("R", 2); F.idle(30) else F.press("A", 2) end
end

local function level(slot) return F.r8(S.gParties + slot * S.Pokemon.size + S.Pokemon.level) end

-- The summary (forget a move), naming, party and Pokedex screens.
local function screens(plan)
  local visits, inVisit = 0, false
  return {
    leftScreen = function() inVisit = false end,
    screen = function(cb)
      if fading() then return end
      if not inVisit then visits = visits + 1; inVisit = true; F.idle(30); F.shot("screen_" .. visits) end
      if cb == S.CB2_NamingScreen then F.press("Start", 2); F.idle(20); F.press("A", 2)
      elseif cb == S.CB2_UpdatePartyMenu and plan.party == "B" then F.press("B", 2)
      elseif cb == S.CB2_UpdatePartyMenu then F.press("A", 2); F.idle(40); F.press("A", 2)
      else
        local step = table.remove(plan, 1) or "A"
        if step == "B" then F.press("B", 2)
        elseif step == "forget2" then F.press("Down", 2); F.idle(20); F.press("A", 2); F.idle(30); F.press("A", 2)
        else F.press("A", 2) end
      end
      F.idle(40)
    end,
  }
end

local function buildParty(count, lv)
  clearParty()
  createMon(SPECIES_BULBASAUR, lv, { MOVE_TACKLE, MOVE_GROWL, MOVE_VINE_WHIP, MOVE_GROWTH })
  for slot = 1, count - 1 do
    for off = 0, S.Pokemon.size - 4, 4 do
      F.w32(S.gParties + slot * S.Pokemon.size + off, F.r32(S.gParties + off))
    end
  end
  F.w8(S.gPartiesCount, count)
end

local function scenarioLearn()
  buildParty(1, 14)
  if not F.check("learn: wild battle starts", startWild(SPECIES_CHANSEY, 30)) then return end
  -- P_ASK_MOVE_CONFIRMATION is FALSE, so No never asks "stop learning?" (Cmd_yesnoboxstoplearningmove
  -- and the evolution scene's MVSTATE_ASK_CANCEL are compiled out of every flow).
  prompts = {
    -- Level 15 Poison Powder: Yes into the summary, then B out of it with no move picked.
    { match = "Poison", tag = "learn_pp_summary_back", keys = { "Up", "Up", "A" } },
    { match = "Sleep", tag = "learn_sp_b", keys = { "B" } },
    -- Level 18 Seed Bomb: A and B on the same frame with the cursor on No.
    { match = "Seed", tag = "learn_sb_chord_no", keys = { "Down", "Down", "AB" } },
    -- Evolution into Ivysaur at 20 offers Seed Bomb in the evolution scene: Yes, forget move 2.
    { match = "Seed", tag = "evo_sb_yes", keys = { "Up", "Up", "A" } },
  }
  promptLog = {}
  local h = screens({ "B", "forget2" })
  h.battle = tackle
  local ok = drive("learn", h, 60000)
  F.check("learn: field control returns", ok)
  F.check("learn: every prompt appeared", #prompts == 0, #prompts .. " left, next " .. (prompts[1] and prompts[1].tag or ""))
  F.check("learn: levelled past 18", level(0) >= 18, "level=" .. level(0))
end

-- A Master Ball catch: catch EXP levels the party (learn prompts), then the nickname prompt, then
-- with a full party the add-to-party prompt and the party screen.
local function scenarioCatch(tag, full, yes)
  buildParty(full and 6 or 1, 14)
  giveItem(MASTER_BALL, 5)
  if not F.check(tag .. ": wild battle starts", startWild(SPECIES_CHANSEY, 30)) then return end
  prompts = {
    { match = "Poison", tag = tag .. "_learn_pp", keys = { "Down", "Down", "A" } },
    { match = "Sleep", tag = tag .. "_learn_sp", keys = { "AB" } },
    { match = "Seed", tag = tag .. "_learn_sb", keys = { "B" } },
    { match = "nickname", tag = tag .. "_nickname", keys = yes and { "Up", "Up", "A" } or { "B" } },
  }
  if full then
    prompts[#prompts + 1] = { match = "party", tag = tag .. "_swap", keys = yes and { "Up", "Up", "A" } or { "Down", "Down", "A" } }
  end
  local wantNick, wantSwap = 1, full and 1 or 0
  promptLog = {}
  local h = screens({})
  h.battle = throwBall
  local before = F.r8(S.gPartiesCount)
  local ok = drive(tag, h, 60000)
  F.check(tag .. ": field control returns", ok)
  local left = {}
  for _, p in ipairs(prompts) do if p.match == "nickname" or p.match == "party" then left[#left + 1] = p.tag end end
  F.check(tag .. ": nickname" .. (full and " and party" or "") .. " prompts appeared", #left == 0, table.concat(left, ","))
  F.check(tag .. ": party count", F.r8(S.gPartiesCount) == (full and 6 or 2), "count=" .. F.r8(S.gPartiesCount))
end

-- A wild double with two Bulbasaur learning in the same battle.
local function scenarioDouble()
  buildParty(2, 14)
  local s1, s2 = le16(SPECIES_CHANSEY)
  runFieldScript({ 0xB6, s1, s2, 30, 0, 0, s1, s2, 30, 0, 0, 0xB7, 0x02 })
  local started = false
  for i = 1, 1500 do
    if F.cb2() == S.BattleMainCB2 and F.r8(S.gBattlersCount) == 4 and actionReady() then started = true; break end
    if i % 20 == 0 then F.press("A", 2) end
    F.idle(1)
  end
  if not F.check("double: wild double starts", started, "battlers=" .. F.r8(S.gBattlersCount)) then return end
  prompts = {}
  for n = 1, 2 do
    prompts[#prompts + 1] = { match = "Poison", tag = "double_pp" .. n, keys = { "Down", "Down", "A" } }
    prompts[#prompts + 1] = { match = "Sleep", tag = "double_sp" .. n, keys = { "B" } }
    prompts[#prompts + 1] = { match = "Seed", tag = "double_sb" .. n, keys = n == 1 and { "Up", "Up", "A" } or { "B" } }
    prompts[#prompts + 1] = { match = "Take", tag = "double_td" .. n, keys = { "B" } }
  end
  promptLog = {}
  local h = screens({ "forget2" })
  h.battle = tackle
  local ok = drive("double", h, 80000)
  F.check("double: field control returns", ok)
  F.check("double: learn prompts appeared in the double", #promptLog >= 2, "prompts=" .. #promptLog)
end

-- A trainer battle in Shift style: the "Will you switch?" prompt (Cmd_yesnobox) after each real KO,
-- then a second battle forfeited from the Run button (PlayerHandleYesNoBox, the controller's own
-- Yes/No) with A and B on the same frame on Yes. Uses the hub's leader simulation terminal, as
-- FamilyBattleOptions.lua does.
local function flag(n, on)
  local a = F.sb1() + S.SaveBlock1.flags + n // 8
  if on then F.w8(a, F.r8(a) | (1 << (n % 8))) else F.w8(a, F.r8(a) & ~(1 << (n % 8))) end
end
local function launchLeader(style)
  local a = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(a, (F.r16(a) & ~0x207) | (style << 9) | (rand(2) == 0 and 3 or 1)) -- Instant or Mid text
  F.w16(F.sb2() + S.SaveBlock2.ratesU16, F.r16(F.sb2() + S.SaveBlock2.ratesU16) | 0x310)
  if not F.route({ { 6, 4 }, { 6, 10 }, { 9, 10 } }, "terminal") then return false end
  F.face("Up"); F.press("A", 2); F.idle(12)
  if not F.pick(1, "leader", 10) or not F.pick(0, "hoenn", 12) or not F.pick(0, "roxanne", 12) then return false end
  for _ = 1, 400 do
    if actionReady() then return true end
    F.press("A", 2); F.idle(10)
  end
  return false
end
local function backToField(tag)
  F.pick(1, "no_retry", 20); F.idle(90); F.dismiss(20); F.ensureFree()
  return F.check(tag .. ": field walkable", F.ow())
end

local function scenarioTrainer()
  buildParty(2, 100)
  flag(0xA4A, true)
  for id = 0x94F, 0x956 do flag(id, true) end
  F.w8(F.sb2() + S.SaveBlock2.currentRegion, 3); F.w32(S.gCurrentRegion, 3)
  if not F.check("shift: leader battle starts", launchLeader(0)) then return end
  prompts = {
    { match = "switch", tag = "shift_b", keys = { "B" } },
    { match = "switch", tag = "shift_yes_cancel", keys = { "Up", "Up", "A" } },
    { match = "switch", tag = "shift_no", keys = { "Down", "Down", "A" } },
    { match = "switch", tag = "shift_chord", keys = { "AB" } },
  }
  promptLog = {}
  local h = screens({ party = "B" })
  h.battle = tackle
  local ok = drive("shift", h, 80000)
  F.check("shift: field control returns", ok)
  F.check("shift: switch prompts appeared", #promptLog >= 2, "prompts=" .. #promptLog)
  F.check("shift: leader battle won", F.outcome() == 1, "outcome=" .. F.outcome())
  if not backToField("shift") then return end

  for id = 0x94F, 0x956 do flag(id, false) end
  local money = F.money()
  if not F.check("forfeit: leader battle starts", launchLeader(1)) then return end
  prompts = { { match = "give up", tag = "forfeit_chord_yes", cursor = "controller", keys = { "Up", "Up", "AB" } } }
  promptLog = {}
  h = screens({})
  h.battle = function()
    if #prompts == 0 then F.press("A", 2); return end
    -- From wherever the action cursor was left: Fight (top left), then Run (bottom right).
    for _, k in ipairs({ "Up", "Left", "Down", "Right", "A" }) do F.press(k, 2); F.idle(12) end
  end
  ok = drive("forfeit", h, 40000)
  F.check("forfeit: field control returns", ok)
  F.check("forfeit: prompt appeared", #prompts == 0)
  F.check("forfeit: A+B on Yes forfeits once", F.outcome() == 9 and F.money() < money,
    "outcome=" .. F.outcome() .. " money " .. money .. " -> " .. F.money())
  backToField("forfeit")
end

-- Rare Candy from the bag on an Ivysaur at 31: it evolves in a bag-started evolution scene and
-- Venusaur asks to learn Petal Blizzard over a full moveset. First candy: Yes, then B out of the
-- summary. Second candy on the same Venusaur (32 to 33) needs no evolution; a third Ivysaur run
-- answers Yes and forgets a move.
local POCKET_ITEMS, ITEM_RARE_CANDY, USM_ICO_BAG = 0, 102, 2
local function inBag() local c = F.cb2(); return c == (S.CB2_Bag & ~1) or c == (S.CB2_BagMenuRun & ~1) end
local function setCandies(qty)
  local ptr, cap = F.r32(S.gBagPockets + POCKET_ITEMS * S.BagPocket.stride), F.pocketCap(POCKET_ITEMS)
  local key = F.r32(F.sb2() + S.SaveBlock2.encryptionKey) & 0xFFFF
  for slot = 0, cap - 1 do F.w16(ptr + slot * 4, 0); F.w16(ptr + slot * 4 + 2, key) end
  F.w16(ptr, ITEM_RARE_CANDY); F.w16(ptr + 2, qty ~ key)
end
local function openBag()
  F.w8(S.gBagPosition + 5, POCKET_ITEMS)
  F.w16(S.gBagPosition + 8 + POCKET_ITEMS * 2, 0)
  F.w16(S.gBagPosition + 18 + POCKET_ITEMS * 2, 0)
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_BAG) then return false end
  F.press("A", 2)
  for _ = 1, 150 do if F.cb2() == (S.CB2_BagMenuRun & ~1) then return true end F.idle(2) end
  return false
end

local function scenarioCandy(tag, plan)
  clearParty()
  createMon(SPECIES_IVYSAUR, 31, { MOVE_TACKLE, MOVE_GROWL, MOVE_VINE_WHIP, MOVE_GROWTH })
  setCandies(5)
  F.idle(60)
  local opened = openBag()
  if not opened then for _ = 1, 6 do F.press("B", 2); F.idle(30) end F.ensureFree(); opened = openBag() end
  if not F.check(tag .. ": bag opens", opened, string.format("cb=%08X", F.cb2())) then F.shot(tag .. "_nobag"); return end
  F.idle(30)
  F.press("A", 2); F.idle(40) -- action menu
  F.press("A", 2); F.idle(60) -- Use: party select
  F.press("A", 2); F.idle(60) -- slot 0: how many
  F.press("A", 2)
  prompts = { { match = "Petal", tag = tag .. "_petal", keys = { "Up", "Up", "A" } } }
  promptLog = {}
  local h = screens({ plan })
  local sawEvo, lastBox, ok = false, false, false
  for i = 1, 9000 do
    if F.reportCrash(tag) then break end
    local cb = F.cb2()
    if cb == S.CB2_EvolutionSceneUpdate then sawEvo = true end
    if sawEvo and inBag() and F.r32(S.sEvoStructPtr) == 0 then ok = true; break end
    local up = cb == S.CB2_EvolutionSceneUpdate and boxVisible()
    if up and not lastBox then
      local p = takePrompt(battleText())
      cursorSource = "none"
      local erased = answer(p and p.tag or (tag .. "_extra"), "evo", p and p.keys or { "B" })
      lastBox = not erased and boxVisible()
    else
      lastBox = up
      if cb == S.CB2_EvolutionSceneUpdate then h.leftScreen() end
      if sawEvo and cb ~= S.CB2_EvolutionSceneUpdate and not inBag() and i % 20 == 0 then h.screen(cb)
      elseif i % 24 == 0 and not up then pageText() end
    end
    F.idle(1)
  end
  F.check(tag .. ": evolution ran and the bag came back", sawEvo and ok, string.format("cb=%08X", F.cb2()))
  F.check(tag .. ": the move prompt appeared", #prompts == 0)
  F.check(tag .. ": one candy spent, level 32", level(0) == 32, "level=" .. level(0))
  for _ = 1, 8 do if F.ow() then break end F.press("B", 2); F.idle(30) end
  F.idle(60); F.press("B", 2); F.idle(60) -- the bag returns to the start menu: close it
  F.ensureFree()
  F.shot(tag .. "_field")
  F.L(string.format("  %s field: cb=%08X fade=%08X pal0=%04X ctx=%d", tag, F.cb2(), F.r32(S.gPaletteFade + S.PaletteFade.activeWord), F.r16(PLTT + 2), F.r8(S.sGlobalScriptContextStatus)))
  F.check(tag .. ": field control returns", F.ow())
end

F.run(function()
  if not F.boot(100) then F.check("boot", false); F.finish(); return end
  setOptions()
  F.L(string.format("frame type %d seed %d text speed %d", frameType, seed, F.r16(F.sb2() + S.SaveBlock2.optionsU16) & 7))
  local function want(name) return not only or name:find(only, 1, true) end
  if want("learn") then scenarioLearn() end
  if want("catch_nick_yes") then scenarioCatch("catch_nick_yes", false, true) end
  if want("catch_full_yes") then scenarioCatch("catch_full_yes", true, true) end
  if want("catch_full_no") then scenarioCatch("catch_full_no", true, false) end
  if want("double") then scenarioDouble() end
  if want("shift") or want("forfeit") then scenarioTrainer() end
  if want("candy_back") then scenarioCandy("candy_back", "B") end
  if want("candy_forget") then scenarioCandy("candy_forget", "forget2") end
  F.check("at least one box was inspected", seen > 0, "seen=" .. seen)
  F.finish()
end)
