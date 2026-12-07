-- Saffron's four gate guards and the TEA that opens them, played on foot.
--
-- Stress pass 20, lane `kurtvend`. FireRed's design: the guards in the Route 5, 6, 7 and 8 gates
-- turn the player back until they carry the TEA from Celadon's Condominiums; the first guard who
-- sees it takes it and all four gates open (VAR_MAP_SCENE_ROUTE5_ROUTE6_ROUTE7_ROUTE8_GATES = 1).
-- No suite walked into them. Setup warps beside each scene and writes flags; every step into a
-- trigger, every talk and every message is real input.
--
--   blocked   Without the TEA, each gate's three trigger tiles: the "road's closed" line, the
--             player put back where they came from, the gates still shut.
--   tea       The Tea woman hands over one TEA; asking again gives no second one.
--   give      Her TEA given at Route 7's bottom tile; then, with a TEA put back and the gates shut
--             again, every other gate and tile: the TEA taken once, the player beside the guard,
--             every gate open, and the walk on into Saffron City.
--   open      With the gates open: every trigger tile crossed both ways with no scene, into Saffron
--             through each gate.
--   champion  A save stranded by the old order (Hall of Fame and the after-HOF latch set, no TEA)
--             still gets the TEA, and a champion's second talk takes the Daisy line once.
--   mash      Seeded mashes of every button while each guard's scene runs, with and without the
--             TEA: the same outcome as a clean play.
--
-- `PW_TG_ONLY=<text>` runs matching phases, `PW_TG_SEEDS=<n>` sets the mash count.
-- Run: test/overworld/mgba-run.sh test/overworld/lua/SaffronTeaGates.lua

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "SaffronTeaGates")

local ONLY = os.getenv("PW_TG_ONLY")
local SEEDS = tonumber(os.getenv("PW_TG_SEEDS") or "") or 4

local ITEM_TEA = 755
local FLAG_GOT_TEA, FLAG_TALKED_TO_TEA_LADY_AFTER_HOF, FLAG_SYS_GAME_CLEAR = 0xCE6, 0xD38, 0x94C
local VAR_GATES = 0xA03B
local SAFFRON = { 37, 10 }
local TEA_WOMAN_FRONT = { 44, 7, 2, 10 }
local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
-- Each gate: map, the direction into it from its route, its trigger tiles, where a refusal puts the
-- player (one tile back), where the TEA scene leaves them, and a walk on into Saffron. Only one
-- tile of each north/south gate's Saffron side is a doorway or an arrow warp (FireRed's metatiles:
-- (4,1) and (4,9)); its second warp event sits on a wall or plain floor.
local GATES = {
  { tag = "route5", g = 51, m = 1, into = "Down", tiles = { { 3, 5 }, { 4, 5 }, { 5, 5 } }, back = { 0, -1 },
    guard = { 3, 5 }, exit = { 4, 8 }, exitDir = "Down", from = { 4, 2 } },
  { tag = "route6", g = 52, m = 0, into = "Up", tiles = { { 3, 5 }, { 4, 5 }, { 5, 5 } }, back = { 0, 1 },
    guard = { 5, 5 }, exit = { 4, 2 }, exitDir = "Up", from = { 4, 8 } },
  { tag = "route7", g = 53, m = 0, into = "Right", tiles = { { 6, 4 }, { 6, 5 }, { 6, 6 } }, back = { -1, 0 },
    guard = { 6, 4 }, exit = { 10, 5 }, exitDir = "Right", from = { 2, 5 } },
  { tag = "route8", g = 54, m = 0, into = "Left", tiles = { { 6, 4 }, { 6, 5 }, { 6, 6 } }, back = { 1, 0 },
    guard = { 6, 4 }, exit = { 2, 5 }, exitDir = "Left", from = { 10, 5 } },
}
local OPPOSITE = { Up = "Down", Down = "Up", Left = "Right", Right = "Left" }

local function instantText()
  local a = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(a, (F.r16(a) & ~7) | 3)
end
local function flag(id, on)
  local a, m = F.sb1() + S.SaveBlock1.flags + (id // 8), 1 << (id % 8)
  if on == nil then return (F.r8(a) & m) ~= 0 end
  F.w8(a, on and (F.r8(a) | m) or (F.r8(a) & ~m & 0xFF))
end
local function varAddr(id) return F.sb3() + S.SaveBlock3.regionVars + 2 * (id - 0xA000) end
local function gates() return F.r16(varAddr(VAR_GATES)) end
local function setGates(v) F.w16(varAddr(VAR_GATES), v) end
local function tea() return F.itemCount(ITEM_TEA) end
local function scriptDone() return F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN and F.r8(S.sLockFieldControls) == 0 end
local function settle()
  for _ = 1, 300 do if F.ow() and scriptDone() then return true end F.press("B", 2); F.idle(10) end
  return false
end
local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function at(g, m, x, y)
  local px, py = F.pos()
  return F.grp() == g and F.mapn() == m and px == x and py == y
end

local function text()
  local t = {}
  for i = 0, 299 do
    local b = F.r8(S.gStringVar4 + i)
    if b == 0xFF then break end
    if b >= 0xBB and b <= 0xD4 then t[#t + 1] = string.char(65 + b - 0xBB)
    elseif b >= 0xD5 and b <= 0xEE then t[#t + 1] = string.char(97 + b - 0xD5)
    elseif b >= 0xA1 and b <= 0xAA then t[#t + 1] = string.char(48 + b - 0xA1)
    elseif b == 0xB4 then t[#t + 1] = "'"
    elseif b == 0xAB then t[#t + 1] = "!"
    elseif b == 0xAD then t[#t + 1] = "."
    else t[#t + 1] = " " end
  end
  return (table.concat(t):gsub("%s+", " "))
end

local SCRIPT_BUF = S.gStringVar4 + 960
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function runScript(b)
  for i, v in ipairs(b) do F.w8(SCRIPT_BUF + i - 1, v) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
  F.idle(20)
end
local function warp(g, m, x, y)
  if at(g, m, x, y) and scriptDone() then return true end
  local b = { 0x39, g, m, 0xFF }
  le16(b, x); le16(b, y); b[#b + 1] = 0x27; b[#b + 1] = 0x02
  runScript(b)
  for _ = 1, 400 do F.idle(4); if F.grp() == g and F.mapn() == m and F.ow() then break end end
  settle(); instantText()
  return at(g, m, x, y)
end
-- additem / removeitem through the script engine, so the bag's own code places the key item.
local function setTea(n)
  while tea() > n do local b = { 0x45 }; le16(b, ITEM_TEA); le16(b, 1); b[#b + 1] = 0x02; runScript(b); settle() end
  while tea() < n do local b = { 0x44 }; le16(b, ITEM_TEA); le16(b, 1); b[#b + 1] = 0x02; runScript(b); settle() end
end

-- Wait for the scene a step started, page it with B (A would talk across the counter afterwards),
-- and return what was said and whether a scene ran at all.
local function scene(tag)
  local started = false
  for _ = 1, 40 do if not scriptDone() then started = true; break end F.idle(1) end
  local lines, last = {}, nil
  if started then
    for _ = 1, 600 do
      local t = text()
      if t ~= last then lines[#lines + 1] = t; last = t end
      if scriptDone() and F.ow() then break end
      F.press("B", 2); F.idle(8)
    end
  end
  local said = table.concat(lines, " | ")
  F.L(string.format("  %s: scene=%s at %s: %s", tag, tostring(started), where(), said))
  return started, said, settle()
end

-- Stand one tile outside trigger `i`, facing in, and step onto it.
local function approach(gate, i)
  local t = gate.tiles[i]
  local ox, oy = t[1] + gate.back[1], t[2] + gate.back[2]
  if not warp(gate.g, gate.m, ox, oy) then return false end
  F.w8(S.gStringVar4, 0xFF)
  return F.step(gate.into)
end

-- Walk from where the player stands into Saffron City through the gate's exit.
local function intoSaffron(gate)
  if not F.leg(gate.exit[1], gate.exit[2]) then return false end
  for _ = 1, 4 do
    F.step(gate.exitDir)
    for _ = 1, 120 do F.idle(2); if F.grp() == SAFFRON[1] and F.mapn() == SAFFRON[2] and F.ow() then break end end
    if F.grp() == SAFFRON[1] and F.mapn() == SAFFRON[2] then settle(); return true end
  end
  return false
end

local function talkTeaWoman(tag)
  if not warp(TEA_WOMAN_FRONT[1], TEA_WOMAN_FRONT[2], TEA_WOMAN_FRONT[3], TEA_WOMAN_FRONT[4]) then return nil end
  F.face("Up"); F.w8(S.gStringVar4, 0xFF)
  F.press("A", 2)
  local _, said, ok = scene(tag)
  return said, ok
end

local function phase(name, body)
  if ONLY and not name:find(ONLY, 1, true) then return end
  F.L("== " .. name .. " ==")
  local ok, err = pcall(body)
  if not ok then F.check(name .. ": ran without a Lua error", false, tostring(err)) end
  F.check(name .. ": no crash", not F.reportCrash(name))
end

F.run(function()
  if not F.boot(100) then F.finish(); return end
  instantText()
  flag(FLAG_GOT_TEA, false); setGates(0); setTea(0)
  F.check("setup: no TEA, the gates shut", tea() == 0 and gates() == 0 and not flag(FLAG_GOT_TEA))

  phase("blocked", function()
    for _, gate in ipairs(GATES) do
      for i, t in ipairs(gate.tiles) do
        local tag = string.format("%s tile (%d,%d) without TEA", gate.tag, t[1], t[2])
        if F.check(tag .. ": stepped onto the trigger", approach(gate, i), where()) then
          local started, said, ok = scene(tag)
          local bx, by = t[1] + gate.back[1], t[2] + gate.back[2]
          F.check(tag .. ": turned back one tile with the closed-road line",
            started and said:find("road's closed", 1, true) ~= nil and ok and at(gate.g, gate.m, bx, by) and gates() == 0,
            string.format("%s gates=%d %s", where(), gates(), said))
          -- Try again at once: the same refusal, never a way past.
          if F.step(gate.into) then
            started, said, ok = scene(tag .. " again")
            F.check(tag .. ": refused again", started and ok and at(gate.g, gate.m, bx, by) and gates() == 0, where())
          else
            F.check(tag .. ": refused again", false, "the step back in did not move " .. where())
          end
        end
      end
    end
  end)

  phase("tea", function()
    flag(FLAG_GOT_TEA, false); setTea(0); setGates(0)
    local said, ok = talkTeaWoman("tea woman")
    F.check("tea: she gives one TEA and sets the flag", said ~= nil and said:find("Try this instead", 1, true) ~= nil
      and tea() == 1 and flag(FLAG_GOT_TEA) and ok, string.format("tea=%d %s", tea(), tostring(said)))
    F.shot("tea_given")
    said, ok = talkTeaWoman("tea woman again")
    F.check("tea: asked again, no second TEA", said ~= nil and said:find("keep me company", 1, true) ~= nil
      and tea() == 1 and ok, string.format("tea=%d %s", tea(), tostring(said)))
  end)

  phase("give", function()
    if not flag(FLAG_GOT_TEA) or tea() ~= 1 then flag(FLAG_GOT_TEA, true); setTea(1) end
    setGates(0)
    local order = { { 3, 3 } }
    for gi, gate in ipairs(GATES) do
      for i = 1, 3 do if not (gi == 3 and i == 3) then order[#order + 1] = { gi, i } end end
    end
    for n, o in ipairs(order) do
      local gate, i = GATES[o[1]], o[2]
      local t = gate.tiles[i]
      local tag = string.format("%s tile (%d,%d) with TEA", gate.tag, t[1], t[2])
      if n > 1 then setGates(0); setTea(1) end
      if F.check(tag .. ": stepped onto the trigger", approach(gate, i), where()) then
        local started, said, ok = scene(tag)
        F.check(tag .. ": the guard takes the TEA and opens the gates", started and said:find("awfully tasty", 1, true) ~= nil
          and said:find("share this TEA", 1, true) ~= nil and tea() == 0 and gates() == 1 and flag(FLAG_GOT_TEA) and ok,
          string.format("tea=%d gates=%d %s", tea(), gates(), said))
        F.check(tag .. ": the player stands beside the guard", at(gate.g, gate.m, gate.guard[1], gate.guard[2]), where())
        if n == 1 then F.shot("give_route7") end
        F.check(tag .. ": walks on into Saffron City", intoSaffron(gate), where())
      end
    end
  end)

  phase("open", function()
    flag(FLAG_GOT_TEA, true); setTea(0); setGates(1)
    for _, gate in ipairs(GATES) do
      for i, t in ipairs(gate.tiles) do
        local tag = string.format("%s open tile (%d,%d)", gate.tag, t[1], t[2])
        local crossed = approach(gate, i)
        local started = scene(tag)
        local back = F.step(OPPOSITE[gate.into]) and scene(tag .. " back") == false
        F.check(tag .. ": crossed both ways with no scene", crossed and not started and back and gates() == 1, where())
      end
      warp(gate.g, gate.m, gate.from[1], gate.from[2])
      F.check(gate.tag .. " open: walks from its route side into Saffron City", intoSaffron(gate), where())
    end
  end)

  phase("champion", function()
    flag(FLAG_GOT_TEA, false); setTea(0); setGates(0)
    flag(FLAG_SYS_GAME_CLEAR, true); flag(FLAG_TALKED_TO_TEA_LADY_AFTER_HOF, true)
    local said, ok = talkTeaWoman("stranded champion")
    F.check("champion: a stranded save still gets the TEA", said ~= nil and said:find("Try this instead", 1, true) ~= nil
      and tea() == 1 and flag(FLAG_GOT_TEA) and ok, string.format("tea=%d %s", tea(), tostring(said)))
    flag(FLAG_TALKED_TO_TEA_LADY_AFTER_HOF, false)
    said, ok = talkTeaWoman("champion second talk")
    F.check("champion: the second talk is the Daisy line and sets the latch", said ~= nil and said:find("PALLET TOWN", 1, true) ~= nil
      and flag(FLAG_TALKED_TO_TEA_LADY_AFTER_HOF) and tea() == 1 and ok, tostring(said))
    said, ok = talkTeaWoman("champion third talk")
    F.check("champion: after the latch, her usual line and still one TEA", said ~= nil and said:find("keep me company", 1, true) ~= nil
      and tea() == 1 and ok, tostring(said))
    flag(FLAG_SYS_GAME_CLEAR, false); flag(FLAG_TALKED_TO_TEA_LADY_AFTER_HOF, false)
  end)

  phase("mash", function()
    local buttons = { "A", "A", "B", "Start", "Select", "L", "R", "Up", "Down", "Left", "Right" }
    for n = 1, SEEDS * 2 do
      local gate = GATES[(n - 1) % #GATES + 1]
      local i = ((n - 1) // #GATES) % 3 + 1
      local withTea = n % 2 == 1
      local t = gate.tiles[i]
      local seed = 0x7EA000 + n * 7919
      local rng = seed
      local function rand(m) rng = (rng * 1103515245 + 12345) % 2147483648; return (rng >> 8) % m end
      local tag = string.format("mash %s (%d,%d) %s seed %X", gate.tag, t[1], t[2], withTea and "with TEA" or "without", seed)
      flag(FLAG_GOT_TEA, withTea); setTea(withTea and 1 or 0); setGates(0)
      if F.check(tag .. ": stepped onto the trigger", approach(gate, i), where()) then
        for _ = 1, 40 do if not scriptDone() then break end F.idle(1) end
        -- Buttons only while the scene holds the field: the check runs every frame, so no press
        -- outlives the scene and walks the player on.
        local frames, done = 0, false
        while frames < 1500 and not done do
          local btn = buttons[rand(#buttons) + 1]
          local hold, gap = 1 + rand(3), rand(6)
          for f = 1, hold + gap do
            if scriptDone() then done = true; break end
            joypad.set(f <= hold and { [btn] = true } or {})
            emu.frameadvance()
          end
          joypad.set({})
          frames = frames + hold + gap
        end
        local ok = settle()
        if withTea then
          F.check(tag .. ": TEA taken once, gates open, beside the guard", ok and tea() == 0 and gates() == 1
            and at(gate.g, gate.m, gate.guard[1], gate.guard[2]), string.format("tea=%d gates=%d %s", tea(), gates(), where()))
        else
          F.check(tag .. ": turned back, gates shut", ok and gates() == 0
            and at(gate.g, gate.m, t[1] + gate.back[1], t[2] + gate.back[2]), string.format("gates=%d %s", gates(), where()))
        end
      end
    end
  end)

  F.L(string.format("  frames used: %d", emu.framecount()))
  F.finish()
end)
