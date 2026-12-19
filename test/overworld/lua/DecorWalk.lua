-- Decor walk: read every sign and talk to every object on the maps that the map-decoration work
-- of PRs #870 to #982 touched, then walk each of the most-changed ones with seeded button noise.
--
-- Each map starts from a debug warp onto its first warp with a Lv100 party (Lapras leads with Surf
-- and Ice Beam) under a long Repel, every badge, the HM tools and the Mach Bike on Select.
--
-- Talk phase (every map): the walker reads the map header's sign events and the live object
-- events, plans a path over the live map grid to a tile each can be read from, faces it and
-- presses A. It logs the text the game showed ("TALK" lines) and takes a screenshot of the first
-- box. Checks: no crash screen, control comes back after every text, the player stands on a
-- passable block, and a shown follower stands next to the player.
--
-- Walk phase (the first PW_DECOR_TOP maps, default 30): PW_DECOR_MODE picks how. "walk" goes on
-- foot, "bike" mounts the Mach Bike first where the map allows it, and "surf" first walks to a
-- shore, starts Surf through the field prompt and wanders the water. A seeded noise source taps
-- A, B, Start, Select, L and R on every frame of the walk. The same field checks run after every
-- walk and map change. PW_DECOR_HOUR=<0..23> sets the game clock first (22 for night).
--
-- Old saves: PW_DECOR_STAGE=save (with PW_DECOR_ONLY naming one map, and PW_DECOR_AT=x,y for the
-- tile, PW_DECOR_VIA=x,y for a land tile to start Surf from) warps there, saves from the Start menu and ends, so the runner's Verify1.sav is a save
-- made standing on that map. Run that stage on the parent ROM with its own tree's runner, then
-- pass the save to the new ROM with PW_DECOR_STAGE=continue: it boots through Continue, checks
-- the field and the live objects (none shares a tile with the player or another object), reads
-- everything, leaves, comes back and reads everything again.
--
-- PW_DECOR_ONLY=<text> runs matching maps, PW_DECOR_LIST=<a,b,c> runs the named maps,
-- PW_DECOR_WARP=<id> enters by another warp, PW_DECOR_WARPS=<n> re-enters by warps 1 to n for
-- whatever the first entry could not reach, PW_DECOR_BASE=<n> reseeds, PW_DECOR_FRAMES=<n> sets the
-- walk's frame budget per map (default 3000), PW_DECOR_TALK=0 skips the talk phase and
-- PW_DECOR_FIRST / PW_DECOR_LAST bound the map indexes. The whole list needs the runner's
-- --env PW_MAX_FRAMES=900000.

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "DecorWalk")

local HUB_GROUP = 100
local ONLY = os.getenv("PW_DECOR_ONLY")
local MODE = os.getenv("PW_DECOR_MODE") or "walk"
local BASE = tonumber(os.getenv("PW_DECOR_BASE") or "") or 0xDEC0
local TOP = tonumber(os.getenv("PW_DECOR_TOP") or "") or 30
local FRAMES = tonumber(os.getenv("PW_DECOR_FRAMES") or "") or 3000
local TALK = os.getenv("PW_DECOR_TALK") ~= "0"
local STAGE = os.getenv("PW_DECOR_STAGE") or ""
local AT = os.getenv("PW_DECOR_AT")
local WARP = tonumber(os.getenv("PW_DECOR_WARP") or "") or 0
local WARPS = tonumber(os.getenv("PW_DECOR_WARPS") or "") or 0
local LIST = os.getenv("PW_DECOR_LIST")
local HOUR = tonumber(os.getenv("PW_DECOR_HOUR") or "")
local USM_ICO_SAVE = 7
local FIRST = tonumber(os.getenv("PW_DECOR_FIRST") or "") or 1
local LAST = tonumber(os.getenv("PW_DECOR_LAST") or "") or 9999
local OBJ_EVENT_ID_FOLLOWER = 0xFE
local VAR_REPEL_STEP_COUNT = 0x4021
local FLAG_SET_WALL_CLOCK = 0x51
local ITEM_MACH_BIKE = 707
local AVATAR_BIKES, AVATAR_SURFING = 0x06, 0x08
local MB_COUNTER = 128
local CONTEXT_RUNNING = 0
-- MB_POND_WATER, MB_INTERIOR_DEEP_WATER, MB_DEEP_WATER, MB_SOOTOPOLIS_DEEP_WATER, MB_OCEAN_WATER
local SURFABLE = { [16] = true, [17] = true, [18] = true, [20] = true, [21] = true }

local seed = BASE
local function rnd()
  seed = (seed * 1103515245 + 12345) & 0x7FFFFFFF
  return seed >> 8
end
local function seedFor(tag)
  local h = BASE & 0x7FFFFFFF
  for i = 1, #tag do h = ((h ~ tag:byte(i)) * 16777619) & 0x7FFFFFFF end
  return h
end

local SCRIPT_BUF = S.gStringVar4 + 960
local function runScript(bytes)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, 0)
  F.idle(20)
end
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end
local function addItem(id, qty) runScript({ 0x44, id & 0xFF, id >> 8, qty & 0xFF, qty >> 8, 0x02 }) end
local function setFlag(id) runScript({ 0x29, id & 0xFF, id >> 8, 0x02 }) end
local function setVar(id, v) local b = { 0x16 }; le16(b, id); le16(b, v); b[#b + 1] = 0x02; runScript(b) end
local function createMon(species, level, moves)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = 6
  le16(b, species); le16(b, level)
  if moves then
    le32(b, (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
    for k = 1, 4 do le16(b, moves[k] or 0) end
  else
    le32(b, 0)
  end
  b[#b + 1] = 0x02
  runScript(b)
end

-- A new game starts its own clock, so the runner's --rtc does not pick the time of day. Shift the
-- save's local-time offset so the game clock reads <hour>:30.
local function setClock(targetHour)
  local off = F.sb2() + S.SaveBlock2.localTimeOffset
  local h, m = F.rs8(S.gLocalTime + S.Time.hours), F.rs8(S.gLocalTime + S.Time.minutes)
  local deltaMin = ((h * 60 + m) - (targetHour * 60 + 30)) % (24 * 60)
  local newMin = F.rs8(off + S.Time.minutes) + (deltaMin % 60)
  local carry = 0
  if newMin >= 60 then newMin, carry = newMin - 60, 1 end
  F.w8(off + S.Time.minutes, newMin % 60)
  F.w8(off + S.Time.hours, (F.rs8(off + S.Time.hours) + (deltaMin // 60) + carry) % 24)
  F.w8(S.sHoursOverride, 0)
end

local function warp(g, m, w, tag)
  for _ = 1, 3 do
    if F.warpById(g, m, w, tag, runScript) then return true end
    for _ = 1, 6 do F.press("B", 2); F.idle(20) end
    local x0, y0 = F.pos()
    for _, d in ipairs({ "Down", "Left", "Up", "Right" }) do
      F.step(d)
      local x, y = F.pos()
      if x ~= x0 or y ~= y0 then break end
    end
  end
  return false
end

local function state()
  local x, y = F.pos()
  return string.format("cb2=%08X grp=%d map=%d (%d,%d) avatar=%02X", F.cb2(), F.grp(), F.mapn(), x, y, F.r8(S.gPlayerAvatar))
end
local function inBattle() return F.cb2() == (S.BattleMainCB2 & ~1) end
local function assistBattle(i)
  -- Keep the action cursor on FIGHT: left on BAG or RUN, an A mash never ends a trainer battle.
  F.w8(S.gActionSelectionCursor, 0)
  for b = 0, F.battlers() - 1 do
    local a = S.gBattleMons + b * S.BattlePokemon.size
    local hp = F.r16(a + S.BattlePokemon.hp)
    if b % 2 == 1 and hp > 1 and i % 60 == 0 then F.w16(a + S.BattlePokemon.hp, 1) end
    if b % 2 == 0 and hp > 0 then
      F.w16(a + S.BattlePokemon.hp, F.r16(a + S.BattlePokemon.maxHP))
      F.w8(a + S.BattlePokemon.pp, 15)
    end
  end
end
-- The clock viewer can return with the script waiting and field input unlocked.
-- Match ScriptContext_IsEnabled and ChaosWalk, which check for a running script.
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_RUNNING
end

local frame = 0
local function noisyFrame(dir)
  frame = frame + 1
  local t = {}
  -- In a battle only A: a stray direction parks the action cursor on RUN and the fight never ends.
  if inBattle() then
    assistBattle(frame)
    joypad.set((frame % 8 < 2) and { A = true } or {})
    emu.frameadvance()
    return
  end
  if dir then t[dir] = true end
  if rnd() % 1000 < 60 then t.A = true end
  if rnd() % 1000 < 50 then t.B = true end
  if rnd() % 1000 < 12 then t.Start = true end
  if rnd() % 1000 < 12 and MODE ~= "surf" then t.Select = true end
  if rnd() % 1000 < 12 then t.L = true end
  if rnd() % 1000 < 12 and not t.Start then t.R = true end
  if t.A and t.B and t.Start then t.Start = nil end
  joypad.set(t)
  emu.frameadvance()
end

local function grid()
  local w = F.r32(S.gBackupMapLayout + S.BackupMapLayout.width)
  local h = F.r32(S.gBackupMapLayout + S.BackupMapLayout.height)
  local p = F.r32(S.gBackupMapLayout + S.BackupMapLayout.map)
  return w, h, p
end
local function blockAt(x, y)
  local w, h, p = grid()
  if p < 0x02000000 or w <= 0 or x + 7 < 0 or y + 7 < 0 or x + 7 >= w or y + 7 >= h then return -1 end
  local block = F.r16(p + 2 * ((x + 7) + (y + 7) * w))
  -- MapGridGetCollisionAt blocks MAPGRID_UNDEFINED even though its collision bits are clear.
  if block == S.Metatiles.idMask then return -1 end
  return block
end
local function passable(x, y) local b = blockAt(x, y); return b >= 0 and ((b >> 10) & 3) == 0 end
local function behaviorAt(x, y)
  local b = blockAt(x, y)
  if b < 0 then return -1 end
  local id = b & S.Metatiles.idMask
  local layout = F.r32(S.gMapHeader + S.MapHeader.mapLayout)
  local split = (F.r8(layout + S.MapLayout.isFrlg) ~= 0 or F.r8(layout + S.MapLayout.isJohto) ~= 0)
    and S.Metatiles.inPrimaryFrlg or S.Metatiles.inPrimary
  local tileset = F.r32(layout + (id < split and S.MapLayout.primaryTileset or S.MapLayout.secondaryTileset))
  local attrs, n = F.r32(tileset + S.Tileset.metatileAttributes), id < split and id or id - split
  if (F.r8(tileset + S.Tileset.flags1) & S.Tileset.hasFrlgAttributesBit) ~= 0 then
    return F.r32(attrs + n * 4) & S.Metatiles.behaviorMaskFrlg
  end
  return F.r16(attrs + n * 2) & S.Metatiles.behaviorMask
end
local function water(x, y) return passable(x, y) and SURFABLE[behaviorAt(x, y)] == true end
local function land(x, y) return passable(x, y) and not SURFABLE[behaviorAt(x, y)] end
local function surfing() return (F.r8(S.gPlayerAvatar) & AVATAR_SURFING) ~= 0 end

local function warps()
  local ev = F.r32(S.gMapHeader + 4)
  local n, base = F.r8(ev + 1), F.r32(ev + 8)
  local t = {}
  for i = 0, n - 1 do
    local a = base + i * 8
    t[#t + 1] = { x = F.rs16(a), y = F.rs16(a + 2), id = i }
  end
  return t
end
-- Sign events only: kinds 0 to 4 name the side the player reads from; 7 and 8 are hidden items
-- and secret bases.
local function signs()
  local ev = F.r32(S.gMapHeader + 4)
  local n, base = F.r8(ev + 3), F.r32(ev + 16)
  local t = {}
  for i = 0, n - 1 do
    local a = base + i * 12
    local kind = F.r8(a + 5)
    if kind <= 4 then t[#t + 1] = { x = F.r16(a), y = F.r16(a + 2), kind = kind, what = "sign" .. i } end
  end
  return t
end
-- A door warp sits on a wall block: the debug warp and a warp arrival both stand the player on it.
local function onWarp(x, y)
  local ev = F.r32(S.gMapHeader + 4)
  local n, base = F.r8(ev + 1), F.r32(ev + 8)
  for i = 0, n - 1 do
    if F.rs16(base + i * 8) == x and F.rs16(base + i * 8 + 2) == y then return true end
  end
  return false
end
local function playerObj() return S.gObjectEvents + F.r8(S.gPlayerAvatar + 5) * S.ObjectEvent.stride end
local function objects()
  local t, me = {}, playerObj()
  for i = 0, 15 do
    local o = S.gObjectEvents + i * S.ObjectEvent.stride
    local id = F.r8(o + S.ObjectEvent.localId)
    if (F.r8(o) & 1) ~= 0 and o ~= me and id ~= OBJ_EVENT_ID_FOLLOWER then
      t[#t + 1] = { x = F.rs16(o + S.ObjectEvent.x) - 7, y = F.rs16(o + S.ObjectEvent.y) - 7, kind = 0, what = "obj" .. id, id = id }
    end
  end
  return t
end
-- Every object in the map header, spawned or not: an object far from the camera has no live slot
-- until the player walks near it.
local function templates()
  local ev = F.r32(S.gMapHeader + 4)
  local n, base = F.r8(ev), F.r32(ev + 4)
  local t = {}
  for i = 0, n - 1 do
    local a = base + i * 24
    if F.r8(a + 3) == 0 then
      t[#t + 1] = { x = F.rs16(a + 4), y = F.rs16(a + 6), kind = 0, what = "obj" .. F.r8(a), template = true }
    end
  end
  return t
end
local function objectOn(x, y)
  for _, o in ipairs(objects()) do if o.x == x and o.y == y then return true end end
  return false
end

local STEP = { Up = { 0, -1 }, Down = { 0, 1 }, Left = { -1, 0 }, Right = { 1, 0 } }
local ORDER = { "Up", "Down", "Left", "Right" }
local FACING = { Down = 1, Up = 2, Left = 3, Right = 4 }
local function facing(dir) return (F.r8(playerObj() + S.ObjectEvent.facing) & 0xF) == FACING[dir] end
-- ok(x, y) says which tiles the route may cross. Tiles holding an object are never crossed.
local function plan(tx, ty, ok)
  local w = grid()
  local sx, sy = F.pos()
  local blocked = {}
  for _, o in ipairs(objects()) do blocked[(o.y + 7) * w + (o.x + 7)] = true end
  local function key(x, y) return (y + 7) * w + (x + 7) end
  local prev, q, head = { [key(sx, sy)] = false }, { { sx, sy } }, 1
  while head <= #q and #q < 8000 do
    local x, y = q[head][1], q[head][2]; head = head + 1
    if x == tx and y == ty then
      local path, k = {}, key(x, y)
      while prev[k] do path[#path + 1] = prev[k].dir; k = prev[k].from end
      local r = {}
      for i = #path, 1, -1 do r[#r + 1] = path[i] end
      return r
    end
    for _, d in ipairs(ORDER) do
      local nx, ny = x + STEP[d][1], y + STEP[d][2]
      local k = key(nx, ny)
      if prev[k] == nil and blockAt(nx, ny) >= 0 and ok(nx, ny) and not blocked[k] then
        prev[k] = { from = key(x, y), dir = d }
        q[#q + 1] = { nx, ny }
      end
    end
  end
end

local function playTime()
  local sb2 = F.sb2()
  return F.r8(sb2 + 0x10) * 3600 + F.r8(sb2 + 0x11) * 60 + F.r8(sb2 + 0x12)
end

-- A Battle Net fight can require a replacement after a faint. B cannot cancel the
-- forced switch, and the usual A, B sequence closes Send Out before confirming it.
local PARTY_MENU_ACTION, PARTY_ACTION_SEND_OUT = 11, 1
local switchKey = F.forcedSwitchKeys()
local function needsReplacement()
  return F.cb2() == (S.CB2_UpdatePartyMenu & ~1) and F.r8(S.gPartyMenu + PARTY_MENU_ACTION) == PARTY_ACTION_SEND_OUT
end

-- Wait for the field, with B for anything left open and A once B has changed nothing.
local function settle(limit)
  local calm, still, last = 0, 0, ""
  for i = 1, limit or 6000 do
    if hasControl() then calm = calm + 1 else calm = 0 end
    if calm >= 40 then return true end
    if inBattle() then assistBattle(i) end
    local now = state()
    if now == last then still = still + 1 else still, last = 0, now end
    local k
    if inBattle() then k = (i % 8 < 2) and "A" or nil
    elseif needsReplacement() then
      if i % 30 == 0 then k = switchKey() end
    elseif not hasControl() and i % 30 < 2 then
      -- B closes most things. Once B has changed nothing for 90 frames, cycle Up, A, B, B. Up then A
      -- accepts prompts that open on NO. B still backs out if A opened a submenu.
      -- On the Trainer Card, B turns the card face up and another B closes it.
      -- An intervening A can keep flipping the card back over indefinitely.
      local onCard = F.cb2() == (S.CB2_TrainerCard & ~1)
      local cyc = { "Up", "A", "B", "B" }
      k = (still >= 90 and not onCard) and cyc[(i // 30) % 4 + 1] or "B"
    end
    joypad.set(k and { [k] = true } or {})
    emu.frameadvance()
  end
  return hasControl()
end

local issues, frozen = 0, false
local function fieldCheck(tag)
  if frozen or not hasControl() then return end
  local t0 = playTime()
  F.idle(70)
  if playTime() == t0 then
    F.idle(70)
    if playTime() == t0 then
      issues = issues + 1
      F.shot(tag .. "_frozen")
      F.check(tag .. ": the game keeps running", false, string.format("play time stuck at %d; %s", t0, state()))
      frozen = true
      return
    end
  end
  if not hasControl() then return end
  local x, y = F.pos()
  local b = blockAt(x, y)
  local p = playerObj()
  local px, py = F.rs16(p + S.ObjectEvent.x) - 7, F.rs16(p + S.ObjectEvent.y) - 7
  local where = string.format("%d/%d (%d,%d) block=%04X avatar=%02X", F.grp(), F.mapn(), x, y, b, F.r8(S.gPlayerAvatar))
  if px ~= x or py ~= y then
    issues = issues + 1
    F.check(tag .. ": the player object sits on the saved tile", false, string.format("obj (%d,%d) %s", px, py, where))
  end
  if ((b >> 10) & 3) ~= 0 and not onWarp(x, y) then
    issues = issues + 1
    F.shot(tag .. "_wall")
    F.check(tag .. ": the player stands on a passable block", false, where)
  end
  if surfing() and not SURFABLE[behaviorAt(x, y)] then
    issues = issues + 1
    F.shot(tag .. "_surf_on_land")
    F.check(tag .. ": a surfing player floats on water", false, string.format("behavior %d; %s", behaviorAt(x, y), where))
  end
end

-- Hold each step of the path with no other input. Returns true at the end of the path.
local function walkPath(path)
  local cur = F.grp() * 256 + F.mapn()
  for _, dir in ipairs(path) do
    local x0, y0 = F.pos()
    local moved = false
    for i = 1, 40 do
      if not F.ow() then settle(9000); return false end
      joypad.set({ [dir] = true }); emu.frameadvance()
      local nx, ny = F.pos()
      if nx ~= x0 or ny ~= y0 then moved = true; break end
    end
    if F.grp() * 256 + F.mapn() ~= cur or not moved then return false end
    for _ = 1, 14 do joypad.set({ [dir] = true }); emu.frameadvance() end
    F.idle(3)
    if not hasControl() then if not settle(9000) then return false end end
  end
  return true
end

local CH = {}
for i = 0, 9 do CH[0xA1 + i] = string.char(48 + i) end
for i = 0, 25 do CH[0xBB + i] = string.char(65 + i); CH[0xD5 + i] = string.char(97 + i) end
CH[0x00] = " "; CH[0xAB] = "!"; CH[0xAC] = "?"; CH[0xAD] = "."; CH[0xAE] = "-"; CH[0xB0] = "..."
CH[0xB1] = '"'; CH[0xB2] = '"'; CH[0xB3] = "'"; CH[0xB4] = "'"; CH[0xB8] = ","; CH[0xBA] = "/"
CH[0x1B] = "e"; CH[0xF0] = ":"; CH[0x2D] = "&"; CH[0x5C] = "("; CH[0x5D] = ")"; CH[0x2E] = "+"
CH[0xB7] = "$"; CH[0x5B] = "%"; CH[0x35] = "="; CH[0x36] = ";"
CH[0xFE] = " / "; CH[0xFA] = " // "; CH[0xFB] = " // "
local function shownText()
  local base, s, i = S.gStringVar4, {}, 0
  while i < 900 do
    local c = F.r8(base + i)
    if c == 0xFF then break end
    if c == 0xFC then
      local k = F.r8(base + i + 1)
      i = i + ((k == 0x04) and 4 or (k == 0x0B or k == 0x10) and 3 or (k == 0x07 or k == 0x09 or k == 0x0A or k == 0x0F or k >= 0x15) and 1 or 2)
    else
      s[#s + 1] = CH[c] or string.format("<%02X>", c)
    end
    i = i + 1
  end
  return (table.concat(s):gsub("%s+", " "))
end

-- Press A at what the player faces and page through whatever opens. A answers the first two
-- prompts, then B backs out of the rest (shops, move tutors, a card game).
local function read(tag, inContest)
  if hasControl() then F.w8(S.gStringVar4, 0xFF); F.press("A", 2) end
  local parts, last, opened, decline = {}, nil, false, false
  for i = 1, 5400 do
    local s = shownText()
    -- The walker warps in with six ordinary party members and no contest catches.
    -- Decline retirement. BugContestStartMenuRetire checks judging after a real catch.
    if inContest and s:find("ATTENDANT: Would you like to end", 1, true) then decline = true end
    if s ~= last then last = s; if #s > 0 and #parts < 12 then parts[#parts + 1] = s end end
    if not hasControl() then opened = true end
    if i == 130 and opened then F.shot(tag) end
    if i > 50 and hasControl() then if i <= 130 and opened then F.shot(tag) end; break end
    if inBattle() then
      assistBattle(i)
      joypad.set((i % 8 < 2) and { A = true } or {})
    elseif needsReplacement() then
      joypad.set(i % 24 == 0 and { [switchKey()] = true } or {})
    else
      -- Past 500 frames B backs out of menus; every fourth press is A, for a screen only A leaves.
      local back = decline or (i > 500 and (i // 24) % 4 ~= 0)
      joypad.set((i > 130 and i % 24 == 0) and { [back and "B" or "A"] = true } or {})
    end
    emu.frameadvance()
  end
  F.idle(10)
  return opened, table.concat(parts, " | "), decline
end

local STAND = {
  [0] = { { 0, 1, "Up" }, { 0, -1, "Down" }, { -1, 0, "Right" }, { 1, 0, "Left" } },
  [1] = { { 0, 1, "Up" } }, [2] = { { 0, -1, "Down" } }, [3] = { { -1, 0, "Right" } }, [4] = { { 1, 0, "Left" } },
}
-- A moving object can leave its tile while we cross the room. A follower or a different
-- visitor can then answer in its place. Signs stay fixed, even when an object passes by.
local function liveTarget(t)
  if not t.id and not t.template then return t end
  for _, o in ipairs(objects()) do
    if o.what == t.what then return o end
  end
end

-- done collects what was read, so a second call from another warp tries only the rest. Returns
-- how many targets it could not reach.
local function talkAll(tag, g, m, done)
  done = done or {}
  local tried, silent, unreached, absent, count = {}, 0, 0, 0, 0
  local function ok(x, y) return land(x, y) end
  local function onMap() return F.grp() == g and F.mapn() == m end
  local function restoreMap()
    if not onMap() or not hasControl() then settle(3000) end
    if onMap() or warp(g, m, WARP, tag) then return true end
    F.check(tag .. ": warped back in", false, state())
    return false
  end
  for round = 1, 3 do
    -- The last step of the previous round can cross a connection. Read the
    -- header only after returning, since local IDs repeat on adjacent maps.
    if not restoreMap() then return 0 end
    local list = signs()
    for _, o in ipairs(objects()) do list[#list + 1] = o end
    for _, o in ipairs(templates()) do list[#list + 1] = o end
    local fresh = 0
    for _, entry in ipairs(list) do
      if not done[entry.what] and not tried[entry.what] and not frozen then
        tried[entry.what] = true; fresh = fresh + 1
        if not restoreMap() then return 0 end
        local t = liveTarget(entry) or entry
        local reached, retry = false, false
        for _, s in ipairs(STAND[t.kind]) do
          local sx, sy = t.x + s[1], t.y + s[2]
          -- The game checks one tile beyond an empty counter for a clerk.
          -- Sign events still require the player to stand next to the sign.
          if (t.id or t.template) and behaviorAt(sx, sy) == MB_COUNTER and not objectOn(sx, sy) then
            sx, sy = sx + s[1], sy + s[2]
          end
          local px, py = F.pos()
          local path = (px == sx and py == sy) and {} or (ok(sx, sy) and not objectOn(sx, sy)) and plan(sx, sy, ok) or nil
          if path and #path < 400 and walkPath(path) then
            px, py = F.pos()
            if px == sx and py == sy and onMap() and hasControl() then
              if not facing(s[3]) then
                joypad.set({ [s[3]] = true }); emu.frameadvance(); joypad.set({ [s[3]] = true }); emu.frameadvance()
                F.idle(16)
                -- Turning can start a door warp before A is pressed. Only a sign
                -- that opened on contact can already be running its own script.
                local readingSign = not t.id and not t.template and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_RUNNING
                if not onMap() or (not hasControl() and not readingSign) then break end
                px, py = F.pos()
                if px ~= sx or py ~= sy or not facing(s[3]) then break end
              end
              local now = liveTarget(t)
              if not now then
                F.L(string.format("  ABSENT %s %s (%d,%d)", tag, t.what, t.x, t.y))
                absent = absent + 1; done[t.what] = true; reached = true
                break
              elseif now.x ~= t.x or now.y ~= t.y then
                retry = round < 3
                break
              end
              local label = string.format("%s_%s_%d_%d", tag, t.what, t.x, t.y)
              local opened, text, declined = read(label, tag == "NationalPark_BugContest")
              count = count + 1
              if not opened then silent = silent + 1 end
              F.L(string.format("  TALK %s %s (%d,%d) from (%d,%d) %s opened=%s: %s", tag, t.what, t.x, t.y, sx, sy, s[3], tostring(opened), text))
              if F.reportCrash(label) then F.check(label .. ": no crash", false, state()); frozen = true; return end
              local back = settle(9000)
              if declined then
                F.check(label .. ": declined retirement", text:find("Enjoy the Contest!", 1, true) ~= nil, text)
                if back then F.shot(label .. "_back") end
              end
              if not back then F.shot(label .. "_stuck") end
              F.check(label .. ": control returns", back, state())
              if not back then frozen = true; return end
              fieldCheck(label)
              reached = true; done[t.what] = true
              break
            end
          end
          if not onMap() then break end
        end
        if retry then
          tried[t.what] = nil
        elseif not reached then
          unreached = unreached + 1
          F.L(string.format("  UNREACHED %s %s (%d,%d) kind=%d from (%d,%d)", tag, t.what, t.x, t.y, t.kind, F.pos()))
        end
      end
    end
    if fresh == 0 then break end
  end
  F.L(string.format("  talk %s: %d read, %d silent, %d absent, %d unreached", tag, count, silent, absent, unreached))
  return unreached
end

local function startSurf(tag)
  local function ok(x, y) return land(x, y) end
  local w, h = grid()
  local sx, sy = F.pos()
  local best
  for y = 0, h - 15 do
    for x = 0, w - 15 do
      if land(x, y) and not objectOn(x, y) then
        for _, d in ipairs(ORDER) do
          if water(x + STEP[d][1], y + STEP[d][2]) then
            local dist = math.abs(x - sx) + math.abs(y - sy)
            if not best or dist < best.dist then best = { x = x, y = y, dir = d, dist = dist } end
          end
        end
      end
    end
  end
  if not best then F.L("  surf " .. tag .. ": no shore on this map"); return false end
  local path = plan(best.x, best.y, ok)
  if not path or not walkPath(path) then F.L(string.format("  surf %s: shore (%d,%d) not reached", tag, best.x, best.y)); return false end
  if (F.r8(playerObj() + S.ObjectEvent.facing) & 0xF) ~= FACING[best.dir] then
    joypad.set({ [best.dir] = true }); emu.frameadvance(); joypad.set({ [best.dir] = true }); emu.frameadvance()
    F.idle(16)
  end
  F.press("A", 2)
  for i = 1, 900 do
    if surfing() and hasControl() then break end
    joypad.set((i % 20 == 0) and { A = true } or {})
    emu.frameadvance()
  end
  F.idle(30)
  F.L(string.format("  surf %s: from (%d,%d) %s surfing=%s", tag, best.x, best.y, best.dir, tostring(surfing())))
  return surfing()
end

local function walkPhase(tag)
  local startIssues, start = issues, frame
  local cur = F.grp() * 256 + F.mapn()
  local maps, crashed = { string.format("%d/%d", F.grp(), F.mapn()) }, false
  if MODE == "bike" then
    joypad.set({ Select = true }); emu.frameadvance(); joypad.set({ Select = true }); emu.frameadvance()
    settle(600)
    F.L(string.format("  bike %s: avatar=%02X", tag, F.r8(S.gPlayerAvatar)))
  elseif MODE == "surf" then
    if not startSurf(tag) then return end
  end
  F.shot(tag .. "_" .. MODE)
  while frame - start < FRAMES and not frozen do
    if F.reportCrash(tag) then crashed = true; break end
    if not F.ow() then
      noisyFrame(nil)
    else
      local x, y = F.pos()
      local onWater = surfing()
      local function ok(nx, ny) if onWater then return passable(nx, ny) end return land(nx, ny) end
      local cands = {}
      if not onWater then
        for _, wp in ipairs(warps()) do if wp.x ~= x or wp.y ~= y then cands[#cands + 1] = wp end end
      end
      if #cands == 0 or rnd() % 3 ~= 0 then
        local gw, gh = grid()
        for _ = 1, 40 do
          local tx, ty = rnd() % (gw - 14), rnd() % (gh - 14)
          if ok(tx, ty) and (not onWater or rnd() % 4 == 0 or water(tx, ty)) then cands = { { x = tx, y = ty } }; break end
        end
      end
      local target = #cands > 0 and cands[rnd() % #cands + 1] or nil
      local path = target and plan(target.x, target.y, function(nx, ny) return ok(nx, ny) or (nx == target.x and ny == target.y) end) or nil
      if not path then
        for _ = 1, 20 do noisyFrame(ORDER[rnd() % 4 + 1]) end
      else
        for _, dir in ipairs(path) do
          local x0, y0 = F.pos()
          local moved = false
          for _ = 1, 24 do
            noisyFrame(dir)
            if F.grp() * 256 + F.mapn() ~= cur then break end
            local nx, ny = F.pos()
            if nx ~= x0 or ny ~= y0 then moved = true; break end
          end
          if F.grp() * 256 + F.mapn() ~= cur or not moved then break end
          for _ = 1, 10 do noisyFrame(dir) end
        end
        if F.grp() * 256 + F.mapn() == cur then
          for _ = 1, 300 do if hasControl() then break end noisyFrame(nil) end
          fieldCheck(tag .. " " .. MODE)
        end
      end
    end
    local now = F.grp() * 256 + F.mapn()
    if now ~= cur then
      cur = now
      maps[#maps + 1] = string.format("%d/%d", F.grp(), F.mapn())
      for _ = 1, 600 do if hasControl() then break end noisyFrame(nil) end
      fieldCheck(tag .. " " .. MODE .. " hop")
      if #maps > 4 then break end
    end
  end
  F.L("  maps " .. table.concat(maps, " ") .. string.format(" frames=%d", frame - start))
  F.check(tag .. ": no crash", not crashed, state())
  if frozen then return end
  F.check(tag .. ": no field invariant broke", issues == startIssues, (issues - startIssues) .. " issue(s)")
  local back = settle(30000)
  if not back then F.shot(tag .. "_stuck") end
  F.check(tag .. ": back to the field", back, state())
  F.shot(tag .. "_" .. MODE .. "_end")
end

local function driveSave()
  F.w16(S.gSaveAttemptStatus, 0xFFFF)
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_SAVE) then return "noicon" end
  for i = 1, 3000 do
    if F.r16(S.gSaveAttemptStatus) ~= 0xFFFF then
      F.idle(30)
      for _ = 1, 6 do F.press("B", 2); F.idle(20) end
      return F.r16(S.gSaveAttemptStatus) == 1 and "done" or "failed"
    end
    if i % 20 == 1 then joypad.set({ A = true }) else joypad.set({}) end
    emu.frameadvance()
  end
  return "timeout"
end

-- Live objects after a Continue: none on the player's tile, no two on one tile.
local function objectCheck(tag)
  local x, y = F.pos()
  local seen, parts = {}, {}
  for _, o in ipairs(objects()) do
    local k = o.x .. "," .. o.y
    parts[#parts + 1] = string.format("%s@(%d,%d)", o.what, o.x, o.y)
    F.check(string.format("%s: %s is not on the player's tile", tag, o.what), o.x ~= x or o.y ~= y, k)
    F.check(string.format("%s: %s has its tile to itself", tag, o.what), seen[k] == nil, k .. " also holds " .. tostring(seen[k]))
    seen[k] = o.what
  end
  F.L(string.format("  objects %s: player (%d,%d) %s", tag, x, y, table.concat(parts, " ")))
end

-- The maps PRs #870 to #982 changed, most-changed first: { name, group, number }.
local MAPS = {
  { "GoldenrodCity_GameCorner", 84, 12 },
  { "NewBarkTown_PlayersHouse_1F", 76, 3 },
  { "IcePath_B1F", 94, 8 },
  { "ViridianForest_Frlg", 35, 0 },
  { "SSTidalRooms", 25, 43 },
  { "PewterCity_Museum_1F_Frlg", 40, 0 },
  { "Route23_Frlg", 37, 42 },
  { "CinnabarIsland_Frlg", 37, 8 },
  { "GoldenrodCity_RadioTower_1F", 84, 18 },
  { "AlteringCave", 24, 106 },
  { "SevenIsland_TanobyRuins_Frlg", 37, 61 },
  { "Route32", 75, 5 },
  { "OlivineCity_PortInside", 88, 8 },
  { "Route31", 75, 4 },
  { "Route30", 75, 3 },
  { "GoldenrodCity_UndergroundTunnel", 84, 27 },
  { "Route123_BerryMastersHouse", 31, 0 },
  { "SafariZone_Low_Mid", 96, 6 },
  { "SlateportCity_PokemonFanClub", 9, 6 },
  { "MauvilleCity_House2", 10, 4 },
  { "OneIsland_KindleRoad_EmberSpa_Frlg", 36, 57 },
  { "RuinsOfAlph_Lab", 79, 3 },
  { "MahoganyHideout_B1F", 92, 13 },
  { "IcePath_B2F", 94, 9 },
  { "SeafoamIslands_B4F_Frlg", 35, 87 },
  { "RustboroCity_DevonCorp_2F", 11, 1 },
  { "FiveIsland_ResortGorgeous_House_Frlg", 71, 0 },
  { "SafariZone_South", 26, 3 },
  { "VermilionCity_Frlg", 37, 5 },
  { "LilycoveCity_LilycoveMuseum_2F", 13, 3 },
  { "CianwoodHouse3", 90, 3 },
  { "LakeOfRage_House2", 92, 8 },
  { "Route39", 85, 2 },
  { "EcruteakCity_Theater", 86, 7 },
  { "PacifidlogTown_House5", 7, 1 },
  { "Route119_WeatherInstitute_2F", 32, 1 },
  { "OldaleTown", 0, 10 },
  { "DragonsDen_Shrine", 94, 14 },
  { "MtPyre_Summit", 24, 22 },
  { "VioletCity_TrainerSchool", 78, 5 },
  { "GoldenrodCity_TrainStation", 84, 23 },
  { "GoldenrodCity_BillsHouse", 84, 1 },
  { "SilphCo_7F_Frlg", 35, 53 },
  { "Route104_PrettyPetalFlowerShop", 17, 1 },
  { "IlexForest", 80, 3 },
  { "LavenderTown_House1_Frlg", 42, 3 },
  { "GoldenrodCity_DepartmentStoreBasement", 84, 2 },
  { "PalletTown_RivalsHouse_Frlg", 38, 2 },
  { "DewfordTown_Hall", 3, 4 },
  { "Route111", 0, 26 },
  { "LilycoveCity_DepartmentStore_1F", 13, 16 },
  { "SSAqua_1F", 95, 0 },
  { "TwoIsland_CapeBrink_House_Frlg", 72, 0 },
  { "JohtoRoute23", 99, 11 },
  { "Route110_TrickHousePuzzle2", 29, 4 },
  { "OlivineCity_Lighthouse", 88, 5 },
  { "PetalburgCity_Gym", 8, 1 },
  { "CeruleanCity_BikeShop_Frlg", 41, 6 },
  { "ThreeIsland_BerryForest_Frlg", 35, 109 },
  { "FallarborTown_CozmosHouse", 5, 6 },
  { "CinnabarIsland_PokemonLab_ExperimentRoom_Frlg", 46, 4 },
  { "NewBarkTown_Lab", 76, 0 },
  { "SaffronCity_CopycatsHouse_2F_Frlg", 48, 1 },
  { "UnionCave_1F", 82, 2 },
  { "PewterCity_Museum_2F_Frlg", 40, 1 },
  { "ThreeIsland_DunsparceTunnel_Frlg", 36, 34 },
  { "SproutTower_3F", 78, 8 },
  { "BurnedTower_B1F", 86, 11 },
  { "FortreeCity", 0, 4 },
  { "PalletTown_ProfessorOaksLab_Frlg", 38, 3 },
  { "SlateportCity_SternsShipyard_1F", 9, 0 },
  { "MossdeepCity_SpaceCenter_1F", 14, 9 },
  { "CeladonCity_DepartmentStore_Roof_Frlg", 44, 5 },
  { "NationalPark_BugContest", 83, 5 },
  { "SixIsland_WaterPath_House1_Frlg", 73, 0 },
  { "SSTidalCorridor", 25, 41 },
  { "FourIsland_IcefallCave_Back_Frlg", 35, 113 },
  { "Route25_SeaCottage_Frlg", 62, 0 },
  { "FuchsiaCity_Frlg", 37, 7 },
  { "OlivineCity", 87, 0 },
  { "AbandonedShip_HiddenFloorCorridors", 24, 65 },
  { "BattleFrontier_ExchangeServiceCorner", 26, 42 },
  { "CianwoodCity", 89, 0 },
  { "LavaridgeTown", 0, 12 },
  { "LilycoveCity_ContestLobby", 13, 4 },
  { "MauvilleCity_GameCorner", 10, 3 },
  { "MeteorFalls_B1F_2R", 24, 3 },
  { "RegionHub", 100, 0 },
  { "Route104_PrototypePrettyPetalFlowerShop", 27, 1 },
  { "Route110", 0, 25 },
  { "Route113", 0, 28 },
  { "Route34_DayCare", 81, 5 },
  { "RuinsOfAlph_Outside", 75, 7 },
  { "Underwater_SealedChamber", 24, 70 },
  { "WhirlIslands_Descent", 88, 15 },
  { "CinnabarIsland_PokemonLab_Entrance_Frlg", 46, 1 },
  { "MossdeepCity", 0, 6 },
  { "DesertUnderpass", 24, 98 },
  { "NewMauville_Inside", 24, 53 },
  { "RocketHideout_B4F_Frlg", 35, 45 },
  { "TwoIsland_Frlg", 37, 13 },
  { "SixIsland_AlteringCave_Frlg", 35, 122 },
  { "SootopolisCity_LotadAndSeedotHouse", 15, 12 },
  { "LittlerootTown_ProfessorBirchsLab", 1, 4 },
  { "PetalburgWoods", 24, 11 },
  { "ShoalCave_LowTideEntranceRoom", 24, 46 },
  { "SafariZone_Southwest", 26, 2 },
  { "AzaleaTown_KurtsHouse", 81, 2 },
  { "VermilionCity_PortInside", 43, 2 },
  { "Route15_WestEntrance_2F_Frlg", 58, 1 },
  { "SSAnne_Exterior_Frlg", 35, 4 },
  { "SevenIsland_SevaultCanyon_House_Frlg", 74, 0 },
  { "SevenIsland_TrainerTower_Frlg", 37, 58 },
  { "UnionCave_B2F", 82, 4 },
  { "Route20_Frlg", 37, 38 },
  { "SafariZone_Center_Frlg", 35, 63 },
  { "JaggedPass", 24, 13 },
  { "Route12_FishingHouse_Frlg", 57, 2 },
  { "SafariZone_North_Frlg", 35, 65 },
  { "BattleFrontier_BattlePikeThreePathRoom", 26, 36 },
  { "BlackthornCity", 93, 0 },
  { "SafariZone_East_Frlg", 35, 64 },
  { "SafariZone_West_Frlg", 35, 66 },
  { "MtMoon_B2F_Frlg", 35, 3 },
  { "MirageTower_4F", 24, 97 },
  { "FallarborTown", 0, 13 },
  { "Route39_FarmHouse", 86, 9 },
}

F.run(function()
  if STAGE == "continue" then
    local l
    for _, m in ipairs(MAPS) do if ONLY and m[1]:find(ONLY, 1, true) then l = m; break end end
    if not l or not F.boot(l[2], true) then F.check("Continue lands on the saved map", false, state()); F.finish(); return end
    local tag = l[1]
    F.idle(120)
    F.shot(tag .. "_continue")
    F.check(tag .. ": Continue lands on the saved map", F.grp() == l[2] and F.mapn() == l[3], state())
    local back = settle(3000)
    F.check(tag .. ": control after Continue", back, state())
    local x, y = F.pos()
    local free = false
    for _, d in ipairs(ORDER) do if passable(x + STEP[d][1], y + STEP[d][2]) then free = true end end
    F.check(tag .. ": the player can step off the saved tile", free, state())
    fieldCheck(tag .. " continue")
    objectCheck(tag .. " continue")
    talkAll(tag, l[2], l[3])
    F.shot(tag .. "_continue_talked")
    local other = (l[2] == 100) and { 0, 0 } or { 100, 0 }
    if F.check(tag .. ": warp away", warp(other[1], other[2], 0, tag .. " away")) and F.check(tag .. ": warp back", warp(l[2], l[3], WARP, tag)) then
      settle(3000)
      F.shot(tag .. "_reentered")
      fieldCheck(tag .. " re-entry")
      objectCheck(tag .. " re-entry")
      talkAll(tag, l[2], l[3])
    end
    F.check("no crash screen", not F.crashScreen())
    F.finish()
    return
  end
  if not F.boot(HUB_GROUP) then F.check("boot to the hub", false); F.finish(); return end
  for i = 0, 7 do setFlag(0x94F + i); setFlag(0xA40 + 0x0B + i); setFlag(0x6000 + 0x3F8 + i) end
  -- The region intros set the clock before the player can reach Kurt's house.
  -- Otherwise its wall clock runs the Littleroot bedroom scene in the wrong room.
  setFlag(FLAG_SET_WALL_CLOCK)
  for id = 875, 880 do addItem(id, 1) end
  addItem(ITEM_MACH_BIKE, 1)
  -- Ice Beam leads: a foe that Traces Water Absorb heals from Surf and an A mash never wins.
  createMon(131, 100, { 58, 57, 0, 0 })
  for _, sp in ipairs({ 130, 18, 68, 63, 260 }) do createMon(sp, 100) end
  F.check("party of six", F.r8(S.gPartiesCount) == 6, "n=" .. F.r8(S.gPartiesCount))
  F.w16(F.sb1() + S.SaveBlock1.registeredItem, ITEM_MACH_BIKE)
  if HOUR then
    setClock(HOUR)
    F.idle(120)
    F.L(string.format("clock set to %02d:%02d", F.rs8(S.gLocalTime + S.Time.hours), F.rs8(S.gLocalTime + S.Time.minutes)))
  end

  for i, l in ipairs(MAPS) do
    local tag = l[1]
    if not frozen and i >= FIRST and i <= LAST and (not ONLY or tag:find(ONLY, 1, true))
      and (not LIST or ("," .. LIST .. ","):find("," .. tag .. ",", 1, true)) then
      seed = seedFor(tag)
      F.L(string.format("== %d %s (%d/%d) == mode=%s seed=%d", i, tag, l[2], l[3], MODE, seed))
      if not warp(l[2], l[3], WARP, tag) then
        F.check(tag .. ": warped in", false, state())
      else
        setVar(VAR_REPEL_STEP_COUNT, 0x7FFF)
        settle(3000)
        F.shot(tag .. "_arrive")
        fieldCheck(tag .. " arrival")
        if STAGE == "save" then
          if AT then
            local ax, ay = AT:match("(%-?%d+),(%-?%d+)")
            ax, ay = tonumber(ax), tonumber(ay)
            local path = plan(ax, ay, function(nx, ny) return passable(nx, ny) end)
            local via = os.getenv("PW_DECOR_VIA")
            if via then
              local vx, vy = via:match("(%-?%d+),(%-?%d+)")
              local vp = plan(tonumber(vx), tonumber(vy), function(nx, ny) return land(nx, ny) end)
              F.check(tag .. ": walked to the shore tile", vp ~= nil and walkPath(vp), state())
            end
            if MODE == "surf" then startSurf(tag); path = plan(ax, ay, function(nx, ny) return passable(nx, ny) and (blockAt(nx, ny) >> 12) == 1 end) end
            F.L("  save path: " .. (path and table.concat(path, " ") or "none"))
            F.check(tag .. ": walked to the save tile", path ~= nil and walkPath(path), state())
          end
          F.shot(tag .. "_save_tile")
          local r = driveSave()
          F.check(tag .. ": saved from the Start menu", r == "done", r .. " " .. state())
          F.finish()
          return
        end
        if TALK then
          local done = {}
          local n = math.min(#warps() - 1, WARPS)
          local left = talkAll(tag, l[2], l[3], done)
          local other = (l[2] == 100) and { 0, 0 } or { 100, 0 }
          for w = 1, n do
            if left == 0 or frozen then break end
            local entry = tag .. " warp " .. w
            local reached = warp(other[1], other[2], 0, tag .. " out") and warp(l[2], l[3], w, entry)
            if not F.check(entry .. ": reached the requested entrance", reached, state()) then break end
            settle(3000)
            left = talkAll(tag, l[2], l[3], done)
          end
        end
        if i <= TOP and not frozen then
          if F.grp() ~= l[2] or F.mapn() ~= l[3] then warp(l[2], l[3], WARP, tag) end
          settle(3000)
          walkPhase(tag)
        end
      end
    end
  end
  F.finish()
end)
