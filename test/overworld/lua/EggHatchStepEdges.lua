-- Where and how an Egg hatches: the hatch step against the tiles and states that also act on a step.
--
-- The hatch is a step-count script. A trainer who sees the player, a coordinate trigger and a warp
-- tile all run before it on the same step, and the Safari Zone's step limit runs after it. Each case
-- arms the hatch (the Egg has no cycles left and the Day Care step counter is one short) and takes
-- the step by real input: onto a warp tile (the warp wins, the Egg hatches on the first step after
-- it), off a ledge, into a trainer's line of sight (the battle wins, the Egg hatches on the first
-- step after it), onto the World Transit hub's stairs trigger (the same), the first Surf step after
-- a Surf mount and the step that leaves the water, in each of the three Safari Zones and on the
-- Safari's last step, in a Battle Frontier lobby, one step after a save and a soft reset, with the
-- nickname prompt answered YES and a name typed, with the NICKNAMES option off, and with a seeded
-- mash of every button at Instant and Mid text, the Egg first and second.
--
-- Every case asserts that a real step started the scene, that exactly one Egg hatched into Togepi
-- with a valid checksum, the rest of the party, no crash screen, control back and a walkable field,
-- plus what the case itself is about (the step that must not hatch, the map after a warp, the Surf
-- state, the Safari counters, the saved state, the typed name).
--
-- Setup is debug-side: the party from `createmon` and `giveegg`, the Egg's cycles and the step
-- counter, a coordinate warp, and EnterSafariMode with the flags each Safari gate sets. The hatch
-- step and everything after it are real input.
--
-- `PW_HATCH_ONLY=<text>` runs matching cases, `PW_HATCH_SEED=<n>` reseeds the mashes.
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "EggHatchStepEdges")

local HUB = 100
local MON = S.Pokemon.size
local PARTY_SIZE = 6
local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local REGION_KANTO, REGION_JOHTO, REGION_HOENN = 1, 2, 3
local TEXT_MID, TEXT_INSTANT = 1, 3
local FLAG_SYS_POKEMON_GET = 0x948
local FLAG_SYS_SAFARI_MODE = 0x948 + 0x2C
local VAR_REPEL_STEP_COUNT = 0x4021
local VAR_FRIENDSHIP_STEP_COUNTER = 0x402A
local STEP_COUNTER = 2 * 140 + 4
local SPECIES_TOGEPI, SPECIES_LAPRAS = 175, 131
local MOVE_SURF, MOVE_ICE_BEAM = 57, 58
local ITEM_SURF_TOOL = 876
local AVATAR_SURFING = 1 << 3
local USM_ICO_SAVE = 7
local SAVE_SENTINEL = 0xBEEF
local ONLY = os.getenv("PW_HATCH_ONLY") or ""
local SEED = tonumber(os.getenv("PW_HATCH_SEED") or "") or 0x4A7C

-- ---- memory -------------------------------------------------------------------------------------
local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function at(g, n, x, y) local px, py = F.pos(); return F.grp() == g and F.mapn() == n and px == x and py == y end
local function partyCount() return F.r8(S.gPartiesCount) end
local function slot(i) return S.gParties + i * MON end
local function blob(a, n)
  local t = {}
  for o = 0, n - 4, 4 do t[#t + 1] = string.pack("<I4", F.r32(a + o)) end
  return table.concat(t)
end
local function order(p)
  local o = {}
  for i = 0, 3 do o[i] = F.r8(S.sSubstructOffsets + i * 24 + p % 24) * 3 end
  return o
end
local function words(a)
  local key = F.r32(a) ~ F.r32(a + 4)
  local w = {}
  for i = 0, 11 do w[i] = F.r32(a + 32 + i * 4) ~ key end
  return w, order(F.r32(a))
end
local function info(i)
  local a = slot(i)
  local w, o = words(a)
  local sum = 0
  for k = 0, 11 do sum = sum + (w[k] & 0xFFFF) + (w[k] >> 16) end
  return {
    species = w[o[0]] & 0x7FF,
    friendship = (w[o[0] + 2] >> 8) & 0xFF,
    egg = ((w[o[3] + 1] >> 30) & 1) == 1,
    ok = (sum & 0xFFFF) == F.r16(a + 28),
  }
end
local function describe(i)
  local m = info(i)
  return string.format("[%d] sp=%d egg=%s fr=%d sum=%s", i, m.species, tostring(m.egg), m.friendship, m.ok and "ok" or "BAD")
end
local function nickname(i)
  local t = {}
  for k = 0, 9 do t[#t + 1] = string.format("%02X", F.r8(slot(i) + 8 + k)) end
  return table.concat(t, " ")
end
local function writeWord(a, idx, v)
  local key = F.r32(a) ~ F.r32(a + 4)
  local old = F.r32(a + 32 + idx * 4) ~ key
  F.w32(a + 32 + idx * 4, v ~ key)
  local d = (v & 0xFFFF) + (v >> 16) - (old & 0xFFFF) - (old >> 16)
  F.w16(a + 28, (F.r16(a + 28) + d) & 0xFFFF)
end
local function setCycles(i, v)
  local a = slot(i)
  local w, o = words(a)
  writeWord(a, o[0] + 2, (w[o[0] + 2] & ~0xFF00) | ((v & 0xFF) << 8))
end
local function stepCounter() return F.r32(F.sb1() + S.SaveBlock1.daycare + STEP_COUNTER) end

local function flag(id)
  if id >= 0x6000 then
    local off = id - 0x6000
    return (F.r8(F.sb3() + S.SaveBlock3.johtoFlags + off // 8) & (1 << (off % 8))) ~= 0
  end
  return (F.r8(F.sb1() + S.SaveBlock1.flags + id // 8) & (1 << (id % 8))) ~= 0
end
local function setRegion(r)
  F.w8(F.sb2() + S.SaveBlock2.currentRegion, r)
  F.w32(S.gCurrentRegion, r)
end
local function setOption(field, mask, v)
  local a = F.sb2() + field
  F.w16(a, (F.r16(a) & ~mask) | v)
end
local function setTextSpeed(v) setOption(S.SaveBlock2.optionsU16, 7, v) end
local function setNicknamesOff(off) setOption(S.SaveBlock2.ratesU16, 1 << 5, off and (1 << 5) or 0) end
-- Battle style SET and animations off, so a trainer battle is a few presses of A.
local function quickBattles() setOption(S.SaveBlock2.optionsU16, 3 << 9, 3 << 9) end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function awaitControl(n)
  local steady = 0
  for i = 1, n or 900 do
    if hasControl() then steady = steady + 1 else steady = 0 end
    if steady >= 20 then return true end
    if i % 30 == 0 then F.press("B", 2) else emu.frameadvance() end
  end
  return false
end
local function surfing() return (F.r8(S.gPlayerAvatar) & AVATAR_SURFING) ~= 0 end
local function inBattle() return F.cb2() == (S.BattleMainCB2 & ~1) end
local function inNaming() return F.cb2() == (S.CB2_NamingScreen & ~1) end

-- ---- injected scripts (setup only) --------------------------------------------------------------
local SCRIPT_BUF = S.gStringVar4 + 960
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end
local function runScript(bytes)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
  for _ = 1, 300 do F.idle(1); if F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN then break end end
end
local function setflag(id) local b = { 0x29 }; le16(b, id); b[#b + 1] = 0x02; runScript(b) end
local function setvar(id, v) local b = { 0x16 }; le16(b, id); le16(b, v); b[#b + 1] = 0x02; runScript(b) end
local function addItem(id, qty) local b = { 0x44 }; le16(b, id); le16(b, qty); b[#b + 1] = 0x02; runScript(b) end
local function giveEgg(species) local b = { 0x7A }; le16(b, species); b[#b + 1] = 0x02; runScript(b) end
local function createmon(species, level, moves)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = PARTY_SIZE
  le16(b, species); le16(b, level)
  le32(b, (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
  for k = 1, 4 do le16(b, moves[k] or 0) end
  b[#b + 1] = 0x02
  runScript(b)
end
local function clearParty()
  for i = 0, PARTY_SIZE - 1 do for o = 0, MON - 4, 4 do F.w32(slot(i) + o, 0) end end
  F.w8(S.gPartiesCount, 0)
end
-- warp (optionally after a native call such as EnterSafariMode), waitstate, end
local function warp(g, n, x, y, native)
  for _ = 1, 30 do
    if hasControl() then break end
    F.press("B", 2); F.idle(20)
  end
  local b = {}
  if native then b[#b + 1] = 0x23; le32(b, native | 1) end
  b[#b + 1] = 0x39; b[#b + 1] = g; b[#b + 1] = n; b[#b + 1] = 0xFF; le16(b, x); le16(b, y)
  b[#b + 1] = 0x27; b[#b + 1] = 0x02
  runScript(b)
  for _ = 1, 600 do
    F.idle(4)
    if at(g, n, x, y) and hasControl() then F.idle(30); return true end
  end
  return false
end

-- ---- save and soft reset ------------------------------------------------------------------------
local function saveNow()
  for try = 1, 3 do
    awaitControl(1800)
    F.w16(S.gSaveAttemptStatus, SAVE_SENTINEL)
    F.press("Start", 2); F.idle(60)
    if F.selectStartIcon(USM_ICO_SAVE) then
      for i = 1, 3000 do
        if F.r16(S.gSaveAttemptStatus) ~= SAVE_SENTINEL then
          F.idle(30)
          for _ = 1, 6 do F.press("B", 2); F.idle(20) end
          if F.r16(S.gSaveAttemptStatus) == 1 then return awaitControl(900) end
          break
        end
        if i % 20 == 1 then joypad.set({ A = true }) else joypad.set({}) end
        emu.frameadvance()
      end
    end
    F.L("  save attempt " .. try .. " failed")
    for _ = 1, 6 do F.press("B", 2); F.idle(20) end
  end
  return false
end
local function resetAndContinue()
  local before = F.cb2()
  for held = 1, 600 do
    joypad.set({ A = true, B = true, Start = true, Select = true }); emu.frameadvance()
    if held >= 10 and F.cb2() ~= before then break end
  end
  joypad.set({})
  F.idle(60)
  return F.boot(nil, true) and awaitControl(1200)
end

-- ---- the hatch ----------------------------------------------------------------------------------
local rngState = 1
local function seedFor(tag)
  local h = SEED
  for i = 1, #tag do h = (h * 31 + tag:byte(i)) & 0x7FFFFFFF end
  rngState = h ~= 0 and h or 1
end
local function rnd(n)
  rngState = (rngState * 1103515245 + 12345) & 0x7FFFFFFF
  return (rngState >> 8) % n
end
local MASH = { "A", "A", "B", "B", "Up", "Down", "Left", "Right", "L", "R", "Start", "Select" }

-- Party: a level 100 Lapras (Surf, Ice Beam) leads, a Togepi Egg follows. `eggFirst` swaps them.
-- Level 100 so a trainer battle can never level it up into a move prompt.
local EGG = 1
local function buildParty(eggFirst)
  clearParty()
  if eggFirst then
    giveEgg(SPECIES_TOGEPI); createmon(SPECIES_LAPRAS, 100, { MOVE_SURF, MOVE_ICE_BEAM })
    EGG = 0
  else
    createmon(SPECIES_LAPRAS, 100, { MOVE_SURF, MOVE_ICE_BEAM }); giveEgg(SPECIES_TOGEPI)
    EGG = 1
  end
  setvar(VAR_REPEL_STEP_COUNT, 0x3FFF)
  return partyCount() == 2 and info(EGG).egg
end
-- The friendship walk counter is reset too, so the step after this can never be the 128th that
-- raises every party member's friendship and the bystanders can be compared byte for byte.
local function arm()
  setvar(VAR_FRIENDSHIP_STEP_COUNTER, 0)
  setCycles(EGG, 0)
  F.w32(F.sb1() + S.SaveBlock1.daycare + STEP_COUNTER, 255)
end
local function armed() return info(EGG).egg and stepCounter() == 255 end
local function others()
  local t = {}
  for i = 0, partyCount() - 1 do if i ~= EGG then t[#t + 1] = { i, blob(slot(i), MON) } end end
  return t
end

-- Drive the scene to the field. "B" pages it and declines the nickname. "quiet" pages only the
-- field's "Huh?" and then touches nothing. "name" answers YES, types two letters and confirms.
-- "mash" is a seeded mash of every button. Returns whether the scene ran and control came back.
local function driveHatch(tag, mode)
  local sawScene, named = false, false
  for i = 1, 9000 do
    if not F.ow() then sawScene = true end
    if sawScene and i > 60 and hasControl() and not info(EGG).egg then
      F.idle(20)
      if hasControl() then return true, true end
    end
    if i % 60 == 0 and F.reportCrash(tag) then return sawScene, false end
    local btn
    if mode == "mash" then
      if not hasControl() and rnd(3) == 0 then btn = MASH[rnd(#MASH) + 1] end
    elseif mode == "quiet" then
      if F.ow() and not sawScene and i % 14 == 0 then btn = "B" end
    elseif mode == "name" and inNaming() and not named then
      F.idle(200)
      for _, b in ipairs({ "A", "A", "Start", "A" }) do F.press(b, 2); F.idle(60) end
      named = true
    elseif i % 14 == 0 then
      btn = (mode == "name" and not named) and "A" or "B"
    end
    joypad.set(btn and { [btn] = true } or {})
    emu.frameadvance()
  end
  joypad.set({})
  F.shot(tag:gsub("%W", "_") .. "_stuck")
  return sawScene, false
end

-- One step by a tap: the button is released as soon as the step starts, so a fast Surf can never
-- carry the player a second tile. Returns whether the player moved.
local function tap(dir)
  local x0, y0 = F.pos()
  for _ = 1, 30 do
    joypad.set({ [dir] = true }); emu.frameadvance()
    local x, y = F.pos()
    if x ~= x0 or y ~= y0 then joypad.set({}); F.idle(24); return true end
  end
  joypad.set({}); F.idle(4)
  return false
end
local function stepAny(dirs)
  for _, dir in ipairs(dirs) do if F.step(dir) then return true end end
  return false
end
local function walkable(tag)
  F.check(tag .. ": the field is walkable", stepAny({ "Left", "Right", "Up", "Down" }), where())
end

-- The common verdict for a hatch that should have happened.
local function expectHatched(tag, sawScene, back, kept)
  local m = info(EGG)
  F.L("  " .. tag .. ": " .. describe(EGG) .. " at " .. where())
  F.check(tag .. ": the hatch scene ran", sawScene)
  F.check(tag .. ": control returns", back, where())
  F.check(tag .. ": one Togepi hatched with a valid checksum", m.species == SPECIES_TOGEPI and not m.egg and m.ok, describe(EGG))
  local same, bad = partyCount() == #kept + 1, ""
  for _, k in ipairs(kept) do
    if blob(slot(k[1]), MON) ~= k[2] then same = false; bad = bad .. " slot " .. k[1] .. " changed" end
  end
  F.check(tag .. ": the rest of the party is untouched", same, "count=" .. partyCount() .. bad)
  F.check(tag .. ": no crash screen", not F.crashScreen())
end

-- Every case starts on Route 45 unless it says otherwise: (10,6) has open ground below it.
local function onRoute45(tag, x, y)
  setRegion(REGION_JOHTO)
  return F.check(tag .. ": reach Route 45", warp(93, 1, x or 10, y or 6), where())
end

local CASES = {}
local function case(tag, fn) CASES[#CASES + 1] = { tag = tag, fn = fn } end

-- An ordinary hatch with Instant text, the scene paged with B, as the control for the rest.
case("plain instant", function(tag)
  setTextSpeed(TEXT_INSTANT)
  if not onRoute45(tag) then return end
  if not F.check(tag .. ": party built", buildParty(false), describe(EGG)) then return end
  local kept = others()
  arm()
  local stepped = F.step("Down")
  local saw, back = driveHatch(tag, "B")
  F.check(tag .. ": a real step started it", stepped, where())
  expectHatched(tag, saw, back, kept)
  F.shot("plain_after")
  walkable(tag)
end)

-- The nickname prompt answered YES: A twice on the naming screen (the keyboard drops to lower case
-- after the first capital), Start, OK. The nickname must be "Aa".
case("nickname typed", function(tag)
  setTextSpeed(TEXT_MID)
  setNicknamesOff(false)
  if not onRoute45(tag) then return end
  if not F.check(tag .. ": party built", buildParty(false), describe(EGG)) then return end
  local kept = others()
  arm()
  local stepped = F.step("Down")
  local saw, back = driveHatch(tag, "name")
  F.check(tag .. ": a real step started it", stepped, where())
  expectHatched(tag, saw, back, kept)
  local n = nickname(EGG)
  F.check(tag .. ": the typed name is the nickname", n:sub(1, 8) == "BB D5 FF", n)
  walkable(tag)
end)

-- NICKNAMES off: no prompt, so the scene must come back to the field with nothing pressed.
case("nicknames off", function(tag)
  setTextSpeed(TEXT_MID)
  setNicknamesOff(true)
  if not onRoute45(tag) then return end
  if not F.check(tag .. ": party built", buildParty(false), describe(EGG)) then return end
  local kept = others()
  arm()
  local stepped = F.step("Down")
  local saw, back = driveHatch(tag, "quiet")
  setNicknamesOff(false)
  F.check(tag .. ": a real step started it", stepped, where())
  expectHatched(tag, saw, back, kept)
  F.check(tag .. ": the nickname is the species name", nickname(EGG):sub(1, 2) ~= "FF" and nickname(EGG):sub(1, 2) ~= "00", nickname(EGG))
  walkable(tag)
end)

-- The step onto the Dark Cave mouth: the warp runs, the Egg waits, and hatches on the first step inside.
case("warp tile", function(tag)
  setTextSpeed(TEXT_MID)
  if not onRoute45(tag, 14, 5) then return end
  if not F.check(tag .. ": party built", buildParty(false), describe(EGG)) then return end
  local kept = others()
  arm()
  F.step("Up")
  local arrived = false
  for _ = 1, 900 do
    if F.grp() == 94 and F.mapn() == 15 and hasControl() then arrived = true; break end
    F.idle(1)
  end
  F.check(tag .. ": the warp took the player into Dark Cave", arrived, where())
  F.check(tag .. ": the Egg did not hatch on the warp step", armed(), describe(EGG) .. " counter=" .. stepCounter())
  F.idle(30)
  local stepped = stepAny({ "Up", "Left", "Right" }) and F.grp() == 94
  local saw, back = driveHatch(tag, "B")
  F.check(tag .. ": the first step inside started it", stepped, where())
  expectHatched(tag, saw, back, kept)
  walkable(tag)
end)

-- The step off a ledge: the Egg hatches on landing.
case("ledge", function(tag)
  setTextSpeed(TEXT_MID)
  if not onRoute45(tag, 36, 22) then return end
  if not F.check(tag .. ": party built", buildParty(false), describe(EGG)) then return end
  local kept = others()
  arm()
  F.step("Down")
  local saw, back = driveHatch(tag, "B")
  F.check(tag .. ": the jump landed below the ledge", at(93, 1, 36, 24), where())
  expectHatched(tag, saw, back, kept)
  F.shot("ledge_after")
  walkable(tag)
end)

-- The step into Hiker Erik's line of sight (he faces right from (8,10), four tiles): the battle
-- runs first, the Egg waits, and hatches on the first step after the battle.
case("trainer sight", function(tag)
  setTextSpeed(TEXT_INSTANT)
  quickBattles()
  if not onRoute45(tag, 10, 9) then return end
  if not F.check(tag .. ": party built", buildParty(false), describe(EGG)) then return end
  arm()
  F.step("Down")
  local sawBattle, back = false, false
  for i = 1, 15000 do
    if inBattle() then sawBattle = true end
    if sawBattle and hasControl() then F.idle(30); if hasControl() then back = true; break end end
    if i % 60 == 0 and F.reportCrash(tag) then break end
    if not hasControl() and i % 12 == 0 then F.press("A", 2) else F.idle(1) end
  end
  F.check(tag .. ": the trainer's battle ran and control came back", sawBattle and back, where())
  F.check(tag .. ": the Egg did not hatch on the sight step or in the battle", armed(), describe(EGG) .. " counter=" .. stepCounter())
  local kept = others()
  setvar(VAR_FRIENDSHIP_STEP_COUNTER, 0)
  local stepped = stepAny({ "Down", "Right", "Up" })
  local saw, hatchedBack = driveHatch(tag, "B")
  F.check(tag .. ": the first step after the battle started it", stepped, where())
  expectHatched(tag, saw, hatchedBack, kept)
  walkable(tag)
end)

-- The World Transit hub's stairs trigger at (2,14) turns a new player back. The Egg waits through
-- it and hatches on the first step after it, on the hub floor.
case("hub coord trigger", function(tag)
  setTextSpeed(TEXT_MID)
  if not F.check(tag .. ": reach the hub floor", warp(HUB, 0, 3, 14), where()) then return end
  if not F.check(tag .. ": party built", buildParty(false), describe(EGG)) then return end
  local kept = others()
  arm()
  F.step("Left")
  local triggered = false
  for i = 1, 900 do
    if F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_SHUTDOWN then triggered = true end
    if triggered and hasControl() then break end
    if i % 20 == 0 then F.press("B", 2) else F.idle(1) end
  end
  F.check(tag .. ": the stairs trigger ran and turned the player back", triggered and at(HUB, 0, 3, 14) and hasControl(), where())
  F.check(tag .. ": the Egg did not hatch on the trigger step", armed(), describe(EGG) .. " counter=" .. stepCounter())
  local stepped = stepAny({ "Down", "Right" })
  local saw, back = driveHatch(tag, "B")
  F.check(tag .. ": the first step after the trigger started it", stepped, where())
  expectHatched(tag, saw, back, kept)
  F.check(tag .. ": still on the hub floor", F.grp() == HUB and F.mapn() == 0, where())
  F.shot("hub_after")
  walkable(tag)
end)

-- Route 40's shallows: Surf from (10,18) onto the sea below. The mount is not a step; the first Surf
-- step hatches and the player keeps surfing. Then a second Egg, armed one step from the shore,
-- hatches on the step that leaves the water or the first step on land, and the player is on foot.
case("surf mount and dismount", function(tag)
  setTextSpeed(TEXT_MID)
  setRegion(REGION_JOHTO)
  if not F.check(tag .. ": reach the Route 40 shallows", warp(87, 1, 10, 18), where()) then return end
  if not F.check(tag .. ": party built", buildParty(false), describe(EGG)) then return end
  addItem(ITEM_SURF_TOOL, 1)
  local kept = others()
  F.face("Down")
  arm()
  for i = 1, 900 do
    if surfing() and hasControl() then break end
    if i % 30 == 0 then F.press("A", 2) else F.idle(1) end
  end
  F.check(tag .. ": mounted Surf on the sea", surfing() and at(87, 1, 10, 19), where())
  F.check(tag .. ": the Egg did not hatch on the mount", armed(), describe(EGG) .. " counter=" .. stepCounter())
  local stepped = F.step("Down")
  local saw, back = driveHatch(tag, "B")
  F.check(tag .. ": a Surf step started it", stepped and at(87, 1, 10, 20), where())
  expectHatched(tag, saw, back, kept)
  F.check(tag .. ": still surfing after the scene", surfing(), string.format("avatar=%02X", F.r8(S.gPlayerAvatar)))
  F.shot("surf_after")

  giveEgg(SPECIES_TOGEPI)
  EGG = 2
  tap("Up")
  F.check(tag .. " dismount: one Surf step back toward the shore", at(87, 1, 10, 19) and surfing(), where())
  kept = others()
  arm()
  tap("Up")
  for _ = 1, 300 do
    if (hasControl() and not surfing()) or F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_SHUTDOWN or not F.ow() then break end
    F.idle(1)
  end
  F.check(tag .. " dismount: the jump left the water", at(87, 1, 10, 18) and not surfing(),
    string.format("avatar=%02X at %s", F.r8(S.gPlayerAvatar), where()))
  F.check(tag .. " dismount: the Egg did not hatch on the dismount", armed(), describe(EGG) .. " counter=" .. stepCounter())
  local landed = tap("Right")
  saw, back = driveHatch(tag .. " dismount", "B")
  F.check(tag .. " dismount: the first step on land started it", landed and at(87, 1, 11, 18), where())
  expectHatched(tag .. " dismount", saw, back, kept)
  F.check(tag .. " dismount: on foot on the shore", not surfing() and F.grp() == 87 and F.mapn() == 1,
    string.format("avatar=%02X at %s", F.r8(S.gPlayerAvatar), where()))
  F.shot("dismount_after")
  walkable(tag .. " dismount")
end)

-- A Battle Frontier lobby.
case("frontier lobby", function(tag)
  setTextSpeed(TEXT_MID)
  setRegion(REGION_HOENN)
  if not F.check(tag .. ": reach the Battle Tower lobby", warp(26, 5, 6, 8), where()) then return end
  if not F.check(tag .. ": party built", buildParty(false), describe(EGG)) then return end
  local kept = others()
  arm()
  local stepped = stepAny({ "Left", "Right", "Down" })
  local saw, back = driveHatch(tag, "B")
  F.check(tag .. ": a real step started it", stepped, where())
  expectHatched(tag, saw, back, kept)
  F.check(tag .. ": still in the lobby", F.grp() == 26 and F.mapn() == 5, where())
  F.shot("lobby_after")
  walkable(tag)
end)

-- The three Safari Zones, entered as the gates do it. The hatch step is not a Safari step. A hatch
-- on the Safari's last step leaves the time-up to the next step, which must still end the game.
local SAFARIS = {
  { tag = "Hoenn", region = REGION_HOENN, g = 26, n = 3, x = 31, y = 35 },
  { tag = "Kanto", region = REGION_KANTO, g = 35, n = 63, x = 26, y = 28 },
  { tag = "Johto", region = REGION_JOHTO, g = 96, n = 4, x = 14, y = 6,
    flags = function() setflag(0x61DA); setflag(0x6140); setflag(0x6141); setvar(0x40A4, 2) end },
}
for _, z in ipairs(SAFARIS) do
  case("safari " .. z.tag, function(tag)
    setTextSpeed(TEXT_MID)
    setRegion(z.region)
    if z.flags then z.flags() end
    if not F.check(tag .. ": inside the Safari Zone", warp(z.g, z.n, z.x, z.y, S.EnterSafariMode) and flag(FLAG_SYS_SAFARI_MODE), where()) then return end
    if not F.check(tag .. ": party built", buildParty(false), describe(EGG)) then return end
    local kept = others()
    local balls, steps = F.r8(S.gNumSafariBalls), F.r16(S.gSafariZoneStepCounter)
    arm()
    local stepped = F.step("Up")
    local saw, back = driveHatch(tag, "B")
    F.check(tag .. ": a real step started it", stepped, where())
    expectHatched(tag, saw, back, kept)
    F.check(tag .. ": still in Safari mode with every ball", flag(FLAG_SYS_SAFARI_MODE) and F.r8(S.gNumSafariBalls) == balls,
      string.format("mode=%s balls %d -> %d", tostring(flag(FLAG_SYS_SAFARI_MODE)), balls, F.r8(S.gNumSafariBalls)))
    F.check(tag .. ": the hatch step is not a Safari step", F.r16(S.gSafariZoneStepCounter) == steps,
      string.format("steps %d -> %d", steps, F.r16(S.gSafariZoneStepCounter)))
    F.shot("safari_" .. z.tag .. "_after")

    giveEgg(SPECIES_TOGEPI)
    EGG = 2
    kept = others()
    F.w16(S.gSafariZoneStepCounter, 1)
    arm()
    stepped = F.step("Down")
    saw, back = driveHatch(tag .. " last step", "B")
    F.L(string.format("  %s last step: safari steps left %d", tag, F.r16(S.gSafariZoneStepCounter)))
    F.check(tag .. " last step: a real step started it", stepped, where())
    expectHatched(tag .. " last step", saw, back, kept)
    F.check(tag .. " last step: still in Safari mode after the hatch", flag(FLAG_SYS_SAFARI_MODE) and F.r16(S.gSafariZoneStepCounter) == 1,
      string.format("mode=%s steps=%d", tostring(flag(FLAG_SYS_SAFARI_MODE)), F.r16(S.gSafariZoneStepCounter)))
    -- The next step is the last: the time-up, declined with B, must end the game.
    local out, timesUp = false, false
    for _ = 1, 3 do
      stepAny({ "Up", "Left", "Right", "Down" })
      for f = 1, 2400 do
        if not flag(FLAG_SYS_SAFARI_MODE) and awaitControl(2400) then out = true; break end
        local live = F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_SHUTDOWN or not F.ow()
        if live then timesUp = true end
        if not live and not timesUp and f > 60 then break end
        if f % 14 == 0 then F.press("B", 2) else F.idle(1) end
      end
      if out then break end
    end
    F.check(tag .. " last step: the next step still ends the Safari game", timesUp and out, where())
    F.check(tag .. " last step: the party kept both Togepi", partyCount() == 3 and info(1).species == SPECIES_TOGEPI
      and info(2).species == SPECIES_TOGEPI and not info(1).egg and not info(2).egg, describe(1) .. " " .. describe(2))
    F.check(tag .. " last step: no crash screen", not F.crashScreen())
    walkable(tag .. " last step")
  end)
end

-- One step before the hatch: save, soft reset, Continue, and the next step hatches.
case("save and reset", function(tag)
  setTextSpeed(TEXT_MID)
  if not onRoute45(tag) then return end
  if not F.check(tag .. ": party built", buildParty(false), describe(EGG)) then return end
  arm()
  local saved = blob(slot(EGG), MON)
  local kept = others()
  if not F.check(tag .. ": saved one step before the hatch", saveNow(), where()) then return end
  if not F.check(tag .. ": continued after a soft reset", resetAndContinue(), where()) then return end
  F.check(tag .. ": the armed Egg and the step counter came back", blob(slot(EGG), MON) == saved and stepCounter() == 255,
    describe(EGG) .. " counter=" .. stepCounter())
  setvar(VAR_FRIENDSHIP_STEP_COUNTER, 0)
  local stepped = stepAny({ "Down", "Left", "Right", "Up" })
  local saw, back = driveHatch(tag, "B")
  F.check(tag .. ": the first step after Continue started it", stepped, where())
  expectHatched(tag, saw, back, kept)
  walkable(tag)
end)

-- A seeded mash of every button through the hatch and nickname screens, at Instant and Mid text,
-- the Egg second and first (the lead when it hatches).
for _, v in ipairs({ { "instant", TEXT_INSTANT, false }, { "mid egg first", TEXT_MID, true }, { "instant egg first", TEXT_INSTANT, true } }) do
  case("mash " .. v[1], function(tag)
    setTextSpeed(v[2])
    if not onRoute45(tag) then return end
    if not F.check(tag .. ": party built", buildParty(v[3]), describe(EGG)) then return end
    local kept = others()
    arm()
    seedFor(tag)
    local stepped = F.step("Down")
    local saw, back = driveHatch(tag, "mash")
    for _ = 1, 10 do if hasControl() then break end; F.press("B", 2); F.idle(20) end
    F.check(tag .. ": a real step started it", stepped, where())
    expectHatched(tag, saw, back, kept)
    F.shot(tag:gsub("%W", "_") .. "_after")
    walkable(tag)
  end)
end

F.run(function()
  if not F.boot(HUB) then F.check("fresh boot", false); F.finish(); return end
  setflag(FLAG_SYS_POKEMON_GET)
  for _, c in ipairs(CASES) do
    if ONLY == "" or c.tag:find(ONLY, 1, true) then
      F.L("== " .. c.tag .. " ==")
      local ok, err = pcall(c.fn, c.tag)
      if not ok then F.check(c.tag .. ": ran without a Lua error", false, tostring(err)) end
      EGG = 1
    end
  end
  F.check("no crash screen", not F.crashScreen())
  F.finish()
end)
