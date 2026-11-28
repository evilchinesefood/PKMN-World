-- Kanto berry trees on a save made before the tree revision (5fac7e7f4d), resumed by Continue.
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "KantoBerryOldSaves")

local KANTO = 37
local CONTEXT_RUNNING = 0
local USM_ICO_SAVE = 7
local SENTINEL = 0xFFFF
local MOVEMENT_TYPE_BERRY_TREE_GROWTH = 0x0C
local TEMPLATES, TEMPLATE_STRIDE = 3988, 24

-- Per map: trees {localId, slot, old x, old y, new x, new y, approach x, approach y, facing}.
-- old == nil marks a plot the revision added. Retired plots list {old x, old y}.
local ROUTES = {
  [19] = { name = "Route 1", retired = { {12, 16} } },
  [21] = { name = "Route 3", trees = { {10, 102, 62, 10, 66, 10, 66, 11, "Up"} } },
  [22] = { name = "Route 4", trees = { {8, 103, 88, 16, 92, 17, 92, 18, "Up"} } },
  [23] = { name = "Route 5", retired = { {14, 21} } },
  [24] = { name = "Route 6", trees = { {7, 105, 2, 4, 2, 5, 2, 6, "Up"}, {8, 123, nil, nil, 3, 5, 3, 6, "Up"} } },
  [25] = { name = "Route 7", trees = { {1, 106, 5, 1, 5, 2, 5, 3, "Up"} } },
  [26] = { name = "Route 8", trees = { {16, 107, 65, 5, 65, 6, 65, 7, "Up"} } },
  [29] = { name = "Route 11", trees = { {14, 108, 11, 7, 13, 6, 13, 7, "Up"} } },
  [31] = { name = "Route 13", trees = { {12, 109, 26, 4, 1, 14, 1, 13, "Down"} } },
  [34] = { name = "Route 16", trees = { {11, 110, 12, 2, 17, 8, 17, 9, "Up"} } },
  [43] = { name = "Route 24", trees = { {9, 111, 3, 6, 3, 7, 3, 8, "Up"} } },
  [44] = { name = "Route 25", trees = { {15, 112, 25, 7, 56, 7, 56, 8, "Up"}, {16, 124, nil, nil, 56, 6, 57, 6, "Left"} } },
}

local function env(k, d) local v = os.getenv(k); if v == nil or v == "" then return d end return v end

local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_RUNNING
end
local function awaitControl(budget)
  for _ = 1, budget or 600 do if hasControl() then return true end F.idle(1) end
  return hasControl()
end
local BUF = S.gStringVar4 + 900
local function runScript(bytes)
  for i, b in ipairs(bytes) do F.w8(BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0); F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, BUF)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
end
local function warp(map, x, y)
  runScript({0x39, KANTO, map, 0xFF, x, 0, y, 0, 0x27, 0x02})
  for _ = 1, 600 do
    F.idle(4)
    local px, py = F.pos()
    if F.grp() == KANTO and F.mapn() == map and px == x and py == y and hasControl() then F.idle(120); return true end
  end
  return false
end
local function slotState(i)
  local b = F.sb1() + S.SaveBlock1.berryTrees + i * 8
  return F.r8(b) & 0x7F, F.r8(b + 1) & 7
end
local function allSlots()
  local t = {}
  for i = 0, 127 do local b, st = slotState(i); t[i] = b * 8 + st end
  return t
end
local function slotDiff(a, b)
  local d = {}
  for i = 0, 127 do if a[i] ~= b[i] then d[#d + 1] = i end end
  return d
end
local function treeObjects()
  local out = {}
  for i = 0, 15 do
    local o = S.gObjectEvents + i * S.ObjectEvent.stride
    if (F.r8(o) & 1) == 1 and F.r8(o + 6) == MOVEMENT_TYPE_BERRY_TREE_GROWTH then
      out[#out + 1] = { lid = F.r8(o + 8), x = F.rs16(o + 0x10) - 7, y = F.rs16(o + 0x12) - 7, slot = F.r8(o + 0x1D),
                        inv = ((F.r8(o + 1) >> 5) & 1) == 1 }
    end
  end
  return out
end
local function template(lid)
  local t = F.sb1() + TEMPLATES + (lid - 1) * TEMPLATE_STRIDE
  return F.r8(t), F.rs16(t + 4), F.rs16(t + 6)
end
local function describe()
  local parts = {}
  for _, o in ipairs(treeObjects()) do
    parts[#parts + 1] = string.format("lid%d@(%d,%d)slot%d%s", o.lid, o.x, o.y, o.slot, o.inv and "inv" or "")
  end
  return table.concat(parts, " ")
end
local function driveSave()
  F.w16(S.gSaveAttemptStatus, SENTINEL)
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_SAVE) then return "noicon" end
  for i = 1, 3000 do
    if F.r16(S.gSaveAttemptStatus) ~= SENTINEL then
      F.idle(30)
      for _ = 1, 6 do F.press("B", 2); F.idle(20) end
      return F.r16(S.gSaveAttemptStatus) == 1 and "done" or "failed"
    end
    if i % 20 == 1 then joypad.set({ A = true }) else joypad.set({}) end
    emu.frameadvance()
  end
  return "timeout"
end
local function softReset()
  for _ = 1, 8 do joypad.set({ A = true, B = true, Start = true, Select = true }); emu.frameadvance() end
  joypad.set({})
end

-- The map's trees: templates and live objects sit on the revised tiles, nothing on a retired tile.
local function checkPlots(map, tag)
  local r = ROUTES[map]
  F.L(string.format("  %s %s trees: %s", r.name, tag, describe()))
  for _, t in ipairs(r.trees or {}) do
    local lid, slot, ox, oy, nx, ny = t[1], t[2], t[3], t[4], t[5], t[6]
    local tl, tx, ty = template(lid)
    F.check(string.format("%s %s lid %d template at (%d,%d)", r.name, tag, lid, nx, ny), tl == lid and tx == nx and ty == ny,
      string.format("template lid%d (%d,%d)", tl, tx, ty))
    for _, o in ipairs(treeObjects()) do
      if o.lid == lid then
        F.check(string.format("%s %s lid %d object at (%d,%d)", r.name, tag, lid, nx, ny), o.x == nx and o.y == ny and o.slot == slot,
          string.format("object (%d,%d) slot %d", o.x, o.y, o.slot))
      end
      if ox and o.x == ox and o.y == oy then
        F.check(string.format("%s %s nothing left on old tile (%d,%d)", r.name, tag, ox, oy), false, "lid " .. o.lid)
      end
    end
  end
  for _, p in ipairs(r.retired or {}) do
    local found = false
    for _, o in ipairs(treeObjects()) do if o.x == p[1] and o.y == p[2] then found = true end end
    F.check(string.format("%s %s retired plot (%d,%d) has no object", r.name, tag, p[1], p[2]), not found)
  end
  for _, o in ipairs(treeObjects()) do
    F.check(string.format("%s %s live tree lid %d uses a live slot", r.name, tag, o.lid),
      o.slot ~= 101 and o.slot ~= 104 and o.slot ~= 122, "slot " .. o.slot)
  end
end

-- Walk to each tree's approach tile, face it and press A: the berry script answers for that tree.
local function talkTo(map, t, path)
  local r = ROUTES[map]
  local lid, slot, nx, ny, ax, ay, facing = t[1], t[2], t[5], t[6], t[7], t[8], t[9]
  local tag = string.format("%s lid %d", r.name, lid)
  if path and not F.route(path, tag) then F.check(tag .. " walk to approach", false); return false end
  if not F.check(tag .. " reached approach", select(1, F.pos()) == ax and select(2, F.pos()) == ay,
      string.format("at (%d,%d)", F.pos())) then return false end
  F.face(facing)
  F.w16(S.gSpecialVar_LastTalked, 0)
  F.press("A", 2); F.idle(60)
  F.check(tag .. " A talks to the tree", F.r16(S.gSpecialVar_LastTalked) == lid, "lastTalked " .. F.r16(S.gSpecialVar_LastTalked))
  F.shot(string.format("map%d_lid%d_talk", map, lid))
  for _ = 1, 20 do if hasControl() then break end F.press("B", 2); F.idle(30) end
  return F.check(tag .. " control returns", hasControl())
end

-- Harvest the faced tree with Yes; only its own slot may change.
local function harvest(map, t)
  local r = ROUTES[map]
  local lid, slot = t[1], t[2]
  local before = allSlots()
  F.press("A", 2); F.idle(80)
  for _ = 1, 6 do
    if F.taskLive(S.Task_HandleYesNoInput) then break end
    F.press("A", 2); F.idle(60)
  end
  F.check(string.format("%s lid %d harvest prompt", r.name, lid), F.taskLive(S.Task_HandleYesNoInput))
  F.press("A", 2); F.idle(60)
  for _ = 1, 40 do if hasControl() then break end F.press("B", 2); F.idle(30) end
  local d = slotDiff(before, allSlots())
  F.check(string.format("%s lid %d harvest changes only slot %d", r.name, lid, slot), #d == 1 and d[1] == slot,
    "changed " .. table.concat(d, ","))
end

local function flagGet(n) return (F.r8(F.sb1() + S.SaveBlock1.flags + n // 8) >> (n % 8)) & 1 == 1 end
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end

-- Leave the state a save made on the parent ROM carries for this map: each moved tree's saved
-- template and live object on its old tile, no template, object, slot or init flag for an added
-- plot. setobjectxyperm/setobjectxy are the game's own writers for exactly those two copies.
local function makeLegacy(map)
  local script = {}
  for _, t in ipairs(ROUTES[map].trees) do
    local lid, slot, ox, oy = t[1], t[2], t[3], t[4]
    if ox then
      script[#script + 1] = 0x63; le16(script, lid); le16(script, ox); le16(script, oy)
      script[#script + 1] = 0x57; le16(script, lid); le16(script, ox); le16(script, oy)
    else
      script[#script + 1] = 0x53; le16(script, lid)
    end
  end
  script[#script + 1] = 0x02
  runScript(script)
  F.idle(10)
  for _, t in ipairs(ROUTES[map].trees) do
    if not t[3] then
      local base = F.sb1() + TEMPLATES + (t[1] - 1) * TEMPLATE_STRIDE
      for k = 0, TEMPLATE_STRIDE - 1 do F.w8(base + k, 0) end
      for k = 0, 7 do F.w8(F.sb1() + S.SaveBlock1.berryTrees + t[2] * 8 + k, 0) end
    end
  end
  for _, flag in ipairs({0x26, 0x27}) do
    local a = F.sb1() + S.SaveBlock1.flags + flag // 8
    F.w8(a, F.r8(a) & ~(1 << (flag % 8)))
  end
  F.L(string.format("  %s legacy layout: %s", ROUTES[map].name, describe()))
end

-- Continue from a save made on `map`, then play it: the trees answer on their revised tiles,
-- harvesting one empties only its own slot, and a second save, a reload and a map change agree.
local function resume(map, paths, harvests)
  local route = ROUTES[map]
  if not F.check(route.name .. " Continue lands on the saved route", F.boot(KANTO, true) and F.mapn() == map,
      string.format("map %d", F.mapn())) then return false end
  awaitControl(600)
  F.idle(60)
  F.shot(string.format("map%d_continue", map))
  checkPlots(map, "after Continue")
  if map == 24 then F.check("Route 6 second plot initialized", flagGet(0x26) and select(2, slotState(123)) == 5) end
  if map == 44 then F.check("Route 25 second plot initialized", flagGet(0x27) and select(2, slotState(124)) == 5) end

  for _, t in ipairs(route.trees or {}) do
    if paths[t[1]] and talkTo(map, t, paths[t[1]]) and harvests[t[1]] then harvest(map, t) end
  end
  -- Retired plots: A on the old tile from where the player stood runs nothing.
  if route.retired then
    F.w16(S.gSpecialVar_LastTalked, 0)
    F.press("A", 2); F.idle(60)
    F.check(route.name .. " A at the retired plot runs no script", hasControl() and F.r16(S.gSpecialVar_LastTalked) == 0)
    F.check(route.name .. " field still walkable", F.ensureFree())
  end

  -- Save again on the revised ROM, soft reset and Continue.
  local slots = allSlots()
  F.check(route.name .. " save on revised ROM", driveSave() == "done")
  softReset()
  if F.check(route.name .. " second Continue", F.boot(KANTO, true) and F.mapn() == map) then
    awaitControl(600); F.idle(60)
    checkPlots(map, "after second Continue")
    F.check(route.name .. " berry slots survive the save", #slotDiff(slots, allSlots()) == 0)
  end

  -- Leave and come back: the map loader re-reads the ROM templates.
  if route.trees then
    local t = route.trees[1]
    if F.check(route.name .. " warp away", warp(map == 25 and 26 or 25, 10, 10)) and
       F.check(route.name .. " warp back to approach", warp(map, t[7], t[8])) then
      checkPlots(map, "after re-entry")
      for _, tt in ipairs(route.trees) do talkTo(map, tt, { { tt[7], tt[8] } }) end
    end
  end
  return true
end

local function parsePaths(text)
  local paths = {}
  for spec in text:gmatch("[^;]+") do
    local lid, rest = spec:match("^(%d+):(.*)$")
    local pts = {}
    for x, y in rest:gmatch("(%-?%d+),(%-?%d+)") do pts[#pts + 1] = { tonumber(x), tonumber(y) } end
    paths[tonumber(lid)] = pts
  end
  return paths
end
local function parseSet(text)
  local set = {}
  for n in text:gmatch("%d+") do set[tonumber(n)] = true end
  return set
end

-- Each case saves where a player of the parent ROM most likely stood: on the tile they picked the
-- old tree from (which is the revised tree's own tile on Routes 6, 7, 8 and 24), or beside the
-- revised plots where the old tree was out of reach. Paths walk to each tree's approach tile.
local CASES = {
  { map = 21, x = 62, y = 11, face = "Up", paths = "10:66,11" },
  { map = 22, x = 88, y = 17, face = "Up", paths = "8:88,18_92,18" },
  { map = 24, x = 2, y = 5, face = "Up", paths = "7:2,6;8:3,6" },
  { map = 25, x = 5, y = 2, face = "Up", paths = "1:5,3" },
  { map = 26, x = 65, y = 6, face = "Up", paths = "16:65,7" },
  { map = 29, x = 12, y = 7, face = "Left", paths = "14:13,7" },
  { map = 31, x = 26, y = 5, face = "Up", paths = "" },
  { map = 34, x = 17, y = 9, face = "Up", paths = "11:17,9" },
  { map = 43, x = 3, y = 7, face = "Up", paths = "9:3,8" },
  { map = 44, x = 57, y = 7, face = "Up", paths = "15:57,8_56,8;16:57,7_57,6" },
}

F.run(function()
  local fixtureMap = tonumber(env("PW_MAP", ""))
  if fixtureMap then
    -- A real save from the parent ROM (scratch fixture): PW_PATHS / PW_HARVEST as in CASES.
    resume(fixtureMap, parsePaths(env("PW_PATHS", "")), parseSet(env("PW_HARVEST", "")))
  elseif F.check("fresh game boots in hub", F.boot(100)) then
    -- A Pokemon in the party, so a follower walks behind the player around the plots.
    local b = { 0x23 }; le16(b, (S.ScrCmd_createmon | 1) & 0xFFFF); le16(b, (S.ScrCmd_createmon | 1) >> 16)
    b[#b + 1] = 0; b[#b + 1] = 6; le16(b, 25); le16(b, 10)
    local mask = (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20)
    le16(b, mask & 0xFFFF); le16(b, mask >> 16)
    le16(b, 84); le16(b, 0); le16(b, 0); le16(b, 0)
    b[#b + 1] = 0x02
    runScript(b); F.idle(30)
    F.check("party has a Pokemon", F.r8(S.gPartiesCount) >= 1)
    local only = tonumber(env("PW_CASE", ""))
    for _, c in ipairs(CASES) do
      if not only or only == c.map then
        if F.check(ROUTES[c.map].name .. " arrive at save tile", warp(c.map, c.x, c.y)) then
          F.face(c.face)
          makeLegacy(c.map)
          F.check(ROUTES[c.map].name .. " legacy save", driveSave() == "done")
          softReset()
          local harvests = {}
          for _, t in ipairs(ROUTES[c.map].trees) do harvests[t[1]] = true end
          resume(c.map, parsePaths(c.paths), harvests)
        end
      end
    end
  end
  F.check("no crash screen", not F.crashScreen())
  F.finish()
end)
