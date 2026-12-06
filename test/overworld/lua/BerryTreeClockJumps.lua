-- Stress pass 18, timeevents2 lane. Berry trees in all three regions across the clock jumps a
-- player can actually cause, read through the tree's own script rather than out of the save.
--
-- UpdatePerMinute (src/clock.c) is the other half of DoTimeBasedEvents: it diffs
-- SaveBlock2.lastBerryTreeUpdate against gLocalTime, turns the difference into minutes, and hands
-- that to BerryTreeTimeUpdate (src/berry.c), which walks every planted tree one simulated minute
-- at a time. Two things in there are worth real input rather than a reading:
--
--   * the minute loop is `while (time > 0 && tree->stage != BERRY_STAGE_BERRIES)`, so a long jump
--     would be hundreds of thousands of iterations inside one map load if the guard above it did
--     not fire first. The guard is `minutes >= GetStageDurationByBerryType(berry) * 71`, which
--     blanks the tree instead. A year forward is the longest jump a wall clock allows, so it is
--     the case that decides whether the game freezes on a map load or just loses the trees.
--   * the whole update is skipped when `minutes < 0`, which is the clock wound BACK. The trees
--     must then be exactly as they were, and lastBerryTreeUpdate must not move either, or the
--     next forward step would double-count.
--
-- Three trees, one per region, each a real object on a real map, planted through the game's own
-- `setberrytree` script command and then READ BACK through the tree's own BerryTreeScript, which
-- leaves the stage it sees in VAR_0x8004. The save's own bytes are only used as a cross-check of
-- that reading.
--
--   Hoenn   Route 104  tree  8  object at (34,6)
--   Johto   Route 29   tree 90  object at (15,11)
--   Kanto   Route 24   tree 111 object at (3,7)
--
-- The clock lever is SaveBlock2.localTimeOffset, the field StartWallClock itself writes
-- (RtcCalcLocalTimeOffset, src/rtc.c): gLocalTime = sRtc - localTimeOffset, so winding the offset
-- BACK moves the clock FORWARD.
--
-- Run via
--   test/overworld/mgba-run.sh test/overworld/lua/BerryTreeClockJumps.lua pokemonworld.gba \
--     --out _pwtest/ --timeout 1800

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "BerryTreeClockJumps")

local HUB_GROUP = 100
local CONTEXT_RUNNING = 0
local FLAG_SYS_CLOCK_SET = 0x97D
local BERRY_TREE_STRIDE = 8          -- struct BerryTree, include/global.berry.h; asserted below
local STAGE_NO_BERRY, STAGE_PLANTED, STAGE_SPROUTED = 0, 1, 2
local STAGE_TALLER = 3
local BERRY_ID_CHERI, BERRY_ID_LUM = 1, 9
local SCR_OP_SETBERRYTREE, SCR_OP_WARP, SCR_OP_WAITSTATE, SCR_OP_END = 0x8A, 0x39, 0x27, 0x02

-- dayStage/dayRegrowth is exactly where one day must leave each tree, and it is berry-specific on
-- purpose. GetStageDurationByBerryType is growthDuration * 60 / 4, so a Cheri (12 hours) takes 180
-- minutes a stage and a Lum (48 hours) takes 720.
--
--   Cheri, from PLANTED, over 1440 minutes: four stages at 180 is 720 minutes to BERRIES, where
--   minutesUntilNextStage becomes 180 * 4 = 720. That consumes the rest of the day, and
--   BerryTreeGrow at BERRIES with OW_BERRY_IMMORTAL off drops the crop and restarts the tree at
--   SPROUTED with regrowthCount 1. So a day leaves a Cheri at SPROUTED having fruited once -- not
--   ripe, which is the answer a simpler expectation would have guessed wrong.
--   Lum, from PLANTED, over 1440 minutes: two stages at 720, so TALLER, never fruited.
--
-- Pinning both numbers is what makes the phase sensitive to the duration table at all: a build
-- that ignored growthDuration would land both trees in the same place.
local TREES = {
  { region = "Hoenn", grp = 0,  num = 19, id = 8,   berry = BERRY_ID_CHERI, x = 34, y = 7,
    dayStage = STAGE_SPROUTED, dayRegrowth = 1 },
  { region = "Johto", grp = 75, num = 2,  id = 90,  berry = BERRY_ID_CHERI, x = 15, y = 12,
    dayStage = STAGE_SPROUTED, dayRegrowth = 1 },
  { region = "Kanto", grp = 37, num = 43, id = 111, berry = BERRY_ID_LUM,   x = 3,  y = 8,
    dayStage = STAGE_TALLER,   dayRegrowth = 0 },
}

local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_RUNNING
end

-- struct BerryTree packs berry:7 + weeds:1 into byte 0 and stage:3 + mulch:4 + stopGrowth:1 into
-- byte 1 of an eight-byte entry.
local function treeAddr(id) return F.sb1() + S.SaveBlock1.berryTrees + id * BERRY_TREE_STRIDE end
local function treeBerry(id) return F.r8(treeAddr(id)) & 0x7F end
local function treeStage(id) return F.r8(treeAddr(id) + 1) & 0x07 end

local SCRIPT_BUF = S.gStringVar4 + 960
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function runScript(bytes)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
  F.idle(20)
end
local function scriptWarp(grp, num, x, y)
  local b = { SCR_OP_WARP, grp, num, 0xFF }; le16(b, x); le16(b, y)
  b[#b + 1] = SCR_OP_WAITSTATE; b[#b + 1] = SCR_OP_END
  runScript(b)
  for _ = 1, 1200 do
    F.idle(1)
    if F.grp() == grp and F.mapn() == num and hasControl() then return true end
  end
  return false
end

-- Plant all three through the game's own setberrytree, in one script.
--
-- setberrytree is ScrCmd_setberrytree -> PlantBerryTree(id, berry, stage, allowGrowth = FALSE),
-- and allowGrowth FALSE sets tree->stopGrowth, which BerryTreeTimeUpdate then skips. That is
-- right for the new-game seeding setberrytree exists for (those trees must stay ripe until the
-- player sees them) and wrong for this suite, which is about growth. PlantBerryTree's own comment
-- says "allowGrowth is always true for berry trees the player has planted", and the player's path
-- (ObjectEventInteractionPlantBerryTree) passes TRUE. So the one byte that differs between the
-- two callers is cleared here: stopGrowth is bit 7 of the same byte as stage:3 and mulch:4.
local function plantAll(stage)
  local b = {}
  for _, t in ipairs(TREES) do
    b[#b + 1] = SCR_OP_SETBERRYTREE; b[#b + 1] = t.id; b[#b + 1] = t.berry; b[#b + 1] = stage
  end
  b[#b + 1] = SCR_OP_END
  runScript(b)
  for _ = 1, 240 do F.idle(1); if hasControl() then break end end
  for _, t in ipairs(TREES) do
    local a = treeAddr(t.id) + 1
    F.w8(a, F.r8(a) & 0x7F)
  end
end
local function treeStopGrowth(id) return (F.r8(treeAddr(id) + 1) >> 7) & 1 end
-- regrowthCount:4 shares byte 5 with watered:4; it counts how many crops the tree has dropped.
local function treeRegrowth(id) return F.r8(treeAddr(id) + 5) & 0x0F end

local function offAddr() return F.sb2() + S.SaveBlock2.localTimeOffset end
local function localDays() return F.rs16(S.gLocalTime + S.Time.days) end
local function offDays() return F.rs16(offAddr() + S.Time.days) end
local function refreshClock() F.w16(S.gTimeUpdateCounter, 0); F.idle(30) end
-- Winding the offset back by n moves the clock n days on; a negative n moves it back.
local function windDays(n, tag)
  F.w16(offAddr() + S.Time.days, (offDays() - n) & 0xFFFF)
  refreshClock()
  F.L(string.format("  clock %s: gLocalTime.days=%d offset.days=%d", tag, localDays(), offDays()))
end

-- Walk up to the tree and press A. BerryTreeScript's first act is
-- ObjectEventInteractionGetBerryTreeData, which leaves the stage the GAME sees in VAR_0x8004, so
-- the talk is both the input and the reading.
local function talkToTree(t, tag)
  F.face("Up")
  F.w16(S.gSpecialVar_0x8004, 0xFFFF)
  local started = false
  for _ = 1, 6 do
    F.press("A", 2)
    for _ = 1, 40 do if not hasControl() then started = true break end F.idle(1) end
    if started then break end
  end
  F.check(tag .. ": the tree answers an A press", started, where())
  local frames = 0
  for i = 1, 4000 do
    frames = i
    if hasControl() and i > 120 then break end
    if i % 20 == 0 then F.press("B", 2) else F.idle(1) end
    if i % 600 == 0 and F.reportCrash(tag) then break end
  end
  F.idle(30)
  local seen = F.r16(S.gSpecialVar_0x8004)
  F.L(string.format("  %s: VAR_0x8004=%d save stage=%d berry=%d frames=%d",
    tag, seen, treeStage(t.id), treeBerry(t.id), frames))
  F.check(tag .. ": control returns", hasControl(), where())
  return seen, frames
end

-- A map load is what runs DoTimeBasedEvents, so the clock jump is only applied when the player
-- walks through a door. Each visit warps in and then talks.
local function visit(t, tag, wantStage, wantRegrowth)
  if not F.check(tag .. " " .. t.region .. ": warped to the tree", scriptWarp(t.grp, t.num, t.x, t.y), where()) then
    return
  end
  local seen, frames = talkToTree(t, tag .. " " .. t.region)
  F.check(tag .. " " .. t.region .. ": the tree's own script reports the stage the save holds",
    seen == treeStage(t.id), string.format("VAR_0x8004=%d save=%d", seen, treeStage(t.id)))
  if wantStage ~= nil then
    F.check(string.format("%s %s: the tree is at stage %d", tag, t.region, wantStage),
      treeStage(t.id) == wantStage,
      string.format("stage=%d berry=%d regrowth=%d frames=%d",
        treeStage(t.id), treeBerry(t.id), treeRegrowth(t.id), frames))
  end
  if wantRegrowth ~= nil then
    F.check(string.format("%s %s: the tree has fruited %d time(s)", tag, t.region, wantRegrowth),
      treeRegrowth(t.id) == wantRegrowth, "regrowth=" .. treeRegrowth(t.id))
  end
  F.check(tag .. " " .. t.region .. ": no crash screen", not F.reportCrash(tag))
end

F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot to the hub", false); F.finish(); return end
  F.check("the player is free before the clock work", F.ensureFree())
  local a = F.sb1() + S.SaveBlock1.flags + FLAG_SYS_CLOCK_SET // 8
  F.w8(a, F.r8(a) | (1 << (FLAG_SYS_CLOCK_SET % 8)))
  refreshClock()

  -- A fresh save's lastBerryTreeUpdate is still at the epoch while the console clock reads 8767
  -- days, so the FIRST map load hands BerryTreeTimeUpdate twelve million minutes and blanks every
  -- tree in the game. That is the backlog, not a clock jump: burn it here, before anything is
  -- planted, so each phase below measures only the jump it made.
  F.check("setup: a map load clears the fresh save's berry backlog",
    scriptWarp(TREES[1].grp, TREES[1].num, TREES[1].x, TREES[1].y), where())

  -- Planting proves the stride too: three trees 82 and 21 slots apart all read back the berry and
  -- the stage the script was told, which no wrong stride could do.
  plantAll(STAGE_PLANTED)
  for _, t in ipairs(TREES) do
    F.check("setup " .. t.region .. ": setberrytree planted the tree the save reads back",
      treeBerry(t.id) == t.berry and treeStage(t.id) == STAGE_PLANTED and treeStopGrowth(t.id) == 0,
      string.format("id=%d berry=%d stage=%d stopGrowth=%d",
        t.id, treeBerry(t.id), treeStage(t.id), treeStopGrowth(t.id)))
  end

  -- One day on: far short of either blanking guard (12,780 minutes for a Cheri, 51,120 for a
  -- Lum), so every tree must still be there, each exactly as far along as its own growthDuration
  -- allows -- see the table at the top for the arithmetic behind the two expected stages.
  windDays(1, "one day on")
  for _, t in ipairs(TREES) do visit(t, "one day on", t.dayStage, t.dayRegrowth) end

  -- A year on, from PLANTED. This is the longest jump a wall clock allows and the one that decides
  -- between a freeze and a blanked tree: 365 days is 525,600 simulated minutes, so the guard in
  -- BerryTreeTimeUpdate has to fire. Upstream pokeemerald blanks the tree, and so must this.
  plantAll(STAGE_PLANTED)
  windDays(365, "a year on")
  for _, t in ipairs(TREES) do visit(t, "a year on", STAGE_NO_BERRY) end
  F.check("a year on: the field is still walkable", F.step("Down") or F.step("Up"), where())

  -- And the clock wound BACK a day, which UpdatePerMinute must skip outright: same stage, same
  -- berry, nothing lost and nothing advanced.
  plantAll(STAGE_PLANTED)
  local beforeStage, beforeBerry = {}, {}
  for i, t in ipairs(TREES) do beforeStage[i], beforeBerry[i] = treeStage(t.id), treeBerry(t.id) end
  windDays(-1, "a day back")
  for i, t in ipairs(TREES) do
    visit(t, "a day back", beforeStage[i])
    F.check("a day back " .. t.region .. ": the berry is untouched", treeBerry(t.id) == beforeBerry[i],
      string.format("berry=%d want=%d", treeBerry(t.id), beforeBerry[i]))
  end
  F.check("a day back: the field is still walkable", F.step("Down") or F.step("Up"), where())
  F.check("no crash screen", not F.reportCrash("end"))
  F.finish()
end)
