-- Hoenn and Johto signs work like Kanto's (#1244): their sign metatiles carry MB_SIGNPOST, so a sign
-- read with A closes when the player walks away or presses Start, and holding Up into a sign reads it.
--
-- In Oldale Town (Hoenn) and Cherrygrove City (Johto) the town sign is read with A, then Down, Left
-- and Right each close it with no A or B, Up (the way the player faces) leaves it open, and Start
-- closes it and opens a Start menu. Holding Up into it reads it, and from a bike it reads and closes
-- the same way. A multi-page sign closes on its second page in each region (Route 110's vandalized
-- sign, Azalea Town's well sign), and the Route 110 sign is read and closed from the water while
-- surfing; no Johto sign stands beside surfable water.
--
-- Every Hoenn and Johto sign script that does more than print (the check-first Hoenn signs, the
-- Goldenrod store directories, the Underground salon notice, the Olivine departures board, the
-- Johto Safari trail board, New Bark's and Olivine's signs, and the signs this change first tags) is
-- read to the end, the save's flags and vars put back, then read again and closed with Down: the
-- flags and vars must match the full read, the box must be released and the player must walk off.
-- The Ice Path B1F sign closes on its first page without the skip warp, and at its Yes/No Down only
-- moves the cursor. The Berry Crush rankings board (Slateport, and Cerulean's in Kanto) keeps its own
-- window on Down, read with A or walked into, and once A closes it it stays closed.
--
-- Negatives stay as they were: a TV, a Pokemon Center PC, a house PC, a shelf, a vending machine, a
-- hidden item, a berry tree and a Mart clerk behind the counter, in each region, stay open on Down.
--
-- Setup is debug-side: badges, the HM tools, a Lapras with Surf, the bikes, a long Repel, trainers
-- marked beaten, scripted warps beside each object, and the flag and var bytes put back between the
-- two reads of one sign. Every read, walk-away, Start press, Surf and bike mount is real input.
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "SignWalkAwayRegions")

local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local CHAR_PROMPT_SCROLL, CHAR_PROMPT_CLEAR = 0xFA, 0xFB
local HUB = 100
local ITEM_BICYCLE, ITEM_MACH_BIKE = 706, 707
local FLAG_GOT_BICYCLE = 0xA40 + 0x271
local TRAINER_FLAGS_START, TRAINER_FLAGS_END = 0x500, 0x947
local VAR_REPEL_STEP_COUNT = 0x4021
local SPECIES_LAPRAS, MOVE_SURF, MOVE_ICE_BEAM = 131, 57, 58
local AVATAR_BIKES, AVATAR_SURFING = 0x06, 0x08
local DIR = { Down = 1, Up = 2, Left = 3, Right = 4 }

-- ---- memory -------------------------------------------------------------------------------------
local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function avatar() return F.r8(S.gPlayerAvatar) end
local function playerObj() return S.gObjectEvents + F.r8(S.gPlayerAvatar + 5) * S.ObjectEvent.stride end
local function facing() return F.r8(playerObj() + S.ObjectEvent.facing) & 0xF end
local function cancelable() return F.r8(S.gMsgBoxIsCancelable) ~= 0 end
local function startMenuOpen()
  return (S.sUsmMemory ~= 0 and F.r32(S.sUsmMemory) ~= 0) or F.taskLive(S.StartMenuTask) or F.taskLive(S.Task_ShowStartMenu)
end
local function state()
  return string.format("%s avatar=%02X lock=%d ctx=%d cancelable=%s", where(), avatar(), F.r8(S.sLockFieldControls),
    F.r8(S.sGlobalScriptContextStatus), tostring(cancelable()))
end

-- The save's flag bytes through the last var, read fresh (the save blocks move).
local FLAG_BYTES = S.SaveBlock1.vars - S.SaveBlock1.flags
local SAVE_BYTES = FLAG_BYTES + 0x100 * 2
local function saveState()
  local base, t = F.sb1() + S.SaveBlock1.flags, {}
  for i = 1, SAVE_BYTES do t[i] = F.r8(base + i - 1) end
  return t
end
local function putState(t)
  local base = F.sb1() + S.SaveBlock1.flags
  for i = 1, SAVE_BYTES do F.w8(base + i - 1, t[i]) end
end
local function diff(a, b)
  local out = {}
  for i = 1, SAVE_BYTES do
    if a[i] ~= b[i] then
      local o = i - 1
      local what = o < FLAG_BYTES and string.format("flags 0x%X-0x%X", o * 8, o * 8 + 7)
        or string.format("var 0x%04X", 0x4000 + (o - FLAG_BYTES) // 2)
      out[#out + 1] = string.format("%s %02X->%02X", what, a[i], b[i])
    end
  end
  return table.concat(out, ", ")
end

-- ---- setup only ---------------------------------------------------------------------------------
local SCRIPT_BUF = S.gStringVar4 + 960
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end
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
local function setflag(id) local b = { 0x29 }; le16(b, id); b[#b + 1] = 0x02; runScript(b) end
local function additem(id) local b = { 0x44 }; le16(b, id); le16(b, 1); b[#b + 1] = 0x02; runScript(b) end
local function createmon(species, level, moves)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = 6
  le16(b, species); le16(b, level)
  le32(b, (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
  for k = 1, 4 do le16(b, moves[k] or 0) end
  b[#b + 1] = 0x02
  runScript(b)
end
-- Page away an arrival scene (a region's first welcome) with B until the field has been the
-- player's for 60 frames running.
local function calm()
  local c = 0
  for i = 1, 3000 do
    if hasControl() then c = c + 1 else c = 0 end
    if c >= 60 then return true end
    if not hasControl() and i % 20 == 0 then F.press("B", 2) else F.idle(1) end
  end
  return false
end
-- warp G N 0xFF X Y; waitstate; end. The map reload ends the script, so this returns on arrival. A
-- scene that moved the player on arrival has played once, so the warp is made again.
local function warpXY(g, n, x, y)
  for _ = 1, 2 do
    local b = { 0x39, g, n, 0xFF }
    le16(b, x); le16(b, y); b[#b + 1] = 0x27; b[#b + 1] = 0x02
    runScript(b)
    calm()
    local px, py = F.pos()
    if F.grp() == g and F.mapn() == n and px == x and py == y and hasControl() then return true end
  end
  return false
end

-- ---- input --------------------------------------------------------------------------------------
local function waitOpen(n) for _ = 1, n do F.idle(1); if not hasControl() then return true end end return false end
local function waitClosed(n) for _ = 1, n do F.idle(1); if hasControl() then return true end end return false end
-- B until the field is back (B leaves every box, list and Yes/No here without choosing YES).
local function clear()
  for _ = 1, 200 do if hasControl() then break end F.press("B", 2); F.idle(20) end
  F.idle(10)
end
-- Turn toward dir. Holding Up into a tagged sign reads it, so a box that opens on the turn is closed
-- before the scene's own A.
local function faceTo(dir)
  for _ = 1, 3 do
    F.face(dir); F.idle(10)
    if not hasControl() then clear() end
    if facing() == DIR[dir] then return true end
  end
  return false
end
local function at(tag, g, n, x, y, dir)
  local ok = warpXY(g, n, x, y)
  ok = ok and faceTo(dir)
  if not F.check(tag .. ": reach the spot facing " .. dir, ok, state()) then F.shot(tag .. "_unreached"); return false end
  return true
end
-- One tile: hold the direction until the coordinates change, then let go.
local function nudge(dir)
  local x0, y0 = F.pos()
  for _ = 1, 40 do
    joypad.set({ [dir] = true }); emu.frameadvance()
    local x, y = F.pos()
    if x ~= x0 or y ~= y0 then break end
  end
  joypad.set({})
  for _ = 1, 120 do
    if F.r8(S.gPlayerAvatar + S.PlayerAvatar.tileTransitionState) == 0 and hasControl() then break end
    F.idle(1)
  end
  F.idle(10)
end
local function printer()
  local p = F.r32(S.sFirstTextPrinter)
  if p < 0x02000000 or p >= 0x02040000 then return nil end
  return p
end
-- Wait for the printer to stop at a page break; returns its text pointer there.
local function waitPrompt(n)
  local last, still = nil, 0
  for _ = 1, n do
    F.idle(1)
    local p = printer()
    local ptr = p and F.r32(p) or 0
    if ptr == last then still = still + 1 else still = 0 end
    last = ptr
    local ch = p and F.r8(ptr - 1) or 0
    if (ch == CHAR_PROMPT_CLEAR or ch == CHAR_PROMPT_SCROLL) and still >= 20 then return ptr end
  end
  return nil
end
-- A, 30 frames while the text prints, then key. Returns whether the box opened and closed again.
local function readThen(tag, key)
  F.press("A", 2)
  local open = waitOpen(120)
  F.idle(30)
  F.shot(tag .. "_open")
  F.press(key, 2)
  local closed = waitClosed(180)
  F.idle(6)
  F.shot(tag .. "_" .. key:lower())
  F.L(string.format("  %s: open=%s closed by %s=%s %s", tag, tostring(open), key, tostring(closed), state()))
  return open, closed
end
-- A at every page until the box closes.
local function readToEnd()
  for i = 1, 3000 do
    if hasControl() then return true end
    if i % 20 == 0 then F.press("A", 2) else F.idle(1) end
  end
  return hasControl()
end
-- A step in any direction but Up proves the field is the player's again.
local function canMove()
  for _, d in ipairs({ "Down", "Left", "Right" }) do
    if F.step(d) then return true end
  end
  return false
end

-- ---- positives ----------------------------------------------------------------------------------
local function townSign(t, region, s)
  local g, n, x, y = s[1], s[2], s[3], s[4]
  for _, key in ipairs({ "Down", "Left", "Right" }) do
    local tag = t .. "_" .. key:lower()
    if at(tag, g, n, x, y, "Up") then
      local open, closed = readThen(tag, key)
      F.check(tag .. ": A reads the " .. region .. " sign and " .. key .. " closes it with no A or B",
        open and closed, state())
      F.check(tag .. ": the box is released", closed and not cancelable(), state())
      clear()
    end
  end
  local tag = t .. "_up"
  if at(tag, g, n, x, y, "Up") then
    local open, closed = readThen(tag, "Up")
    F.check(tag .. ": Up, the way the player faces, leaves the " .. region .. " sign open", open and not closed, state())
    clear()
  end
  tag = t .. "_start"
  if at(tag, g, n, x, y, "Up") then
    F.press("A", 2)
    local open = waitOpen(120)
    F.idle(30)
    F.shot(tag .. "_open")
    F.press("Start", 2)
    local menu = false
    for _ = 1, 180 do F.idle(1); if startMenuOpen() then menu = true; break end end
    F.idle(20)
    F.shot(tag .. "_start")
    F.check(tag .. ": Start closes the " .. region .. " sign and opens a Start menu", open and menu
      and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN and not cancelable(), state())
    clear()
  end
  tag = t .. "_walkin"
  if at(tag, g, n, x, y, "Up") then
    F.face("Down"); F.idle(10); clear()
    F.press("Up", 40)
    local open = not hasControl() or waitOpen(30)
    F.shot(tag .. "_held")
    F.check(tag .. ": holding Up into the " .. region .. " sign reads it", open, state())
    clear()
  end
end

local function onBike() return avatar() & AVATAR_BIKES ~= 0 end
local function bikeSign(tag, region, s, item)
  if not at(tag, s[1], s[2], s[3], s[4], "Up") then return end
  F.w16(F.sb1() + S.SaveBlock1.registeredItem, item)
  F.press("Select", 2); F.idle(60)
  for _ = 1, 120 do if hasControl() then break end F.idle(1) end
  if not F.check(tag .. ": SELECT mounts the bike", onBike(), state()) then return end
  local open, closed = readThen(tag, "Down")
  F.check(tag .. ": from the bike, A reads the " .. region .. " sign and Down closes it", open and closed and onBike(), state())
  clear()
  F.press("Select", 2); F.idle(60)
end

local function multiPage(tag, region, g, n, x, y)
  if not at(tag, g, n, x, y, "Up") then return end
  F.press("A", 2)
  local open = waitOpen(120)
  local page1 = waitPrompt(900)
  F.shot(tag .. "_page1")
  F.press("A", 2); F.idle(30)
  local p = printer()
  local page2 = page1 ~= nil and p ~= nil and F.r32(p) ~= page1 and not hasControl()
  F.shot(tag .. "_page2")
  F.press("Down", 2)
  local closed = waitClosed(180)
  F.idle(6)
  F.shot(tag .. "_down")
  F.check(tag .. ": the " .. region .. " multi-page sign closes on Down on its second page",
    open and page2 and closed, string.format("open=%s page1=%s page2=%s closed=%s %s", tostring(open),
      tostring(page1 ~= nil), tostring(page2), tostring(closed), state()))
  clear()
end

local function surfing() return avatar() & AVATAR_SURFING ~= 0 end
local function surfSign(tag)
  -- Route 110's island: the sign at (15,25), water west of it at (14,25) and (14,26).
  if not at(tag, 0, 25, 15, 26, "Left") then return end
  F.press("A", 2)
  for i = 1, 900 do
    if surfing() and hasControl() then break end
    if i % 20 == 0 then F.press("A", 2) else F.idle(1) end
  end
  if not F.check(tag .. ": Surf from the island", surfing(), state()) then clear(); return end
  nudge("Up")
  faceTo("Right")
  local px, py = F.pos()
  if not F.check(tag .. ": on the water beside the sign, facing it", surfing() and px == 14 and py == 25
      and facing() == DIR.Right, state()) then return end
  local open, closed = readThen(tag, "Down")
  F.check(tag .. ": while surfing, A reads the sign and Down closes it", open and closed and surfing(), state())
  clear()
end

-- Read to the end, put the flags and vars back, read again and walk away with Down.
local function earlyClose(tag, g, n, x, y, dir)
  if not at(tag, g, n, x, y, dir) then return end
  local s0 = saveState()
  F.press("A", 2)
  local opened = waitOpen(120)
  local ended = readToEnd()
  local s1 = saveState()
  F.check(tag .. ": read to the end with A", opened and ended, state())
  putState(s0)
  F.idle(10)
  local open, closed = readThen(tag, "Down")
  local s2 = saveState()
  F.check(tag .. ": Down closes it with no A or B", open and closed, state())
  local d = diff(s1, s2)
  F.check(tag .. ": closing early leaves every flag and var as reading to the end did", d == "",
    d ~= "" and d or ("full read changed: " .. (diff(s0, s1) ~= "" and diff(s0, s1) or "nothing")))
  F.check(tag .. ": released, and the player walks off", closed and not cancelable() and canMove(), state())
  clear()
end

local function icePath(tag)
  local g, n, x, y = 94, 8, 8, 19
  if at(tag .. "_page1", g, n, x, y, "Up") then
    local s0 = saveState()
    local open, closed = readThen(tag .. "_page1", "Down")
    F.idle(60)
    F.check(tag .. ": Down on the first page closes it with no skip warp", open and closed
      and F.grp() == g and F.mapn() == n, state())
    local d = diff(s0, saveState())
    F.check(tag .. ": and changes no flag or var", d == "", d)
    clear()
  end
  if at(tag .. "_yesno", g, n, x, y, "Up") then
    F.press("A", 2)
    waitOpen(120)
    local live = false
    for i = 1, 3000 do
      if F.taskLive(S.Task_HandleYesNoInput) then live = true; break end
      if hasControl() then break end
      if i % 30 == 0 then F.press("A", 2) else F.idle(1) end
    end
    F.idle(20)
    F.shot(tag .. "_yesno")
    local c0 = F.r8(S.sMenu + S.Menu.cursorPos)
    F.press("Down", 2); F.idle(60)
    local c1 = F.r8(S.sMenu + S.Menu.cursorPos)
    F.shot(tag .. "_yesno_down")
    F.check(tag .. ": at the Yes/No, Down moves the cursor and the box stays", live
      and F.taskLive(S.Task_HandleYesNoInput) and c1 ~= c0 and not hasControl(),
      string.format("live=%s cursor %d->%d %s", tostring(live), c0, c1, state()))
    clear()
    F.check(tag .. ": B there keeps the player on B1F", F.grp() == g and F.mapn() == n, state())
  end
end

-- The Berry Crush rankings board draws its own window from a special that stops the script. Read
-- with A, or walked into where its tile is a signpost, it stays up on Down; A closes it, and the
-- field must stay the player's (the board must not open again by itself).
local function rankingsBoard(tag, g, n, x, y, how)
  if not at(tag, g, n, x, y, "Up") then return end
  local s0 = saveState()
  if how == "walk" then
    F.face("Down"); F.idle(10); clear()
    F.press("Up", 40)
  else
    F.press("A", 2)
  end
  local live = false
  for _ = 1, 180 do if F.taskLive(S.Task_ShowRankings) then live = true; break end F.idle(1) end
  F.idle(60)
  F.shot(tag .. "_open")
  local x0, y0 = F.pos()
  F.press("Down", 2); F.idle(60)
  local x1, y1 = F.pos()
  F.shot(tag .. "_down")
  F.check(tag .. ": " .. (how == "walk" and "walking into" or "A on") .. " the board shows the rankings and Down leaves them up",
    live and F.taskLive(S.Task_ShowRankings) and x0 == x1 and y0 == y1, state())
  F.press("A", 2)
  local held = waitClosed(240)
  for _ = 1, 120 do F.idle(1); if not hasControl() or F.taskLive(S.Task_ShowRankings) then held = false end end
  F.shot(tag .. "_closed")
  local d = diff(s0, saveState())
  F.check(tag .. ": A closes the board for good and changes nothing", held and d == "", d ~= "" and d or state())
  clear()
end

-- ---- negatives ----------------------------------------------------------------------------------
local function staysOpen(tag, what, g, n, x, y, dir)
  if not at(tag, g, n, x, y, dir) then return end
  F.press("A", 2)
  local open = waitOpen(120)
  F.idle(30)
  F.shot(tag .. "_open")
  F.press("Down", 2); F.idle(90)
  local still = not hasControl()
  F.shot(tag .. "_down")
  F.check(tag .. ": " .. what .. " opens with A and stays open on Down", open and still, state())
  clear()
end

-- ---- the run ------------------------------------------------------------------------------------
local OLDALE, CHERRYGROVE = { 0, 10, 11, 10 }, { 75, 1, 51, 13 }
-- --env PW_SIGNS_ONLY=<text> plays only the scenes whose tag contains it (the setup always runs).
local ONLY = os.getenv("PW_SIGNS_ONLY")
local function want(tag) return not ONLY or tag:find(ONLY, 1, true) ~= nil end

F.run(function()
  if not F.boot(HUB) then F.check("boot", false); F.finish(); return end
  createmon(SPECIES_LAPRAS, 100, { MOVE_SURF, MOVE_ICE_BEAM })
  for i = 0, 7 do setflag(0x94F + i); setflag(0xA40 + 0x0B + i); setflag(0x6000 + 0x3F8 + i) end
  for id = 875, 880 do additem(id) end
  additem(ITEM_BICYCLE); additem(ITEM_MACH_BIKE)
  setflag(FLAG_GOT_BICYCLE)
  for id = TRAINER_FLAGS_START, TRAINER_FLAGS_END do
    local a = F.sb1() + S.SaveBlock1.flags + id // 8
    F.w8(a, F.r8(a) | (1 << (id % 8)))
  end
  for i = 0, 79 do F.w8(F.sb3() + S.SaveBlock3.kantoTrainerFlags + i, 0xFF) end
  for i = 0, 31 do F.w8(F.sb3() + S.SaveBlock3.johtoTrainerFlags + i, 0xFF) end
  setvar(VAR_REPEL_STEP_COUNT, 0x3FFF)

  -- Hoenn
  if want("h_sign") then townSign("h_sign", "Hoenn", OLDALE) end
  if want("h_bike") then bikeSign("h_bike", "Hoenn", OLDALE, ITEM_MACH_BIKE) end
  if want("h_pages") then multiPage("h_pages", "Hoenn", 0, 25, 15, 26) end
  if want("h_surf") then surfSign("h_surf") end
  local HOENN = {
    { "h_museum", 0, 5, 19, 8 }, { "h_lilycove_harbor", 0, 5, 6, 31 }, { "h_brendan_house", 0, 9, 7, 9 },
    { "h_may_house", 0, 9, 12, 9 }, { "h_cycling_results", 0, 25, 32, 94 }, { "h_winstrate", 0, 26, 16, 115 },
    { "h_safari_trail", 26, 3, 30, 35 }, { "h_safari_rest", 26, 2, 32, 8 }, { "h_slateport_harbor", 0, 1, 24, 13 },
    { "h_shipyard", 0, 1, 23, 39 }, { "h_ranking_hall", 26, 40, 36, 9 }, { "h_shard_board", 33, 0, 7, 2 },
  }
  for _, s in ipairs(HOENN) do if want(s[1]) then earlyClose(s[1], s[2], s[3], s[4], s[5], "Up") end end
  if want("h_berry_crush") then rankingsBoard("h_berry_crush_a", 0, 1, 10, 37, "A") end
  if want("h_berry_crush") then rankingsBoard("h_berry_crush_walk", 0, 1, 10, 37, "walk") end
  if want("h_tv") then staysOpen("h_tv", "a TV", 3, 0, 5, 2, "Up") end
  if want("h_center_pc") then staysOpen("h_center_pc", "a Pokemon Center PC", 2, 2, 10, 2, "Up") end
  if want("h_house_pc") then staysOpen("h_house_pc", "a house PC", 20, 2, 7, 2, "Up") end
  if want("h_shelf") then staysOpen("h_shelf", "a shelf", 20, 0, 7, 3, "Up") end
  if want("h_vending") then staysOpen("h_vending", "a vending machine", 13, 21, 9, 2, "Up") end
  if want("h_hidden_item") then staysOpen("h_hidden_item", "a hidden item", 0, 19, 7, 7, "Up") end
  if want("h_berry_tree") then staysOpen("h_berry_tree", "a berry tree", 0, 19, 34, 7, "Up") end
  if want("h_clerk") then staysOpen("h_clerk", "a Mart clerk behind the counter", 2, 3, 1, 5, "Up") end

  -- Johto
  if want("j_sign") then townSign("j_sign", "Johto", CHERRYGROVE) end
  if want("j_bike") then bikeSign("j_bike", "Johto", CHERRYGROVE, ITEM_BICYCLE) end
  if want("j_pages") then multiPage("j_pages", "Johto", 80, 0, 55, 13) end
  local JOHTO = {
    { "j_dept2", 84, 5, 24, 5, "Up" }, { "j_dept3", 84, 6, 23, 5, "Up" }, { "j_dept4", 84, 7, 24, 5, "Up" },
    { "j_dept5", 84, 8, 23, 5, "Up" }, { "j_dept6", 84, 9, 24, 5, "Up" }, { "j_directory", 84, 4, 21, 5, "Up" },
    { "j_salon", 84, 27, 6, 19, "Up" }, { "j_departures", 88, 8, 8, 15, "Right" },
    { "j_safari_trail", 96, 6, 21, 28, "Up" }, { "j_new_bark", 75, 0, 10, 15, "Up" },
    { "j_olivine_port", 87, 0, 22, 53, "Up" }, { "j_pharmacy", 89, 0, 21, 52, "Up" },
    { "j_relaxation", 83, 5, 16, 46, "Up" },
  }
  for _, s in ipairs(JOHTO) do if want(s[1]) then earlyClose(s[1], s[2], s[3], s[4], s[5], s[6]) end end
  if want("j_ice_path") then icePath("j_ice_path") end
  if want("j_tv") then staysOpen("j_tv", "a TV", 77, 2, 2, 2, "Up") end
  if want("j_center_pc") then staysOpen("j_center_pc", "a Pokemon Center PC", 77, 0, 11, 2, "Up") end
  if want("j_house_pc") then staysOpen("j_house_pc", "a house PC", 76, 4, 1, 2, "Up") end
  if want("j_shelf") then staysOpen("j_shelf", "a shelf", 77, 0, 1, 2, "Up") end
  if want("j_vending") then staysOpen("j_vending", "a vending machine", 84, 5, 14, 6, "Up") end
  if want("j_hidden_item") then staysOpen("j_hidden_item", "a hidden item", 82, 4, 21, 25, "Up") end
  if want("j_berry_tree") then staysOpen("j_berry_tree", "a berry tree", 75, 2, 15, 12, "Up") end
  if want("j_clerk") then staysOpen("j_clerk", "a Mart clerk behind the counter", 77, 1, 4, 3, "Left") end

  -- Kanto: the rankings board's other caller, in Cerulean (not a signpost tile).
  if want("k_berry_crush") then rankingsBoard("k_berry_crush", 41, 4, 3, 2, "A") end

  F.check("no crash screen", not F.crashScreen())
  F.L(string.format("frames=%d", emu.framecount()))
  F.finish()
end)
