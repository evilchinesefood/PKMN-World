-- A save that already lost Match Call gets it back. A HUB PASS out of Devon Corp used to skip the scientist
-- at the door (HubPassPendingExitScenes), and Mr. Briney's sail then moved Rustboro's story to 8, past the
-- only script that teaches Match Call. Such a save has state 8, FLAG_RECEIVED_POKENAV (Mr. Stone's scene,
-- which also brings Briney home) and no FLAG_HAS_MATCH_CALL; no other road leads there.
-- The suite makes that save by play: Mr. Stone's scene, a script warp to Route 104 in place of the old HUB
-- PASS, Briney's sail to Dewford, then the walk into Rustboro. Before it, the same walk before Mr. Stone's
-- scene, with a PokeNav from Johto's mother, must teach nothing.
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "MatchCallOldSaveRepair")
local W = require("livewalk").new(S, F, 24)
local HUB = { g = 100, m = 0 }
local VAR_RUSTBORO = 0x405A
local FLAG_HAS_MATCH_CALL, FLAG_MATCH_CALL_MENU, FLAG_RECEIVED_POKENAV = 0x12F, 0x130, 0xBC
local RUSTBORO, DEVON_3F = { g = 0, m = 3 }, { g = 11, m = 2 }
local ROUTE104, BRINEY, DEWFORD = { g = 0, m = 19 }, { g = 17, m = 0 }, { g = 0, m = 11 }
local function where() return W.where() end
local function state() return "var=" .. W.varGet(VAR_RUSTBORO) .. " has=" .. tostring(W.flagGet(FLAG_HAS_MATCH_CALL)) .. " menu=" .. tostring(W.flagGet(FLAG_MATCH_CALL_MENU)) end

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

-- Page a scene with `key` until `done` holds.
local function playScene(done, frames, key)
  for i = 1, frames // 4 do
    if done() then return true end
    if i % 12 == 0 then F.press(key, 2) else F.idle(4) end
  end
  return done()
end
-- Walk off Route 104's north edge into Rustboro.
local function intoRustboro(tag)
  F.check(tag .. ": on Route 104", W.warpScript(ROUTE104, 16, 3) and W.awaitControl(600), where())
  for _ = 1, 400 do
    if W.mapIs(RUSTBORO) then break end
    joypad.set({ Up = true }); emu.frameadvance()
  end
  joypad.set({}); F.idle(60)
  F.check(tag .. ": walks into Rustboro", W.mapIs(RUSTBORO) and W.awaitControl(600), where())
end

F.run(function()
  F.check("boot", F.boot(HUB.g), where())
  W.createMon(130, 60, { 57, 33, 0, 0 })
  W.flagSet(FLAG_MATCH_CALL_MENU, true)      -- Johto's mother sets this one with her PokeNav
  intoRustboro("new")
  F.check("new: nothing is taught before Devon", not W.flagGet(FLAG_HAS_MATCH_CALL), state())
  W.flagSet(0x94F, true); W.flagSet(0x90, true); W.varSet(VAR_RUSTBORO, 5)   -- Stone Badge, goods returned
  intoRustboro("before")
  F.check("before: nothing is taught before Mr. Stone's scene", not W.flagGet(FLAG_HAS_MATCH_CALL) and W.varGet(VAR_RUSTBORO) == 5, state())
  W.flagSet(FLAG_MATCH_CALL_MENU, false)

  W.warpScript(DEVON_3F, 2, 2)
  F.check("lost: Mr. Stone's scene plays", playScene(function() return W.varGet(VAR_RUSTBORO) == 6 and W.hasControl() end, 12000, "A"), state())
  W.warpScript(ROUTE104, 17, 52)             -- the old HUB PASS's way round the scientist
  F.check("lost: into Mr. Briney's cottage", W.through(17, 50, BRINEY, "briney_door"), where())
  F.check("lost: Mr. Briney answers", talkToBriney(), where())
  F.check("lost: he sets sail", playScene(function() return W.varGet(VAR_RUSTBORO) == 8 end, 6000, "A"), state())
  F.check("lost: ashore in Dewford", playScene(function() return W.mapIs(DEWFORD) and W.hasControl() end, 20000, "B"), where())
  F.check("lost: the save has no Match Call", W.flagGet(FLAG_RECEIVED_POKENAV) and not W.flagGet(FLAG_HAS_MATCH_CALL), state())
  intoRustboro("repair")
  F.check("repair: Match Call is there", W.flagGet(FLAG_HAS_MATCH_CALL) and W.flagGet(FLAG_MATCH_CALL_MENU), state())
  F.check("repair: the story stays where it was", W.varGet(VAR_RUSTBORO) == 8, state())
  F.check("repair: the field is walkable", W.walkable("walk"), where())
  F.shot("repair_field")
  F.finish()
end)
