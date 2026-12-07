-- The National Park gate's attendant keeps every Pokemon but the lead for the Bug-Catching Contest
-- (SavePlayerParty, then remove5mons) and walks the player to the park door. A Pokemon chosen with
-- the party menu's Follow that the attendant keeps must not walk on behind the player in the gate:
-- it is no longer in the party. The lead, which goes into the contest, may keep walking, as the
-- follower does in the source game (where the follower is always the lead).
--
-- Each frame from talking to the attendant until the park loads is sampled. Once the party is down
-- to the lead, no frame may show the kept Pokemon as a shown follower. Scenarios:
--   lead          - no choice: the lead follows and keeps walking to the door (control).
--   south_west    - Spearow (third) chosen; the south attendant, entered facing west.
--   south_north   - the same attendant entered facing north.
--   east_east     - the east attendant, entered facing east.
--   east_north    - the east attendant entered facing north.
-- In the park the lead follows. Every chosen scenario then retires, and Spearow must follow again
-- at the gate with the team back (the choice is kept, as BugContestKeepsChosenFollower checks).
--
-- Setup builds the party (Wobbuffet, Rattata, Spearow at level 20), sets Johto and clears the
-- daily contest flag, and warps to the gate. Follow, the walk to the attendant, every message,
-- the walk to the door and the retire are real input.
-- `PW_BCGATE_ONLY=<text>` runs the scenarios whose name contains it.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/BugContestGateHeldFollower.lua <rom.gba>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "BugContestGateHeldFollower")

local ONLY = os.getenv("PW_BCGATE_ONLY")
local REGION_JOHTO = 2
local GATE_G, GATE_M = 83, 7
local CONTEST_G, CONTEST_M = 83, 5
local CONTEXT_RUNNING = 0
local FLAG_SYS_POKEMON_GET = 0x948
local FLAG_SYS_BUG_CONTEST_MODE = 0x948 + 0x21
local DAILY_CONTEST_BIT = 0xC1
local FOLLOWER = 0xFE
local OBJ_EVENT_MON = 0x4000
local USM_ICO_PARTY = 1
local SPECIES_RATTATA, SPECIES_SPEAROW, SPECIES_WOBBUFFET = 19, 21, 202
local MOVE_TACKLE = 33
local A, C = SPECIES_WOBBUFFET, SPECIES_SPEAROW

local function count() return F.r8(S.gPartiesCount) end
local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function inContest() return F.grp() == CONTEST_G and F.mapn() == CONTEST_M end
local function atGate() return F.grp() == GATE_G and F.mapn() == GATE_M end
local function sb1Flag(id)
  return (F.r8(F.sb1() + S.SaveBlock1.flags + (id // 8)) & (1 << (id % 8))) ~= 0
end
local function contestMode() return sb1Flag(FLAG_SYS_BUG_CONTEST_MODE) end
local function johtoFlagClear(id)
  local a, m = F.sb3() + S.SaveBlock3.johtoFlags + (id - 0x6000) // 8, 1 << (id % 8)
  F.w8(a, F.r8(a) & ~m & 0xFF)
end
local function setJohto()
  F.w32(S.gCurrentRegion, REGION_JOHTO)
  F.w8(F.sb2() + S.SaveBlock2.currentRegion, REGION_JOHTO)
end
local function followerSlot() return F.r8(F.sb2() + S.SaveBlock2.followerSlot) end
local function species(i)
  local a = S.gParties + i * S.Pokemon.size
  local p = F.r32(a)
  local s0 = F.r8(S.sSubstructOffsets + p % 24) * 3
  return (F.r32(a + 32 + s0 * 4) ~ p ~ F.r32(a + 4)) & 0x7FF
end
local function partyList()
  local t = {}
  for i = 0, count() - 1 do t[#t + 1] = tostring(species(i)) end
  return table.concat(t, ",")
end

local SCRIPT_BUF = S.gStringVar4 + 960
local function runScript(bytes)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
end
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end
local function createMon(sp, level, moves)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = 6
  le16(b, sp); le16(b, level)
  le32(b, (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
  for k = 1, 4 do le16(b, moves[k] or 0) end
  b[#b + 1] = 0x02
  runScript(b); F.idle(20)
end

-- The follower object: species (-1 when it shows no Pokemon), shown, tile.
local function folState()
  for i = 0, 15 do
    local o = S.gObjectEvents + i * S.ObjectEvent.stride
    if (F.r8(o) & 1) ~= 0 and F.r8(o + S.ObjectEvent.localId) == FOLLOWER then
      local gfx = F.r16(o + S.ObjectEvent.graphicsId)
      return { species = (gfx & OBJ_EVENT_MON) ~= 0 and (gfx & 0x0FFF) or -1,
               shown = ((F.r8(o + 1) >> 5) & 1) == 0, x = F.rs16(o + 0x10) - 7, y = F.rs16(o + 0x12) - 7 }
    end
  end
end
local function folStr(f)
  if not f then return "none" end
  return string.format("%d %s@(%d,%d)", f.species, f.shown and "shown" or "hidden", f.x, f.y)
end

local function drain(tries)
  for i = 1, tries or 40 do
    F.press("B", 3); F.idle(20)
    if i % 5 == 0 and F.ensureFree() then return true end
  end
  return F.ensureFree()
end
local function menuMax() return F.rs8(S.sMenu + S.Menu.maxCursorPos) end
local function partyFollow(slot, tag)
  F.press("Start", 2); F.idle(60)
  if not F.selectStartIcon(USM_ICO_PARTY) then return false end
  F.press("A", 2); F.idle(90)
  if F.cb2() ~= (S.CB2_UpdatePartyMenu & ~1) then return false end
  for _ = 1, slot do F.press("Down", 2); F.idle(12) end
  F.press("A", 2); F.idle(40)
  -- The list ends Follow, Nickname, Cancel; a nine-row list leaves Nickname out (src/swsh_party_menu.c)
  local follow = menuMax() >= 8 and menuMax() - 1 or menuMax() - 2
  for _ = 1, 12 do
    if F.mcur() == follow then break end
    F.press("Down", 2); F.idle(12)
  end
  F.shot(tag .. "_follow_row")
  F.press("A", 2); F.idle(60)
  F.press("A", 2); F.idle(40)
  for _ = 1, 4 do
    F.press("B", 2); F.idle(60)
    if F.ow() then break end
  end
  return drain(20)
end

-- gStringVar4 as plain text, for the end-of-contest lines.
local CH = { [0x00] = " ", [0x1B] = "e", [0xAB] = "!", [0xAC] = "?", [0xAD] = ".", [0xAE] = "-", [0xB0] = "...",
             [0xB8] = ",", [0xB4] = "'", [0xFE] = " ", [0xFA] = " ", [0xFB] = " " }
for i = 0, 25 do CH[0xBB + i] = string.char(65 + i); CH[0xD5 + i] = string.char(97 + i) end
for i = 0, 9 do CH[0xA1 + i] = string.char(48 + i) end
local function text()
  local t = {}
  for i = 0, 400 do
    local c = F.r8(S.gStringVar4 + i)
    if c == 0xFF then break end
    t[#t + 1] = CH[c] or "#"
  end
  return (table.concat(t):gsub("%s+", " "))
end
local function pageToGate(tag)
  local last = text()
  local said = {}
  for _ = 1, 3000 do
    if F.reportCrash(tag .. "_after") then break end
    local t = text()
    if t ~= last and t ~= "" then last = t; said[#said + 1] = t end
    if atGate() and not contestMode() then break end
    F.press("A", 2); F.idle(12)
  end
  drain(30)
  return table.concat(said, " | ")
end

-- entry = { warp = gate warp id, path = waypoints to the attendant, face = direction, retire = fn }.
local function retireSouth() F.leg(13, 48); F.step("Down") end
local function retireEast() F.leg(39, 19); F.face("Right"); F.press("A", 3); F.idle(30) end
local SOUTH_WEST = { warp = 0, path = { { 4, 2 } }, face = "Left", retire = retireSouth }
local SOUTH_NORTH = { warp = 0, path = { { 7, 3 }, { 3, 3 } }, face = "Up", retire = retireSouth }
local EAST_EAST = { warp = 3, path = { { 37, 7 }, { 37, 2 } }, face = "Right", retire = retireEast }
local EAST_NORTH = { warp = 3, path = { { 38, 7 }, { 38, 3 } }, face = "Up", retire = retireEast }

local function toGate(tag, warp)
  local ok = F.warpTo(0, 8, 3, 0, 0, 7, 0, 0, warp, GATE_G, GATE_M, "gate_" .. tag)
  setJohto()
  johtoFlagClear(0x6000 + DAILY_CONTEST_BIT)
  drain(10)
  return F.check(tag .. ": warped to the National Park gate", ok and atGate(), where())
end

-- Talk to the attendant and page into the park, sampling the follower on every frame.
local function enterSampled(tag, entry, want)
  F.route(entry.path, tag .. "_to_attendant"); F.face(entry.face)
  local f0 = folState()
  F.check(tag .. ": " .. (want == C and "the chosen Spearow" or "the lead") .. " follows to the attendant",
    f0 ~= nil and f0.shown and f0.species == want, folStr(f0) .. " party=" .. partyList())
  F.press("A", 3)
  local taken, kept, lead, first, shotWalk = 0, 0, 0, nil, false
  local x0, y0 = F.pos()
  for i = 1, 6000 do
    if inContest() and F.ow() then break end
    if atGate() and count() == 1 then
      taken = taken + 1
      local f = folState()
      if f and f.shown and f.species ~= species(0) then
        kept = kept + 1
        if not first then
          local x, y = F.pos()
          first = string.format("frame %d: follower %s, player (%d,%d), party %s", taken, folStr(f), x, y, partyList())
        end
      elseif f and f.shown then
        lead = lead + 1
      end
      local x, y = F.pos()
      if not shotWalk and (x ~= x0 or y ~= y0) then F.shot(tag .. "_walk"); shotWalk = true end
    end
    if i % 18 == 0 then joypad.set({ A = true }) else joypad.set({}) end
    emu.frameadvance()
    if i % 120 == 0 and F.reportCrash(tag) then break end
  end
  joypad.set({})
  F.L(string.format("  %s: %d frames with the team taken, kept Pokemon shown %d, lead shown %d", tag, taken, kept, lead))
  F.check(tag .. ": the attendant takes the team down to the lead", taken > 0, "party=" .. partyList())
  F.check(tag .. ": no Pokemon the attendant keeps walks on in the gate", kept == 0, first or "")
  drain(30)
  F.check(tag .. ": in the park in contest mode", inContest() and contestMode(), where())
  F.step("Down"); F.step("Up")
  local f = folState()
  F.shot(tag .. "_park")
  F.check(tag .. ": in the park the lead follows", f ~= nil and f.shown and f.species == A, folStr(f))
  return lead
end

local function chosen(tag, entry)
  if not toGate(tag, entry.warp) then return end
  if followerSlot() ~= 3 then partyFollow(2, tag) end
  F.check(tag .. ": Follow chosen on Spearow", followerSlot() == 3, "slot=" .. followerSlot())
  enterSampled(tag, entry, C)
  entry.retire()
  local said = pageToGate(tag)
  F.check(tag .. ": retired back to the gate with the team", atGate() and not contestMode() and count() == 3,
    where() .. " party=" .. partyList() .. " said=" .. said)
  F.step("Down"); F.step("Up")
  local f = folState()
  F.shot(tag .. "_after")
  F.check(tag .. ": the chosen Spearow follows again after the contest", f ~= nil and f.shown and f.species == C
    and followerSlot() == 3, folStr(f) .. " slot=" .. followerSlot())
end

local function scLead()
  local tag = "lead"
  if not toGate(tag, 0) then return end
  F.check(tag .. ": no choice made", followerSlot() == 0, "slot=" .. followerSlot())
  local shown = enterSampled(tag, SOUTH_WEST, A)
  F.check(tag .. ": the lead keeps walking to the park door", shown > 0, "frames shown=" .. shown)
  retireSouth()
  pageToGate(tag)
end

local SCENARIOS = {
  { "lead", scLead },
  { "south_west", function() chosen("south_west", SOUTH_WEST) end },
  { "south_north", function() chosen("south_north", SOUTH_NORTH) end },
  { "east_east", function() chosen("east_east", EAST_EAST) end },
  { "east_north", function() chosen("east_north", EAST_NORTH) end },
}

F.run(function()
  if not F.boot(100) then F.check("boot to the hub", false); F.finish(); return end
  createMon(SPECIES_WOBBUFFET, 20, { MOVE_TACKLE })
  createMon(SPECIES_RATTATA, 20, { MOVE_TACKLE })
  createMon(SPECIES_SPEAROW, 20, { MOVE_TACKLE })
  runScript({ 0x29, FLAG_SYS_POKEMON_GET & 0xFF, FLAG_SYS_POKEMON_GET >> 8, 0x02 }); F.idle(10)
  drain(10)
  F.check("setup: Wobbuffet, Rattata, Spearow", count() == 3 and species(0) == A and species(2) == C, "party=" .. partyList())
  for _, sc in ipairs(SCENARIOS) do
    if not ONLY or sc[1]:find(ONLY, 1, true) then sc[2]() end
  end
  F.L("frames used: " .. emu.framecount())
  F.check("no crash", not F.crashScreen())
  F.finish()
end)
