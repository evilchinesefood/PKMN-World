-- Getting an item in each region: a ball on the ground, a TM ball, a hidden item, an NPC gift and a
-- Berry tree, in Kanto, Johto and Hoenn, and the Kanto Safari Zone's 30 Safari Balls.
--
-- A warp reaches each spot; the pickup, the talk and every answer are real input. Every text the
-- box shows is logged with the fanfare that played, and each scene must:
--   * play the fanfare its kind of item plays everywhere else (the item, TM or Berry fanfare);
--   * end on "<player> put away the <item> in the <pocket> POCKET." (a Berry tree says "the BAG's
--     BERRIES POCKET"), naming the item exactly as the line before it did, plural for two or more;
--   * name the pocket the Bag shows (swsh_item_menu.c's sPocketNamesStringsTable, in capitals);
--   * name the move on a TM found on the ground or hidden;
--   * show the item's description header (src/overworld.c reflows the Bag's lines into it) with
--     single spaces only.
--   * name the move on a TM or HM an NPC gives through the shared obtain script (#1205, the owner
--     chose "Obtained the TM05 Roar!"): the Route 32 and Route 104 TM gifts, the Rustboro HM01
--     gift and the Celadon Game Corner's TM13 prize (a `giveitem VAR_TEMP_1` among item prizes).
-- With every TM pocket slot taken, the Route 104 giver says the BAG is full and prints no obtained
-- line. A Kanto gift that prints its own line names the TM and its move too, read exactly: a gym
-- leader's `giveitem_msg` (Brock's TM39), the Cerulean grunt's "recovered", an NPC's (the Route 12
-- gate girl's TM27, Mr. Psychic's TM29) and the Celadon roof girl's, which buffers the TM it trades
-- for a drink. Kanto's HM gifts use the shared line (Route 16's HM02). The Trainer Hill owner's
-- prize prints the obtained line itself, so its TM11 is checked too.
--
-- --case-name ObtainItemLinesRegions_kanto (or _johto, _hoenn) runs one region.
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "ObtainItemLinesRegions")

local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local CHAR_PROMPT_SCROLL, CHAR_PROMPT_CLEAR = 0xFA, 0xFB
local GROUP = (os.getenv("PW_CASE_NAME") or ""):lower()

local MUS_LEVEL_UP, MUS_OBTAIN_ITEM, MUS_OBTAIN_TMHM, MUS_OBTAIN_BERRY = 367, 370, 372, 387
local SONG_NAMES = { [367] = "MUS_LEVEL_UP", [370] = "MUS_OBTAIN_ITEM", [372] = "MUS_OBTAIN_TMHM",
                     [387] = "MUS_OBTAIN_BERRY", [530] = "MUS_RG_OBTAIN_KEY_ITEM" }
-- The Bag's pocket names (swsh_item_menu.c), compared in capitals.
local BAG = { items = "ITEMS", balls = "POKE BALLS", tms = "TMS & HMS", berries = "BERRIES", keys = "KEY ITEMS" }

local ITEM_COIN_CASE, ITEM_TM01, ITEM_TM09, ITEM_TM65, ITEM_FRESH_WATER = 718, 582, 590, 646, 35
local POCKET_TM_HM = 2
local TRAINER_TEAM_ROCKET_GRUNT_5, TRAINER_LEADER_BROCK = 1351, 1410
local VAR_MAP_SCENE_CERULEAN_CITY_ROCKET, FLAG_HOENN_CHAMPION, ITEM_TM11 = 0xA056, 0xA4A, 592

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
local function additem(id, n) local b = { 0x44 }; le16(b, id); le16(b, n); b[#b + 1] = 0x02; runScript(b) end
local function addcoins(n) local b = { 0xB4 }; le16(b, n); b[#b + 1] = 0x02; runScript(b) end
local function setflag(id) local b = { 0x29 }; le16(b, id); b[#b + 1] = 0x02; runScript(b) end
local function settrainerflag(id) local b = { 0x61 }; le16(b, id); b[#b + 1] = 0x02; runScript(b) end
local function setvar(id, v) local b = { 0x16 }; le16(b, id); le16(b, v); b[#b + 1] = 0x02; runScript(b) end
local function key16() return F.r32(F.sb2() + S.SaveBlock2.encryptionKey) & 0xFFFF end
local function pocketPtr(p) return F.r32(S.gBagPockets + p * S.BagPocket.stride) end
local function setSlot(p, slot, id, n) local a = pocketPtr(p) + slot * 4; F.w16(a, id); F.w16(a + 2, n ~ key16()) end
local function qty(p, id)
  local a, n = pocketPtr(p), 0
  for slot = 0, F.pocketCap(p) - 1 do
    if F.r16(a + slot * 4) == id then n = n + (F.r16(a + slot * 4 + 2) ~ key16()) end
  end
  return n
end
local function giveParty()
  F.dbg(); F.idle(40); F.sel(2); F.idle(40)
  for _ = 1, 9 do F.press("Down", 2); F.idle(12) end
  F.press("A", 2); F.idle(180); F.bOut(6); F.idle(60)
end

-- ---- walking to an NPC: BFS over the live collision grid and the live objects --------------------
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
    for _, d in ipairs({ { 0, 1, "Up" }, { -1, 0, "Right" }, { 1, 0, "Left" }, { 0, -1, "Down" } }) do
      local ax, ay = target.x + d[1], target.y + d[2]
      if not blocked(ax, ay) and walkTo(ax, ay) then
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

-- ---- what the box says and what plays ------------------------------------------------------------
local CH = {}
for i = 0, 9 do CH[0xA1 + i] = string.char(48 + i) end
for i = 0, 25 do CH[0xBB + i] = string.char(65 + i); CH[0xD5 + i] = string.char(97 + i) end
CH[0x00] = " "; CH[0xAB] = "!"; CH[0xAC] = "?"; CH[0xAD] = "."; CH[0xB4] = "'"; CH[0xB8] = ","
CH[0x1B] = "é"; CH[0x2D] = "&"; CH[0xB0] = "..."; CH[0xF0] = ":"; CH[0xAE] = "-"; CH[0xBA] = "/"
CH[0xFE] = " "; CH[0xFA] = " "; CH[0xFB] = " "
local function shownText()
  local s = {}
  for i = 0, 239 do
    local c = F.r8(S.gStringVar4 + i)
    if c == 0xFF then break end
    if c == 0xFC then break end
    s[#s + 1] = CH[c] or "?"
  end
  return (table.concat(s):gsub("  +", " "):gsub(" $", ""))
end
-- The header's text (gStringVar1 while the put-away line is up), with its line breaks as "/", and
-- whether it holds a doubled space or a space beside a line break.
local function headerText()
  local s, doubled, prev = {}, false, nil
  for i = 0, 199 do
    local c = F.r8(S.gStringVar1 + i)
    if c == 0xFF then break end
    if prev and (c == 0x00 or c == 0xFE) and (prev == 0x00 or prev == 0xFE) then doubled = true end
    s[#s + 1] = c == 0xFE and "/" or CH[c] or "?"
    prev = c
  end
  return table.concat(s), doubled
end
local function playerName()
  local t = {}
  for i = 0, 7 do
    local c = F.r8(F.sb2() + S.SaveBlock2.playerName + i)
    if c == 0xFF then break end
    t[#t + 1] = CH[c] or "?"
  end
  return table.concat(t)
end
local function songHeader(id) return F.r32(S.gSongTable + id * 8) end
-- A fanfare starts on whichever player gSongTable gives it, so every player is watched.
local PLAYERS = {}
for _, n in ipairs({ "gMPlayInfo_BGM", "gMPlayInfo_SE1", "gMPlayInfo_SE2", "gMPlayInfo_SE3" }) do
  if S[n] then PLAYERS[#PLAYERS + 1] = S[n] end
end
local function songName(header)
  for id, name in pairs(SONG_NAMES) do if songHeader(id) == header then return name end end
  return string.format("0x%08X", header)
end
local function printer()
  local p = F.r32(S.sFirstTextPrinter)
  if p < 0x02000000 or p >= 0x02040000 then return nil end
  return p
end

-- Start the scene and answer every wait with A (Yes on a question). Returns the texts in order and
-- the songs that started on the BGM player while it ran.
local function scene(tag, start)
  F.w8(S.gStringVar4, 0xFF)
  local heads = {}
  for i, p in ipairs(PLAYERS) do heads[i] = F.r32(p) end
  start()
  local started = false
  for _ = 1, 120 do F.idle(1); if not hasControl() then started = true; break end end
  F.check(tag .. ": the box opens", started, where())
  local texts, songs, seen = {}, {}, {}
  local header = nil
  local lastText = ""
  local still, lastPtr, free, shots = 0, 0, 0, 0
  local lineShot = {}
  for _ = 1, 20000 do
    if F.reportCrash(tag) or not started then break end
    if hasControl() then free = free + 1 else free = 0 end
    if free >= 90 then break end
    F.idle(1)
    local t = shownText()
    if t ~= lastText and #t > 0 then
      lastText = t
      if not seen[t] then seen[t] = true; texts[#texts + 1] = t; F.L(string.format("  %s text %d: %s", tag, #texts, t)) end
      if not header and t:find("put away the", 1, true) then
        local h, doubled = headerText()
        header = { text = h, doubled = doubled }
        F.L(string.format("  %s header: %s", tag, h))
      end
    end
    for i, pl in ipairs(PLAYERS) do
      local h = F.r32(pl)
      if h ~= heads[i] then
        heads[i] = h
        local name = songName(h)
        if name:match("^MUS_") then
          songs[#songs + 1] = name
          F.L(string.format("  %s song: %s", tag, name))
        end
      end
    end
    local p = printer()
    local ptr = p and F.r32(p) or 0
    if ptr == lastPtr then still = still + 1 else still = 0 end
    lastPtr = ptr
    local last = p and F.r8(ptr - 1) or 0
    -- A TM or HM gift line waits on its fanfare, not a button, so it gets its own shot as soon as its
    -- printer has drawn the end of the string (or is already freed).
    if (not p or F.r8(ptr - 1) == 0xFF) and not lineShot[lastText] and lastText:find("[TH]M%d+") and not lastText:find("put away", 1, true)
        and (lastText:find("^Obtained ") or lastText:find(" received ") or lastText:find(" recovered ")) then
      lineShot[lastText] = true
      shots = shots + 1; F.shot(string.format("%s_%02d_line", tag, shots))
    end
    if p and (last == CHAR_PROMPT_CLEAR or last == CHAR_PROMPT_SCROLL) and still == 20 then
      shots = shots + 1; F.shot(string.format("%s_%02d", tag, shots))
      F.press("A", 2); still = 0
    elseif still == 90 and free == 0 then
      shots = shots + 1; F.shot(string.format("%s_%02d", tag, shots))
      F.press("A", 2); still = 0
    end
  end
  for _ = 1, 200 do if hasControl() then break end F.press("B", 2); F.idle(20) end
  F.check(tag .. ": control returns", hasControl(), where())
  return texts, songs, header
end

local function has(list, v) for _, x in ipairs(list) do if x == v then return true end end return false end
local function find(texts, pat) for _, t in ipairs(texts) do local a, b, c = t:match(pat); if a then return a, b, c, t end end end
local function caps(s) return (s:gsub("é", "E"):upper()) end

-- The put-away line names the item as the line before it did and the pocket the Bag shows.
local function putAway(tag, texts, item, pocket, berryTree)
  local pat = berryTree and "put away the (.-) in the BAG's (.-) POCKET%." or "put away the (.-) in the (.-) POCKET%."
  local got, pk, _, line = find(texts, pat)
  if not F.check(tag .. ": a put-away line names the item and the pocket", got ~= nil, line or texts[#texts] or "no text") then return end
  F.check(string.format("%s: the put-away line names the item as \"%s\"", tag, item), got == item, line)
  F.check(string.format("%s: the pocket is the Bag's %s pocket", tag, BAG[pocket]), caps(pk) == BAG[pocket], line)
end
local function singleSpaced(tag, header)
  if header then F.check(tag .. ": the description header has no doubled space", not header.doubled, header.text) end
end
local function fanfare(tag, songs, want)
  F.check(string.format("%s: the fanfare is %s", tag, SONG_NAMES[want]), has(songs, SONG_NAMES[want]),
    table.concat(songs, ","))
end

local function atSpot(tag, g, n, x, y, face)
  F.check(tag .. ": reach the spot", warpXY(g, n, x, y), where())
  F.face(face); F.idle(20)
end
local function pressA() if hasControl() then F.press("A", 2) end end

-- A ball on the ground or a hidden item: "<player> found one <item>!" then the put-away line.
local function found(tag, spot, pocket, song)
  atSpot(tag, spot[1], spot[2], spot[3], spot[4], spot[5])
  local texts, songs, header = scene(tag, pressA)
  local item = find(texts, "found one (.-)!")
  if song == MUS_OBTAIN_TMHM then
    local tm, mv = find(texts, "found one (TM%d+) (.-)!")
    F.check(tag .. ": the line names the TM and its move", tm ~= nil and #mv > 0, texts[1] or "")
    item = tm
  end
  F.check(tag .. ": a found line", item ~= nil, texts[1] or "")
  if item then putAway(tag, texts, item, pocket) end
  fanfare(tag, songs, song)
  singleSpaced(tag, header)
end

-- An NPC gift: "Obtained the <item>!" ("Obtained the <TM> <move>!" for a TM or HM, read exactly as
-- `want`) then the put-away line.
-- `at` with a facing is the spot to talk from; without one the giver is walked up to.
local function gift(tag, map, at, localId, pocket, song, want)
  F.check(tag .. ": reach the map", warpXY(map[1], map[2], at[1], at[2]), where())
  if at[3] then F.face(at[3]); F.idle(20) else F.check(tag .. ": beside the giver", approach(localId), where()) end
  F.idle(10)
  local texts, songs, header = scene(tag, pressA)
  local item = find(texts, "Obtained the (.-)!")
  if song == MUS_OBTAIN_TMHM then item = find(texts, "Obtained the ([TH]M%d+)") end
  F.check(tag .. ": an obtained line", item ~= nil, table.concat(texts, " | "))
  if want then
    F.check(string.format("%s: the obtained line reads \"%s\"", tag, want), has(texts, want), table.concat(texts, " | "))
  end
  if item then putAway(tag, texts, item, pocket) end
  fanfare(tag, songs, song)
  singleSpaced(tag, header)
  return item
end

-- The Route 104 TM gift with every TM pocket slot holding another TM: the giver says the BAG is
-- full, no obtained line prints and TM09 never arrives. The pocket is emptied after.
local function tmPocketFull(tag)
  for slot = 0, F.pocketCap(POCKET_TM_HM) - 1 do
    setSlot(POCKET_TM_HM, slot, ITEM_TM01 + slot == ITEM_TM09 and ITEM_TM65 or ITEM_TM01 + slot, 1)
  end
  F.check(tag .. ": reach the map", warpXY(0, 19, 5, 28), where())
  F.check(tag .. ": beside the giver", approach(32), where())
  local texts = scene(tag, pressA)
  F.check(tag .. ": the giver says the BAG is full", find(texts, "(BAG is full)") ~= nil, table.concat(texts, " | "))
  F.check(tag .. ": no obtained line", find(texts, "(Obtained)") == nil, table.concat(texts, " | "))
  F.check(tag .. ": TM09 did not arrive", qty(POCKET_TM_HM, ITEM_TM09) == 0, "tm09=" .. qty(POCKET_TM_HM, ITEM_TM09))
  for slot = 0, F.pocketCap(POCKET_TM_HM) - 1 do setSlot(POCKET_TM_HM, slot, 0, 0) end
end

-- A Kanto gift that prints its own line: "<player> " .. `line`, read exactly, then the put-away line
-- naming `tm`. `setup` (flags only) runs before the warp.
local function ownLine(tag, map, at, localId, tm, line, setup)
  if setup then setup() end
  F.check(tag .. ": reach the map", warpXY(map[1], map[2], at[1], at[2]), where())
  if at[3] then F.face(at[3]); F.idle(20) else F.check(tag .. ": beside the giver", approach(localId), where()) end
  F.idle(10)
  local texts = scene(tag, pressA)
  local want = playerName() .. " " .. line
  F.check(string.format("%s: the gift line reads \"%s\"", tag, want), has(texts, want), table.concat(texts, " | "))
  putAway(tag, texts, tm, "tms")
end

-- The Trainer Hill owner's prize, which prints `gText_ObtainedTheItem` itself: a Normal challenge
-- started at the counter (Yes, Normal, the save), the floors skipped by a warp to the roof, then the
-- owner. Under 12 minutes in Normal mode the prize is TM11 (trainer_hill.c, GetPrizeItemId). It
-- leaves a challenge running, so it runs last in Hoenn.
local function trainerHill(tag)
  setflag(FLAG_HOENN_CHAMPION)                                                  -- setup: the Hill opens
  F.check(tag .. ": reach the counter", warpXY(26, 60, 9, 7), where())
  local texts = scene(tag .. "_entry", function() F.press("Up", 20) end)
  F.check(tag .. ": the challenge starts", find(texts, "(Get set)") ~= nil, table.concat(texts, " | "))
  F.check(tag .. ": reach the roof", warpXY(26, 65, 15, 6), where())           -- setup: the floors
  F.check(tag .. ": beside the owner", approach(1), where())
  texts = scene(tag, pressA)
  F.check(tag .. ": the prize line reads \"Obtained the TM11 Sunny Day!\"", has(texts, "Obtained the TM11 Sunny Day!"),
    table.concat(texts, " | "))
  F.check(tag .. ": TM11 arrived", qty(POCKET_TM_HM, ITEM_TM11) == 1, "tm11=" .. qty(POCKET_TM_HM, ITEM_TM11))
end

-- A Berry tree: Yes to "pick the <berries>?", then "picked the <n> <berries>." and the put-away
-- line, plural for two or more.
local function berry(tag, spot)
  atSpot(tag, spot[1], spot[2], spot[3], spot[4], spot[5])
  local texts, songs = scene(tag, pressA)
  local n, name = find(texts, "picked the (%d+) (.-)%.")
  F.check(tag .. ": a picked line", n ~= nil, table.concat(texts, " | "))
  if n then
    if tonumber(n) >= 2 then F.check(tag .. ": the name is plural", name:match("ies$") or name:match("s$"), name) end
    putAway(tag, texts, name, "berries", true)
  end
  fanfare(tag, songs, MUS_OBTAIN_BERRY)
end

-- The Kanto Safari Zone counter: step onto the counter trigger, Yes to the game, then "<player>
-- received 30 SAFARI BALLS from the attendant." with the item fanfare, as the Johto and Hoenn Safari
-- counters play. It ends in the Safari Zone, so it runs last.
local function safari(tag)
  atSpot(tag, 45, 0, 4, 4, "Up")                                               -- Fuchsia Safari Zone entrance
  local texts, songs = scene(tag, function() F.press("Up", 20) end)
  F.check(tag .. ": a received line", find(texts, "received 30 SAFARI BALLS") ~= nil, table.concat(texts, " | "))
  fanfare(tag, songs, MUS_OBTAIN_ITEM)
end

-- ---- the regions ----------------------------------------------------------------------------------
local REGIONS = {
  kanto = function()
    found("k_ball", { 37, 1, 17, 6, "Up" }, "items", MUS_OBTAIN_ITEM)            -- Viridian City Potion
    found("k_tm_ball", { 37, 43, 11, 5, "Up" }, "tms", MUS_OBTAIN_TMHM)           -- Route 24 TM45
    found("k_hidden", { 35, 0, 3, 23, "Up" }, "items", MUS_OBTAIN_ITEM)           -- Viridian Forest Potion
    gift("k_gift", { 37, 19 }, { 6, 30 }, 1, "items", MUS_OBTAIN_ITEM)            -- Route 1 Mart clerk
    additem(ITEM_COIN_CASE, 1); addcoins(4000)                                   -- setup: the prize's price
    gift("k_prize_tm", { 44, 15 }, { 6, 4, "Up" }, 4, "tms", MUS_OBTAIN_TMHM,     -- Celadon prize room TM13
         "Obtained the TM13 Ice Beam!")
    ownLine("k_tm_msg", { 57, 1 }, { 7, 7 }, 1, "TM27",                           -- Route 12 gate girl
            "received TM27 Return from the little girl.")
    ownLine("k_tm_leader", { 40, 2 }, { 6, 6, "Up" }, nil, "TM39",                 -- Pewter Gym, Brock
            "received TM39 Rock Tomb from BROCK.", function() settrainerflag(TRAINER_LEADER_BROCK) end)
    ownLine("k_tm_recovered", { 37, 3 }, { 33, 7, "Up" }, nil, "TM28",              -- Cerulean grunt
            "recovered TM28 Dig from the TEAM ROCKET GRUNT.", function()
              settrainerflag(TRAINER_TEAM_ROCKET_GRUNT_5); setvar(VAR_MAP_SCENE_CERULEAN_CITY_ROCKET, 1)
            end)
    ownLine("k_tm_psychic", { 48, 8 }, { 4, 6 }, 1, "TM29",                       -- Saffron, Mr. Psychic
            "received TM29 Psychic from MR. PSYCHIC.")
    ownLine("k_tm_roof", { 44, 5 }, { 14, 6 }, 2, "TM16",                          -- Celadon roof girl
            "received a TM16 Light Screen from the little girl.", function() additem(ITEM_FRESH_WATER, 1) end)
    gift("k_hm_gift", { 59, 0 }, { 4, 6 }, 1, "tms", MUS_OBTAIN_TMHM,              -- Route 16 house HM02
         "Obtained the HM02 Fly!")
    berry("k_berry", { 37, 21, 66, 11, "Up" })                                    -- Route 3 Persim tree
  end,
  johto = function()
    found("j_ball", { 75, 2, 55, 7, "Up" }, "items", MUS_OBTAIN_ITEM)             -- Route 29 Potion
    found("j_tm_ball", { 87, 0, 42, 50, "Right" }, "tms", MUS_OBTAIN_TMHM)        -- Olivine TM Shock Wave
    found("j_hidden", { 82, 4, 21, 25, "Up" }, "items", MUS_OBTAIN_ITEM)          -- Union Cave B2F Green Shard
    gift("j_gift", { 75, 1 }, { 18, 21 }, 2, "items", MUS_OBTAIN_ITEM)            -- Cherrygrove Mystic Water
    gift("j_tm_gift", { 75, 5 }, { 22, 15 }, 2, "tms", MUS_OBTAIN_TMHM, "Obtained the TM05 Roar!") -- Route 32
    berry("j_berry", { 75, 2, 15, 12, "Up" })                                     -- Route 29 Cheri tree
  end,
  hoenn = function()
    found("h_ball", { 0, 17, 11, 16, "Up" }, "items", MUS_OBTAIN_ITEM)            -- Route 102 Potion
    found("h_tm_ball", { 0, 30, 18, 8, "Up" }, "tms", MUS_OBTAIN_TMHM)            -- Route 115 TM Focus Punch
    found("h_hidden", { 0, 19, 3, 10, "Up" }, "balls", MUS_OBTAIN_ITEM)           -- Route 104 Poke Ball
    found("h_hidden_tm", { 0, 28, 22, 6, "Up" }, "tms", MUS_OBTAIN_TMHM)          -- Route 113 TM Double Team
    gift("h_gift", { 0, 19 }, { 36, 8, "Right" }, 16, "berries", MUS_OBTAIN_ITEM)         -- Route 104 Chesto Berry
    tmPocketFull("h_tm_full")                                                    -- Route 104, TM pocket full
    gift("h_tm_gift", { 0, 19 }, { 5, 28 }, 32, "tms", MUS_OBTAIN_TMHM, "Obtained the TM09 Bullet Seed!")
    gift("h_hm_gift", { 11, 11 }, { 7, 7 }, 1, "tms", MUS_OBTAIN_TMHM, "Obtained the HM01 Cut!") -- Rustboro
    berry("h_berry", { 0, 17, 24, 3, "Up" })                                      -- Route 102 Oran tree
    trainerHill("h_tm_hill")                                                     -- Trainer Hill prize TM11
  end,
}
local ORDER = { "kanto", "johto", "hoenn" }

F.boot(100)
giveParty()
F.check("party of one", F.r8(S.gPartiesCount) >= 1, "count=" .. F.r8(S.gPartiesCount))
local any = false
for _, name in ipairs(ORDER) do if GROUP:find(name, 1, true) then any = true end end
for _, name in ipairs(ORDER) do
  if not any or GROUP:find(name, 1, true) then REGIONS[name]() end
end
if not any or GROUP:find("kanto", 1, true) then safari("k_safari") end
F.L(string.format("frames=%d", emu.framecount()))
F.finish()
