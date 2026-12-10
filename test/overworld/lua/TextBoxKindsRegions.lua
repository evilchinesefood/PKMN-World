-- The same kind of field box in each region: a nurse's Yes/No, the Pokemon Center Chansey's cry
-- line, the PC's list, an NPC line, the Poke Mart greeting and its list, a town sign and a ball on
-- the ground (the fanfare line), in Viridian City (Kanto), Cherrygrove City (Johto) and Oldale Town
-- (Hoenn).
--
-- A warp reaches each scene; the talk, the sign, the ball and every answer are real input. Every
-- page and every choice box is shot, and every live window's rectangle, the menu cursor and the
-- window frame are logged, so the regions can be laid side by side.
--
-- Every sign opens the rounded box an NPC line uses (#1203): the frame drawn around the message
-- window, read back from VRAM, matches the region's NPC line for each town sign, the National Park's
-- three signs, and in Kanto a sign read with A, a route sign, the Pokemon Center sign, the longest
-- sign and the six-page Celadon store sign. Walking away closes the town sign in every region (#1244).
--
-- The registered row runs all three regions at Mid text speed with the first window frame.
-- --case-name TextBoxKindsRegions_kanto (or _johto, _hoenn) runs one region; PW_TEXT_SPEED (0-3) and
-- PW_FRAME (0-19), passed with --env, replay the scenes at another text speed or window frame.
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "TextBoxKindsRegions")

local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local CHAR_PROMPT_SCROLL, CHAR_PROMPT_CLEAR = 0xFA, 0xFB
local GROUP = (os.getenv("PW_CASE_NAME") or ""):lower()
local TEXT_SPEED = tonumber(os.getenv("PW_TEXT_SPEED") or "1")
local FRAME = tonumber(os.getenv("PW_FRAME") or "0")

local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end

-- ---- setup only ---------------------------------------------------------------------------------
local SCRIPT_BUF = S.gStringVar4 + 960
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function runScript(bytes)
  for i = 1, 3000 do
    if hasControl() then break end
    if i % 20 == 0 then F.press("B", 2) else F.idle(1) end
  end
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
  for _ = 1, 300 do F.idle(1); if F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN then break end end
end
local function setvar(id, v) local b = { 0x16 }; le16(b, id); le16(b, v); b[#b + 1] = 0x02; runScript(b) end
local function setflag(id, on) local b = { on and 0x29 or 0x2A }; le16(b, id); b[#b + 1] = 0x02; runScript(b) end
-- warp G N 0xFF X Y; waitstate; end
local function warpXY(g, n, x, y)
  local b = { 0x39, g, n, 0xFF }
  le16(b, x); le16(b, y); b[#b + 1] = 0x27; b[#b + 1] = 0x02
  runScript(b)
  for _ = 1, 900 do
    F.idle(2)
    local px, py = F.pos()
    if F.grp() == g and F.mapn() == n and px == x and py == y and hasControl() then F.idle(30); return true end
  end
  return false
end

local function giveParty()
  F.dbg(); F.idle(40); F.sel(2); F.idle(40)
  for _ = 1, 9 do F.press("Down", 2); F.idle(12) end
  F.press("A", 2); F.idle(180); F.bOut(6); F.idle(60)
end

local function options()
  local a = F.sb2() + S.SaveBlock2.optionsU16
  return F.r16(a)
end
local function setOptions(speed, frame)
  local a = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(a, (F.r16(a) & ~0xFF) | (speed & 7) | ((frame & 0x1F) << 3))
end

-- ---- walking: BFS over the live collision grid and the live objects ------------------------------
local MAPGRID_COLLISION_MASK = 0x0C00
local FOLLOWER, PLAYER, CAMERA = 0xFE, 0xFF, 0x7F
local function objects()
  local out = {}
  for i = 0, 15 do
    local b = S.gObjectEvents + i * S.ObjectEvent.stride
    if (F.r8(b) & 1) == 1 then
      out[#out + 1] = { localId = F.r8(b + S.ObjectEvent.localId),
        x = F.rs16(b + S.ObjectEvent.x) - 7, y = F.rs16(b + S.ObjectEvent.y) - 7,
        invisible = (F.r8(b + S.ObjectEvent.flags1) & 0x20) ~= 0 }
    end
  end
  return out
end
local function blocked(x, y)
  local w = F.r32(S.gBackupMapLayout + S.BackupMapLayout.width)
  local h = F.r32(S.gBackupMapLayout + S.BackupMapLayout.height)
  local map = F.r32(S.gBackupMapLayout + S.BackupMapLayout.map)
  if x < 0 or y < 0 or x + 14 >= w or y + 14 >= h then return true end
  return (F.r16(map + ((x + 7) + (y + 7) * w) * 2) & MAPGRID_COLLISION_MASK) ~= 0
end
local function bfs(gx, gy)
  local sx, sy = F.pos()
  local occ = {}
  for _, o in ipairs(objects()) do
    if o.localId ~= PLAYER and o.localId ~= CAMERA and o.localId ~= FOLLOWER and not o.invisible then occ[o.x .. "," .. o.y] = true end
  end
  local q, head, prev = { { sx, sy } }, 1, { [sx .. "," .. sy] = false }
  while head <= #q do
    local x, y = q[head][1], q[head][2]; head = head + 1
    if x == gx and y == gy then
      local path = {}
      local k = x .. "," .. y
      while prev[k] do path[#path + 1] = { x, y }; x, y = prev[k][1], prev[k][2]; k = x .. "," .. y end
      local rev = {}
      for i = #path, 1, -1 do rev[#rev + 1] = path[i] end
      return rev
    end
    for _, d in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
      local nx, ny = x + d[1], y + d[2]
      local k = nx .. "," .. ny
      if prev[k] == nil and not blocked(nx, ny) and not occ[k] then prev[k] = { x, y }; q[#q + 1] = { nx, ny } end
    end
  end
  return nil
end
local function walkTo(gx, gy)
  for _ = 1, 4 do
    local path = bfs(gx, gy)
    if not path then return false end
    local ok = true
    for _, p in ipairs(path) do
      local x, y = F.pos()
      local dir = (p[1] > x and "Right") or (p[1] < x and "Left") or (p[2] > y and "Down") or "Up"
      if not F.step(dir) then ok = false; break end
    end
    local x, y = F.pos()
    if ok and x == gx and y == gy then return true end
  end
  local x, y = F.pos()
  return x == gx and y == gy
end
local function approach(localId)
  for _ = 1, 6 do
    local target = nil
    for _, o in ipairs(objects()) do if o.localId == localId then target = o end end
    if not target then return false end
    for _, d in ipairs({ { 0, 1, "Up" }, { -1, 0, "Right" }, { 1, 0, "Left" }, { 0, -1, "Down" },
                         { 0, 2, "Up" }, { -2, 0, "Right" }, { 2, 0, "Left" }, { 0, -2, "Down" } }) do
      local ax, ay = target.x + d[1], target.y + d[2]
      local across = math.abs(d[1]) + math.abs(d[2]) == 2
      local mid = not across or blocked(target.x + d[1] // 2, target.y + d[2] // 2)
      if mid and not blocked(ax, ay) and walkTo(ax, ay) then
        F.face(d[3])
        for _, o in ipairs(objects()) do
          if o.localId == localId and o.x == target.x and o.y == target.y then return true end
        end
        break
      end
    end
    F.idle(30)
  end
  return false
end

-- ---- what is on screen ----------------------------------------------------------------------------
local function printer()
  local p = F.r32(S.sFirstTextPrinter)
  if p < 0x02000000 or p >= 0x02040000 then return nil end
  return p
end
local function windows()
  local t = {}
  for i = 0, 31 do
    local w = S.gWindows + i * S.Window.stride
    local bg = F.r8(w + S.Window.bg)
    if bg ~= 0xFF and F.r32(w + S.Window.tileData) ~= 0 then
      t[#t + 1] = string.format("w%d bg%d (%d,%d %dx%d) pal%d", i, bg, F.r8(w + S.Window.tilemapLeft),
        F.r8(w + S.Window.tilemapTop), F.r8(w + S.Window.width), F.r8(w + S.Window.height), F.r8(w + S.Window.paletteNum))
    end
  end
  return table.concat(t, "; ")
end
local function menuState()
  local kind = F.taskLive(S.Task_HandleYesNoInput) and "yesno"
    or F.taskLive(S.Task_HandleMultichoiceInput) and "multichoice"
    or F.taskLive(S.Task_ShopMenu) and "shop" or "none"
  return kind, string.format("%s cursor=%d max=%d win=%d at (%d,%d)", kind, F.r8(S.sMenu + S.Menu.cursorPos),
    F.r8(S.sMenu + S.Menu.maxCursorPos), F.r8(S.sMenu + S.Menu.windowId), F.r8(S.sMenu + S.Menu.left),
    F.r8(S.sMenu + S.Menu.top))
end

local function rect(id)
  local w = S.gWindows + id * S.Window.stride
  return { x = F.r8(w + S.Window.tilemapLeft), y = F.r8(w + S.Window.tilemapTop),
           w = F.r8(w + S.Window.width), h = F.r8(w + S.Window.height) }
end
local function rectStr(r) return string.format("(%d,%d %dx%d)", r.x, r.y, r.w, r.h) end
-- The SwSh field message box: window 0, 26x4 tiles at (2,15); its frame starts on row 14.
local MSG = { x = 2, y = 15, w = 26, h = 4 }
local MSG_FRAME_TOP = MSG.y - 1

-- What the message box's frame draws: every BG0 cell around window 0 (rows 14 and 19, columns 0, 1,
-- 28 and 29), as its screen map entry, the tile's pixels and its palette's colours. Two boxes with
-- the same cells look the same.
local function frameCells()
  local cnt = F.r16(S.sGpuRegBuffer + 8)
  local map = 0x06000000 + ((cnt >> 8) & 31) * 0x800
  local chr = 0x06000000 + ((cnt >> 2) & 3) * 0x4000
  local cells = {}
  local function cell(x, y)
    local e = F.r16(map + (y * 32 + x) * 2)
    local sum = 0
    for i = 0, 28, 4 do sum = (sum * 33 + F.r32(chr + (e & 0x3FF) * 32 + i)) % 0xFFFFFFFB end
    for i = 0, 28, 4 do sum = (sum * 33 + F.r32(0x05000000 + (e >> 12) * 32 + i)) % 0xFFFFFFFB end
    cells[#cells + 1] = string.format("%04X:%08X", e, sum)
  end
  for x = 0, 29 do cell(x, MSG_FRAME_TOP); cell(x, MSG.y + MSG.h) end
  for y = MSG.y, MSG.y + MSG.h - 1 do cell(0, y); cell(1, y); cell(28, y); cell(29, y) end
  return cells
end
local function cellsDiffer(a, b)
  local n = 0
  for i = 1, math.max(#a, #b) do if a[i] ~= b[i] then n = n + 1 end end
  return n
end
-- The "more text" arrow bounces in the 8x16 corner at window 0's last column, tile rows 2 and 3.
local function cornerPixels()
  local w = S.gWindows
  local data, width = F.r32(w + S.Window.tileData), F.r8(w + S.Window.width)
  local t = {}
  for _, ty in ipairs({ 2, 3 }) do
    local a = data + (ty * width + width - 1) * 32
    for i = 0, 28, 4 do t[#t + 1] = string.format("%08X", F.r32(a + i)) end
  end
  return table.concat(t)
end

-- Talk, sign or pickup: shoot every page and every wait and log the windows. answers[n] is the
-- button for the n-th wait; without one a list or the shop is left with B and anything else gets A.
-- Returns the waits: kind, cursor and the choice window's rectangle; waits.cells is the frame at the
-- first stop and waits.noArrow the pages that waited without the bouncing arrow.
local function scene(tag, start, answers)
  F.w8(S.gStringVar4, 0xFF)
  start()
  local t0 = emu.framecount()
  local started = false
  for _ = 1, 120 do F.idle(1); if not hasControl() then started = true; break end end
  if not started then F.shot(tag .. "_nostart") end
  F.check(tag .. ": the box opens", started, where())
  local still, lastPtr, pages, free = 0, 0, 0, 0
  local waits, badMsg = { noArrow = 0, stops = {} }, nil
  local corners = {}
  local function msgOk(when)
    local r = rect(0)
    if r.x ~= MSG.x or r.y ~= MSG.y or r.w ~= MSG.w or r.h ~= MSG.h then badMsg = when .. " " .. rectStr(r) end
    local cells = frameCells()
    waits.stops[#waits.stops + 1] = cells
    if not waits.cells then
      waits.cells = cells
      F.L(string.format("  %s first stop after %d frames, frame cells %s %s %s", tag, emu.framecount() - t0,
        cells[1], cells[16], cells[61]))
    end
  end
  for _ = 1, 20000 do
    if F.reportCrash(tag) or not started then break end
    if hasControl() then free = free + 1 else free = 0 end
    if free >= 90 then break end
    F.idle(1)
    local p = printer()
    local ptr = p and F.r32(p) or 0
    if ptr == lastPtr then still = still + 1 else still = 0 end
    lastPtr = ptr
    local last = p and F.r8(ptr - 1) or 0
    local prompt = p and (last == CHAR_PROMPT_CLEAR or last == CHAR_PROMPT_SCROLL)
    if prompt and still == 1 then corners = {} end
    if prompt and still >= 1 and still <= 20 then corners[cornerPixels()] = true end
    if prompt and still == 20 then
      pages = pages + 1
      local looks = 0
      for _ in pairs(corners) do looks = looks + 1 end
      if looks < 2 then waits.noArrow = waits.noArrow + 1 end
      F.shot(string.format("%s_%02d", tag, pages))
      F.L(string.format("  %s page %d: %s; arrow corner looks=%d", tag, pages, windows(), looks))
      msgOk("page " .. pages)
      F.press("A", 2); still = 0
    elseif still == 90 and free == 0 then
      local kind, desc = menuState()
      local wt = { kind = kind, cursor = F.r8(S.sMenu + S.Menu.cursorPos) }
      if kind ~= "none" then wt.rect = rect(F.r8(S.sMenu + S.Menu.windowId)) end
      waits[#waits + 1] = wt
      F.shot(string.format("%s_w%02d", tag, #waits))
      F.L(string.format("  %s wait %d: %s | %s", tag, #waits, desc, windows()))
      msgOk("wait " .. #waits)
      F.press((answers and answers[#waits]) or ((kind == "multichoice" or kind == "shop") and "B" or "A"), 2)
      still = 0
    end
  end
  for _ = 1, 200 do if hasControl() then break end F.press("B", 2); F.idle(20) end
  F.check(tag .. ": control returns", hasControl(), where())
  if started then F.check(tag .. ": every page in the 26x4 message box at (2,15)", badMsg == nil, badMsg or "") end
  waits.pages = pages
  return waits
end

-- Every stop of this scene with a box up shows the box the region's NPC line opened: the same frame
-- cells. A stop with no box (a cutscene's walk) leaves every frame cell on tile 0.
local function boxUp(cells)
  for _, c in ipairs(cells) do if tonumber(c:sub(1, 4), 16) & 0x3FF ~= 0 then return true end end
  return false
end
local function sameBox(tag, s, npc, what)
  local up, other, worst = 0, 0, 0
  for _, cells in ipairs(s.stops) do
    if boxUp(cells) then
      up = up + 1
      local n = npc.cells and cellsDiffer(cells, npc.cells) or #cells
      if n > 0 then other = other + 1; worst = math.max(worst, n) end
    end
  end
  F.check(tag .. ": " .. (what or "opens") .. " the rounded box an NPC line uses", up > 0 and other == 0,
    string.format("%d of %d stops in another box (up to %d of %d frame cells differ)", other, up, worst,
      npc.cells and #npc.cells or 0))
end
-- A sign of several pages: each page waits with the bouncing arrow in the corner.
local function arrows(tag, s, want)
  F.check(string.format("%s: %d pages, each waits with the arrow", tag, want), s.pages == want and s.noArrow == 0,
    string.format("pages=%d without arrow=%d", s.pages, s.noArrow))
end

-- The first choice box of the scene: its kind, the cursor on the first entry, the rectangle the
-- region is expected to use, and clear of the message box's frame (it must not cover the question).
local function choice(tag, waits, kind, want)
  local c = nil
  for _, wt in ipairs(waits) do if wt.kind ~= "none" then c = wt; break end end
  if not F.check(tag .. ": a " .. kind .. " box opens", c ~= nil and c.kind == kind, c and c.kind or "none") then return end
  F.check(tag .. ": the cursor starts on the first entry", c.cursor == 0, "cursor=" .. c.cursor)
  F.check(string.format("%s: the box sits at %s", tag, rectStr(want)),
    c.rect.x == want.x and c.rect.y == want.y and c.rect.w == want.w and c.rect.h == want.h, rectStr(c.rect))
  F.check(tag .. ": the box and its frame stay above the message box", c.rect.y + c.rect.h < MSG_FRAME_TOP,
    string.format("bottom frame row %d, message frame row %d", c.rect.y + c.rect.h, MSG_FRAME_TOP))
end

local function at(tag, g, n, x, y, face)
  F.check(tag .. ": reach the spot", warpXY(g, n, x, y), where())
  F.face(face); F.idle(20)
end
local function near(tag, g, n, x, y, localId)
  F.check(tag .. ": reach the room", warpXY(g, n, x, y), where())
  F.check(tag .. ": beside object " .. localId, approach(localId), where())
  F.idle(10)
end
-- A FRLG signpost opens when the player turns into it, so A only when the box is not up already.
local function pressA() if hasControl() then F.press("A", 2) end end
local function readWithA() F.press("A", 2) end

-- Facing a sign: read it with A, then press Down while its text prints. Returns whether the box
-- opened and whether it closed again with no A or B press (the FRLG walk-away).
local function walkAway(tag)
  F.press("A", 2)
  local open, closed = false, false
  for _ = 1, 120 do F.idle(1); if not hasControl() then open = true; break end end
  F.idle(30)
  F.shot(tag .. "_before")
  F.press("Down", 2)
  for _ = 1, 180 do F.idle(1); if hasControl() then closed = true; break end end
  F.shot(tag .. "_after")
  F.L(string.format("  %s: open=%s closed by Down=%s at %s", tag, tostring(open), tostring(closed), where()))
  for _ = 1, 200 do if hasControl() then break end F.press("B", 2); F.idle(20) end
  return open, closed
end

-- ---- the regions ----------------------------------------------------------------------------------
local REGIONS = {
  kanto = { pc = { 39, 4 }, nurse = { 7, 4 }, chansey = { 8, 4 }, pcAt = { 11, 2 }, npc = 2,
            mart = { 39, 3 }, martVar = { 41008, 2 }, town = { 37, 1 }, sign = { 20, 17 }, ballMap = { 37, 1 }, ball = { 17, 6 } },
  johto = { pc = { 77, 0 }, nurse = { 7, 4 }, chansey = { 8, 4 }, pcAt = { 11, 2 }, npc = 5,
            mart = { 77, 1 }, town = { 75, 1 }, sign = { 51, 13 }, ballMap = { 75, 2 }, ball = { 55, 7 },
            -- The National Park borrows the FRLG general tileset: its square and notice signs are
            -- FRLG signposts, its trainer tips sign a Johto one.
            signs = { { "park_square", 83, 4, 16, 46 }, { "park_notice", 83, 4, 31, 34 }, { "park_tips", 83, 4, 14, 5 } } },
  hoenn = { pc = { 2, 2 }, nurse = { 7, 4 }, chansey = { 8, 4 }, pcAt = { 10, 2 }, npc = 2,
            mart = { 2, 3 }, town = { 0, 10 }, sign = { 11, 10 }, ballMap = { 0, 17 }, ball = { 11, 16 } },
}
local ORDER = { "kanto", "johto", "hoenn" }
local PC_LIST, SHOP_LIST = { x = 1, y = 1, w = 10, h = 6 }, { x = 2, y = 1, w = 4, h = 6 }
-- The Kanto nurse keeps pokefirered's `multichoice 19, 8, MULTI_YESNO`; Johto and Hoenn use the
-- Emerald nurse's MSGBOX_YESNO (`yesnobox 20, 8`), one tile further right and one wider.
REGIONS.kanto.nurseBox = { "multichoice", { x = 20, y = 9, w = 4, h = 4 } }
REGIONS.johto.nurseBox = { "yesno", { x = 21, y = 9, w = 5, h = 4 } }
REGIONS.hoenn.nurseBox = { "yesno", { x = 21, y = 9, w = 5, h = 4 } }
-- More Kanto signs, each read by stepping into it: Route 1's sign, the Viridian Pokemon Center sign
-- (a metatile, no sign event), Saffron's first Trainer Tips (188 px, the widest line of any Kanto
-- signpost) and the Celadon store's floor guide (six pages). The last field is the page stops.
REGIONS.kanto.signs = { { "route", 37, 19, 9, 32 }, { "pcsign", 37, 1, 24, 27 },
                        { "longest", 37, 10, 54, 26, 3 }, { "pages", 44, 0, 9, 12, 5 } }
REGIONS.kanto.after = 1 -- then the Celadon store's receptionist, on the floor guide's map

local function region(name)
  local R = REGIONS[name]
  local t = name:sub(1, 1)
  setOptions(TEXT_SPEED, FRAME)
  F.L(string.format("  %s options=0x%04X", name, options()))
  at(t .. "_nurse", R.pc[1], R.pc[2], R.nurse[1], R.nurse[2], "Up")
  choice(t .. "_nurse", scene(t .. "_nurse", pressA, { "A" }), R.nurseBox[1], R.nurseBox[2])
  at(t .. "_chansey", R.pc[1], R.pc[2], R.chansey[1], R.chansey[2], "Up")
  scene(t .. "_chansey", pressA)
  at(t .. "_pc", R.pc[1], R.pc[2], R.pcAt[1], R.pcAt[2], "Up")
  choice(t .. "_pc", scene(t .. "_pc", pressA), "multichoice", PC_LIST)
  near(t .. "_npc", R.pc[1], R.pc[2], R.nurse[1], R.nurse[2], R.npc)
  local npc = scene(t .. "_npc", pressA)
  if R.martVar then setvar(R.martVar[1], R.martVar[2]) end
  near(t .. "_mart", R.mart[1], R.mart[2], 4, 6, 1)
  choice(t .. "_mart", scene(t .. "_mart", pressA), "shop", SHOP_LIST)
  at(t .. "_sign", R.town[1], R.town[2], R.sign[1], R.sign[2], "Up")
  sameBox(t .. "_sign", scene(t .. "_sign", pressA), npc)
  sameBox(t .. "_sign_a", scene(t .. "_sign_a", readWithA), npc, "read with A, opens")
  local open, closed = walkAway(t .. "_walkaway")
  F.check(t .. "_walkaway: pressing Down closes a " .. name:sub(1, 1):upper() .. name:sub(2) .. " sign", open and closed,
    where())
  at(t .. "_ball", R.ballMap[1], R.ballMap[2], R.ball[1], R.ball[2], "Up")
  sameBox(t .. "_ball", scene(t .. "_ball", pressA), npc, "the next box after the sign")
  for _, sg in ipairs(R.signs or {}) do
    local tag = t .. "_" .. sg[1]
    at(tag, sg[2], sg[3], sg[4], sg[5], "Up")
    local s = scene(tag, pressA)
    sameBox(tag, s, npc)
    if sg[6] then arrows(tag, s, sg[6]) end
  end
  if R.after then
    F.check(t .. "_npc_after: beside object " .. R.after, approach(R.after), where())
    sameBox(t .. "_npc_after", scene(t .. "_npc_after", pressA), npc, "the next NPC after a sign")
  end
  if name == "kanto" then
    -- The two scripts that asked for the sign frame with the old `signmsg`: the Pallet lady's copy of
    -- the Trainer Tips sign (FLAG_PALLET_LADY_NOT_BLOCKING_SIGN set, FLAG_OPENED_START_MENU clear,
    -- stepped into at (13,2)) and the Pewter aide's Running Shoes help (FLAG_HIDE_PEWTER_CITY_
    -- RUNNING_SHOES_GUY clear, VAR_MAP_SCENE_PEWTER_CITY 1, stepped into at (46,22)).
    setflag(0xCD1, true); setflag(0xDC7, false)
    F.check("k_signlady: reach Pallet Town", warpXY(37, 0, 13, 4), where())
    -- The first Kanto arrival's welcome plays on the frame after landing; page it away first.
    local calm = 0
    for i = 1, 1500 do
      if hasControl() then calm = calm + 1 else calm = 0 end
      if calm >= 60 then break end
      if not hasControl() and i % 20 == 0 then F.press("B", 2) else F.idle(1) end
    end
    sameBox("k_signlady", scene("k_signlady", function() F.step("Up"); F.step("Up") end), npc, "every line, the sign copy too, in")
    setflag(0xAD2, false); setvar(0xA045, 1)
    F.check("k_aide: reach Pewter City", warpXY(37, 2, 45, 22), where())
    sameBox("k_aide", scene("k_aide", function() F.step("Right") end), npc, "every line, the Running Shoes help too, in")
  end
end

F.boot(100)
giveParty()
F.check("party of one", F.r8(S.gPartiesCount) >= 1, "count=" .. F.r8(S.gPartiesCount))
local any = false
for _, name in ipairs(ORDER) do if GROUP:find(name, 1, true) then any = true end end
for _, name in ipairs(ORDER) do
  if not any or GROUP:find(name, 1, true) then region(name) end
end
F.L(string.format("frames=%d", emu.framecount()))
F.finish()
