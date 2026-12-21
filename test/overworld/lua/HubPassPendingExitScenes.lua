-- Someone waits outside two rooms for the player to come out by the door, so the HUB PASS must not
-- skip them: Devon's scientist, who alone teaches Match Call, and Bill outside Cinnabar's gym.
-- Devon: Mr. Stone's own scene arms the scientist. A HUB PASS from inside Devon returned the player to
-- Littleroot, and Mr. Briney's sail to Dewford then moved Rustboro's story past the scientist, so Match
-- Call was lost for good. Cinnabar: with Bill's scene pending (its two vars are written as Blaine's
-- script leaves them) a HUB PASS and a Surf from Route 21 played his walk over the gym roof and the sea.
-- The suite presses the HUB PASS and follows whichever way out it is given: with the pass refused it
-- walks out by the door and plays the scene. The pass, the gate, the walks, the talks and the PokeNav
-- tutorial are real input; script warps only shorten the road to Route 104 and Route 21.
-- PW_HPP_ONLY=<devon|cinnabar> runs one part.
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "HubPassPendingExitScenes")
local W = require("livewalk").new(S, F, 24)
local ONLY = os.getenv("PW_HPP_ONLY") or ""

local HUB = { g = 100, m = 0 }
local KANTO, HOENN = 1, 3
local ATTENDANT = { 11, 16, 21 }
local VAR_RUSTBORO, VAR_CINNABAR, VAR_CINNABAR_2 = 0x405A, 0xA04A, 0xA063
local FLAG_HIDE_CINNABAR_BILL, FLAG_KANTO_BADGE_7 = 0xAA2, 0xA51
local CINNABAR, CINNABAR_GYM, ROUTE21_SOUTH, ONE_ISLAND = { g = 37, m = 8 }, { g = 46, m = 0 }, { g = 37, m = 40 }, { g = 37, m = 12 }
local hubPass

local function where() return W.where() end
local function varAddr(id)
  if id >= 0xA000 then return F.sb3() + S.SaveBlock3.regionVars + (id - 0xA000) * 2 end
  return F.sb1() + S.SaveBlock1.vars + (id - 0x4000) * 2
end
local function setVar(id, v) F.w16(varAddr(id), v) end
local function getVar(id) return F.r16(varAddr(id)) end
local function flag(id, on)
  local base, off = F.sb1() + S.SaveBlock1.flags, id
  if id >= 0x6000 and id < 0x6400 then base, off = F.sb3() + S.SaveBlock3.johtoFlags, id - 0x6000 end
  local a, bit = base + off // 8, 1 << (off % 8)
  F.w8(a, on and (F.r8(a) | bit) or (F.r8(a) & ~bit & 0xFF))
end
local function col(x, y) local t = W.tile(x, y); return t and t.col or -1 end

local function menuUp()
  return F.taskLive(S.Task_HandleYesNoInput) or F.taskLive(S.Task_HandleMultichoiceInput) or F.taskLive(S.Task_CallYesOrNoCallback)
end
-- Page with A until a menu is up, put the cursor on row `want`, confirm it.
local function menu(want, tag)
  for _ = 1, 70 do
    if F.reportCrash(tag) then return false end
    if menuUp() then
      F.idle(12)
      for _ = 1, 10 do
        local c = F.mcur()
        if c == want then
          for _ = 1, 4 do
            F.press("A", 2)
            for _ = 1, 30 do if not menuUp() then F.idle(30); return true end F.idle(1) end
          end
          return false
        end
        F.press(c > want and "Up" or "Down", 2); F.idle(12)
      end
      return false
    end
    F.press("A", 2); F.idle(25)
  end
  F.shot(tag .. "_nomenu")
  return false
end
local function awaitMap(pred, tag)
  for _ = 1, 260 do
    if pred() and F.ow() then F.idle(100); return true end
    if F.reportCrash(tag) then return false end
    F.press("A", 2); F.idle(14)
  end
  F.shot(tag .. "_noarrival")
  return false
end
local function cross(region, tag)
  local x = ATTENDANT[region]
  if not F.route({ { 16, 4 }, { x, 4 }, { x, 3 } }, tag .. "_walk") then return false end
  F.face("Up"); F.press("A", 3); F.idle(60)
  if not (menu(1, tag .. "_team") and menu(1, tag .. "_arrival") and menu(0, tag .. "_confirm")) then return false end
  return awaitMap(function() return F.grp() ~= HUB.g end, tag) and W.awaitControl(3000)
end
local function passToHub(tag)
  for i = 1, 3 do
    W.awaitControl(900)
    F.w16(F.sb1() + S.SaveBlock1.registeredItem, hubPass)
    F.press("Select", 2); F.idle(90)
    F.shot(tag .. "_select")
    if not menuUp() and not W.hasControl() then F.press("A", 2); F.idle(60) end
    if menu(0, tag .. i) then return awaitMap(function() return W.mapIs(HUB) end, tag) end
  end
  return false
end

-- The PokeNav tutorial's Start menu wants its fourth row; any other row asks again.
local function pickPokenav()
  for _ = 1, 10 do
    local c = F.mcur()
    if c == 3 then
      F.press("A", 2); F.idle(240)
      F.press("Down", 2); F.idle(20); F.press("Down", 2); F.idle(20)   -- Match Call
      F.press("A", 2); F.idle(400)
      F.press("A", 2); F.idle(30); F.press("A", 2); F.idle(200)        -- the first contact, CALL
      for _ = 1, 40 do
        if F.ow() then return end
        F.press("A", 2); F.idle(50)
        if F.ow() then return end
        F.press("B", 2); F.idle(50)
      end
      F.shot("pokenav_left")
      return
    end
    F.press(c > 3 and "Up" or "Down", 2); F.idle(10)
  end
end
-- Wait for the scene to end, paging its text. `keys` cycles; B alone never answers YES.
local function playScene(done, tag, frames, key, away)
  local trail, last = {}, ""
  for i = 1, frames // 4 do
    local x, y = F.pos()
    local p = string.format("%d/%d(%d,%d)c%d", F.grp(), F.mapn(), x, y, F.ow() and col(x, y) or -1)
    if p ~= last then
      trail[#trail + 1] = p
      if #trail % 6 == 5 then F.shot(tag .. "_t" .. #trail) end
      last = p
    end
    if F.reportCrash(tag) then break end
    if done() and (away or W.hasControl()) then break end
    if F.taskLive(S.Task_HandleMultichoiceInput) and F.rs8(S.sMenu + S.Menu.maxCursorPos) == 7 then F.idle(10); pickPokenav()
    elseif i % 12 == 0 then F.press(key or "B", 2) else F.idle(4) end
  end
  F.L("  " .. tag .. " trail: " .. table.concat(trail, " "))
  F.shot(tag .. "_end")
  return done() and (away or W.awaitControl(600)), trail
end

local function setup()
  if not F.boot(HUB.g) then return false end
  flag(0xDCF, true); flag(0x51, true)
  F.w8(F.sb2() + S.SaveBlock2.introDoneBits, 7)
  local seen = {}
  for _, id in ipairs(select(2, F.keyItemSlot(0xFFFF))) do seen[id] = true end
  return true, seen
end

-- ------------------------------------------------------------------------------------------------
local FLAG_HAS_MATCH_CALL, FLAG_MATCH_CALL_MENU = 0x12F, 0x130
local DEVON_1F, DEVON_2F, DEVON_3F = { g = 11, m = 0 }, { g = 11, m = 1 }, { g = 11, m = 2 }
local ROUTE104, BRINEY, DEWFORD = { g = 0, m = 19 }, { g = 17, m = 0 }, { g = 0, m = 11 }
local function objectAt(localId)
  for i = 0, 15 do
    local o = S.gObjectEvents + i * S.ObjectEvent.stride
    if (F.r8(o) & 1) ~= 0 and F.r8(o + S.ObjectEvent.localId) == localId then return F.rs16(o + 0x10) - 7, F.rs16(o + 0x12) - 7 end
  end
end
-- Briney paces his house: step next to him and press A until his script has started.
local function talkToBriney()
  for _ = 1, 40 do
    local bx, by = objectAt(1)
    if not bx then return false end
    for _, d in ipairs({ { 0, 1, "Up" }, { 1, 0, "Left" }, { -1, 0, "Right" }, { 0, -1, "Down" } }) do
      local t = W.tile(bx + d[1], by + d[2])
      if t and t.col == 0 and W.plan(bx + d[1], by + d[2]) then
        W.go(bx + d[1], by + d[2], "briney")
        F.face(d[3]); F.press("A", 2); F.idle(12)
        if not W.hasControl() then return true end
        break
      end
    end
  end
  return false
end

local function devon()
  flag(0x94F, true); flag(0x90, true)       -- setup: the Stone Badge, the Devon Goods returned
  setVar(VAR_RUSTBORO, 5);
  W.warpScript(DEVON_3F, 2, 2)
  local met = playScene(function() return getVar(VAR_RUSTBORO) == 6 end, "devon_meet", 12000, "A")
  F.check("devon: Mr. Stone's own scene sends the scientist to the door", met, "var=" .. getVar(VAR_RUSTBORO))
  F.check("devon: Match Call is not known yet", not W.flagGet(FLAG_HAS_MATCH_CALL))
  if passToHub("devon_pass") then
    F.L("  the HUB PASS worked inside Devon")
    F.check("devon: Hoenn by the hub gate", cross(HOENN, "devon_back"), where())
    F.check("devon: the gate leads to Littleroot, not Rustboro", F.grp() == 1, where())
    W.warpScript(ROUTE104, 17, 52)
    F.check("devon: into Mr. Briney's cottage", W.through(17, 50, BRINEY, "briney_door"), where())
    F.check("devon: Mr. Briney answers", talkToBriney(), where())
    F.shot("briney")
    playScene(function() return getVar(VAR_RUSTBORO) == 8 end, "board", 6000, "A", true)
    local sailed = playScene(function() return W.mapIs(DEWFORD) end, "sail", 20000, "B")
    F.check("devon: ashore in Dewford", sailed, where() .. " var=" .. getVar(VAR_RUSTBORO))
    W.warpScript({ g = 0, m = 3 }, 11, 18)
    F.idle(60)
    F.shot("rustboro_after")
  else
    W.awaitControl(900)
    F.check("devon: still on Devon's third floor", W.mapIs(DEVON_3F), where())
    F.check("devon: walks down and out", W.legs({ { 2, 1, DEVON_2F }, { 14, 1, DEVON_1F } }, "devon_down"), where())
    W.go(5, 8, "devon_exit")
    for _ = 1, 200 do if W.mapIs({ g = 0, m = 3 }) then break end joypad.set({ Down = true }); emu.frameadvance() end
    joypad.set({})
    local ok = playScene(function() return getVar(VAR_RUSTBORO) == 7 end, "scientist", 9000, "A")
    F.check("devon: the scientist's scene ends", ok, where() .. " var=" .. getVar(VAR_RUSTBORO))
    F.check("devon: outside, the HUB PASS works again", passToHub("devon_out"), where())
    F.check("devon: Hoenn by the hub gate", cross(HOENN, "devon_back"), where())
  end
  F.check("devon: Match Call was learned", W.flagGet(FLAG_HAS_MATCH_CALL) and W.flagGet(FLAG_MATCH_CALL_MENU),
    "var=" .. getVar(VAR_RUSTBORO))
  F.check("devon: the field is walkable", W.walkable("devon_walk"), where())
end

-- Blaine beaten: Bill waits outside Cinnabar's gym and walks the player along the shore to his boat.
local function cinnabar()
  setVar(VAR_CINNABAR, 1); setVar(VAR_CINNABAR_2, 0)
  flag(FLAG_HIDE_CINNABAR_BILL, false); flag(FLAG_KANTO_BADGE_7, true)
  F.check("cinnabar: in Blaine's gym", W.warpScript(CINNABAR_GYM, 25, 21), where())
  if passToHub("cinnabar_pass") then
    F.L("  the HUB PASS worked inside the gym")
    F.check("cinnabar: Kanto by the hub gate", cross(KANTO, "cinnabar_kanto"), where())
    W.warpScript(ROUTE21_SOUTH, 15, 47)
    for _ = 1, 400 do
      if W.mapIs(CINNABAR) then break end
      joypad.set({ Down = true }); emu.frameadvance()
    end
    joypad.set({})
    F.check("cinnabar: Surf brings the player ashore from Route 21", W.mapIs(CINNABAR), where())
  else
    W.awaitControl(900)
    F.check("cinnabar: still in the gym", W.mapIs(CINNABAR_GYM), where())
    W.go(25, 22, "gym_exit")
    for _ = 1, 400 do
      if W.mapIs(CINNABAR) then break end
      joypad.set({ Down = true }); emu.frameadvance()
    end
    joypad.set({})
    F.check("cinnabar: out by the gym door", W.mapIs(CINNABAR), where())
  end
  -- Bill's question is answered YES by the A presses; stop once the boat has taken the player away.
  local _, trail = playScene(function() return W.mapIs(ONE_ISLAND) end, "cinnabar_scene", 9000, "A", true)
  local path, onIsland = table.concat(trail, " "), true
  for _, p in ipairs(trail) do
    local g, m, c = p:match("^(%d+)/(%d+)%(.*c(%-?%d+)$")
    if tonumber(g) == 37 and tonumber(m) ~= CINNABAR.m and tonumber(m) ~= ONE_ISLAND.m then onIsland = false end
    if tonumber(m) == CINNABAR.m and tonumber(c) > 0 and not p:find("(20,4)", 1, true) then onIsland = false end
  end
  F.check("cinnabar: Bill's boat reaches One Island", W.mapIs(ONE_ISLAND), where() .. " var=" .. getVar(VAR_CINNABAR))
  F.check("cinnabar: the walk to the boat stays on the shore", onIsland, path)
end

local function run(name, fn)
  if ONLY ~= "" and ONLY ~= name then return end
  F.L("== " .. name)
  if not W.mapIs(HUB) then F.check(name .. ": back to the hub", passToHub(name .. "_home"), where()) end
  W.createMon(130, 60, { 57, 19, 33, 0 })   -- setup: the gate wants a usable team; Gyarados knows Surf
  fn()
end

F.run(function()
  local ok, seen = setup()
  F.check("setup", ok, where())
  if ok then
    F.check("setup: first crossing gives the HUB PASS", cross(HOENN, "first"), where())
    for _, id in ipairs(select(2, F.keyItemSlot(0xFFFF))) do if not seen[id] then hubPass = id end end
    F.check("setup: a HUB PASS", hubPass ~= nil, tostring(hubPass))
    run("devon", devon)
    run("cinnabar", cinnabar)
  end
  F.finish()
end)
