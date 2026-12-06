-- An Egg hatching under the Acro Bike: the hatch step taken on Route 119's rails and on the Hoenn
-- Safari Zone's rail and bumpy slope, by riding, by a moving bunny hop and by a sideways hop.
--
-- The hatch is a step-count script, so it starts on the tile the bike lands on. Each case arms the
-- hatch (the Egg has no cycles left and the Day Care step counter is one short), then rides the
-- step by real input: to the middle of a horizontal rail, onto its last tile, onto the middle of a
-- vertical rail, in a moving bunny hop along a rail (paged by taps, and with B held again as the
-- field comes back), in a sideways hop onto an isolated rail stone, onto a Safari rail and its last
-- tile, and down the Safari Zone North bumpy slope in a hop. A seeded mash pages one scene.
--
-- Every case asserts that a real bike step started the scene, that exactly one Egg hatched into
-- Togepi with a valid checksum and the rest of the party untouched, no crash screen, control back,
-- the player on the tile the step landed on, still on the Acro Bike in its graphics, the bike state
-- the tile needs (normal on a rail, a wheelie on the slope), and that the bike rides on from there
-- the way the tile allows (along a rail, never off its side; down the slope only by hopping).
--
-- Setup is debug-side: the party from `createmon` and `giveegg`, the Egg's cycles and the step
-- counter, a coordinate warp (after EnterSafariMode in the Safari), the Acro Bike in the Bag and on
-- SELECT. The mount, the hatch step and everything after it are real input.
--
-- `PW_ABH_ONLY=<text>` runs matching cases, `PW_ABH_SEED=<n>` reseeds the mash.
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local CASE = os.getenv("PW_CASE_NAME") or "EggHatchAcroBikeRails"
local F = require("lib").new(S, CASE)

local HUB = 100
local MON = S.Pokemon.size
local PARTY_SIZE = 6
local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local REGION_HOENN = 3
local TEXT_MID, TEXT_INSTANT = 1, 3
local FLAG_SYS_POKEMON_GET = 0x948
local FLAG_SYS_SAFARI_MODE = 0x948 + 0x2C
local VAR_REPEL_STEP_COUNT = 0x4021
local VAR_FRIENDSHIP_STEP_COUNTER = 0x402A
local STEP_COUNTER = 2 * 140 + 4
local SPECIES_TOGEPI, SPECIES_LAPRAS = 175, 131
local MOVE_SURF, MOVE_ICE_BEAM = 57, 58
local ITEM_ACRO_BIKE = 708
local AVATAR_ACRO = 0x04
local ACRO_NORMAL, ACRO_WHEELIE, ACRO_HOP = 0, 2, 3
local ACRO = { [0] = "normal", "turning", "wheelie", "hop", "wheelie_moving", "side_jump", "turn_jump" }
local ROUTE119 = { 0, 34 }
local SAFARI_NORTH, SAFARI_SOUTH = { 26, 1 }, { 26, 3 }
local ONLY = os.getenv("PW_ABH_ONLY") or ""
local SEED = tonumber(os.getenv("PW_ABH_SEED") or "") or 0x19AB

-- ---- memory -------------------------------------------------------------------------------------
local function where() local x, y = F.pos(); return string.format("%d/%d (%d,%d)", F.grp(), F.mapn(), x, y) end
local function at(m, x, y) local px, py = F.pos(); return F.grp() == m[1] and F.mapn() == m[2] and px == x and py == y end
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
    egg = ((w[o[3] + 1] >> 30) & 1) == 1,
    ok = (sum & 0xFFFF) == F.r16(a + 28),
  }
end
local function describe(i)
  local m = info(i)
  return string.format("[%d] sp=%d egg=%s sum=%s", i, m.species, tostring(m.egg), m.ok and "ok" or "BAD")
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
local function flag(id) return (F.r8(F.sb1() + S.SaveBlock1.flags + id // 8) & (1 << (id % 8))) ~= 0 end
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

-- the player
local function avatar() return F.r8(S.gPlayerAvatar) end
local function acroState() return F.r8(S.gPlayerAvatar + 8) end
local function tts() return F.r8(S.gPlayerAvatar + S.PlayerAvatar.tileTransitionState) end
local function playerObj() return S.gObjectEvents + F.r8(S.gPlayerAvatar + 5) * S.ObjectEvent.stride end
local function gfx() return F.r16(playerObj() + S.ObjectEvent.graphicsId) end
local function facing() return F.r8(playerObj() + S.ObjectEvent.facing) & 0xF end
local function animNum() return F.r8(S.gSprites + F.r8(S.gPlayerAvatar + 4) * S.Sprite.stride + S.Sprite.animNum) end
local function state()
  return string.format("%s avatar=%02X acro=%s tts=%d gfx=%d face=%d anim=%d lock=%d ctx=%d", where(), avatar(),
    ACRO[acroState()] or tostring(acroState()), tts(), gfx(), facing(), animNum(), F.r8(S.sLockFieldControls),
    F.r8(S.sGlobalScriptContextStatus))
end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function scriptLive() return F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_SHUTDOWN end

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
local function warp(m, x, y, native)
  for _ = 1, 30 do
    if hasControl() then break end
    F.press("B", 2); F.idle(20)
  end
  local b = {}
  if native then b[#b + 1] = 0x23; le32(b, native | 1) end
  b[#b + 1] = 0x39; b[#b + 1] = m[1]; b[#b + 1] = m[2]; b[#b + 1] = 0xFF; le16(b, x); le16(b, y)
  b[#b + 1] = 0x27; b[#b + 1] = 0x02
  runScript(b)
  for _ = 1, 600 do
    F.idle(4)
    if at(m, x, y) and hasControl() then F.idle(30); return true end
  end
  return false
end

-- ---- the bike -----------------------------------------------------------------------------------
local function settle(max)
  for _ = 1, (max or 120) do
    if tts() == 0 and hasControl() then return true end
    F.idle(1)
  end
  return false
end
-- SELECT with the Acro Bike registered, as a player mounts it.
local function mount()
  F.w16(F.sb1() + S.SaveBlock1.registeredItem, ITEM_ACRO_BIKE)
  F.press("Select", 2); F.idle(60)
  settle()
  return avatar() & AVATAR_ACRO ~= 0
end
-- One tile: hold the direction until the coordinates change, then let go.
local function ride(dir)
  local x0, y0 = F.pos()
  for _ = 1, 40 do
    joypad.set({ [dir] = true }); emu.frameadvance()
    local x, y = F.pos()
    if x ~= x0 or y ~= y0 then joypad.set({}); return true end
  end
  joypad.set({}); F.idle(10); settle()
  return false
end
local function rideTo(dir, m, x, y)
  for _ = 1, 20 do
    if at(m, x, y) then return true end
    if not ride(dir) then break end
    settle(); F.idle(2)
  end
  return at(m, x, y)
end
-- B held 50 frames standing still: a standing wheelie that turns into a bunny hop.
local function startHop()
  for _ = 1, 50 do joypad.set({ B = true }); emu.frameadvance() end
  return acroState() == ACRO_HOP
end
-- B and the direction held until the hop leaves the tile, B kept down.
local function hopMove(dir)
  local x0, y0 = F.pos()
  for _ = 1, 60 do
    joypad.set({ B = true, [dir] = true }); emu.frameadvance()
    local x, y = F.pos()
    if x ~= x0 or y ~= y0 then return true end
  end
  return false
end
-- B and a direction tapped together from standing: the sideways hop.
local function sideJump(dir)
  F.idle(6)
  local x0, y0 = F.pos()
  for _ = 1, 3 do joypad.set({ B = true, [dir] = true }); emu.frameadvance() end
  for _ = 1, 40 do
    joypad.set({}); emu.frameadvance()
    local x, y = F.pos()
    if x ~= x0 or y ~= y0 then return true end
  end
  return false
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

-- Party: a level 100 Lapras leads, a Togepi Egg follows. `eggFirst` swaps them.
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

-- Drive the scene from the step to the field. `hold` is what stays pressed from the step until the
-- script starts (the hop's B and direction). "tap" pages every box with A (NICKNAMES is off, so
-- there is no prompt). "holdB" pages with B taps and holds B down again from the frame the field is
-- back, as a player going on hopping. "mash" is a seeded mash of every button.
local function driveHatch(tag, mode, hold)
  local sawScript, sawScene = false, false
  for i = 1, 9000 do
    if scriptLive() then sawScript = true end
    if not F.ow() then sawScene = true end
    if sawScene and i > 60 and hasControl() and not info(EGG).egg then
      if mode == "holdB" then
        for _ = 1, 30 do joypad.set({ B = true }); emu.frameadvance() end
      else
        joypad.set({}); F.idle(20)
      end
      if hasControl() then return sawScript, true end
    end
    if i % 60 == 0 and F.reportCrash(tag) then return sawScript and sawScene, false end
    local keys = {}
    if hold and not sawScript then
      keys = hold
    elseif mode == "mash" then
      if not hasControl() and rnd(3) == 0 then keys = { [MASH[rnd(#MASH) + 1]] = true } end
    elseif mode == "holdB" then
      if sawScene and F.ow() then keys = { B = true }
      elseif i % 14 == 0 then keys = { B = true } end
    elseif i % 14 == 0 then
      keys = { A = true }
    end
    joypad.set(keys)
    emu.frameadvance()
  end
  joypad.set({})
  F.shot(tag:gsub("%W", "_") .. "_stuck")
  return sawScript and sawScene, false
end

local function expectHatched(tag, saw, back, kept, m, x, y)
  local e = info(EGG)
  F.L("  " .. tag .. ": " .. describe(EGG) .. " " .. state())
  F.check(tag .. ": the hatch scene ran", saw)
  F.check(tag .. ": control returns", back, state())
  F.check(tag .. ": one Togepi hatched with a valid checksum", e.species == SPECIES_TOGEPI and not e.egg and e.ok, describe(EGG))
  local same, bad = partyCount() == #kept + 1, ""
  for _, k in ipairs(kept) do
    if blob(slot(k[1]), MON) ~= k[2] then same = false; bad = bad .. " slot " .. k[1] .. " changed" end
  end
  F.check(tag .. ": the rest of the party is untouched", same, "count=" .. partyCount() .. bad)
  F.check(tag .. ": no crash screen", not F.crashScreen())
  F.check(tag .. ": on the tile the step landed on", at(m, x, y), state())
  F.check(tag .. ": still on the Acro Bike", avatar() & AVATAR_ACRO ~= 0, state())
end

local CASES = {}
local function case(tag, fn) CASES[#CASES + 1] = { tag = tag, fn = fn } end

-- Prepare a case: text speed, NICKNAMES, the party, and the Acro Bike under the player at (x,y).
local BIKE_GFX
local function prepare(tag, m, x, y, opts)
  opts = opts or {}
  setTextSpeed(opts.text or TEXT_MID)
  setNicknamesOff(opts.nicknames ~= true)
  setRegion(REGION_HOENN)
  local entered
  if opts.safari then
    entered = warp(m, x, y, S.EnterSafariMode) and flag(FLAG_SYS_SAFARI_MODE)
  else
    entered = warp(m, x, y)
  end
  if not F.check(tag .. ": reached " .. m[1] .. "/" .. m[2] .. " (" .. x .. "," .. y .. ")", entered, where()) then return false end
  if not F.check(tag .. ": party built", buildParty(opts.eggFirst), describe(EGG)) then return false end
  if not F.check(tag .. ": SELECT mounts the Acro Bike", mount(), state()) then return false end
  BIKE_GFX = BIKE_GFX or gfx()
  return true
end
local function stillBikeGfx(tag)
  F.check(tag .. ": the player still draws on the Acro Bike", gfx() == BIKE_GFX, state() .. " bikeGfx=" .. tostring(BIKE_GFX))
end

-- Route 119's first rail runs (15,18) to (17,18) over the river: the hatch step rides onto (16,18).
case("r119 mid rail", function(tag)
  if not prepare(tag, ROUTE119, 13, 20) then return end
  if not F.check(tag .. ": rode onto the rail's first tile (15,18)", rideTo("Up", ROUTE119, 13, 18) and rideTo("Right", ROUTE119, 15, 18), state()) then return end
  settle(); F.idle(10)
  local kept = others()
  arm()
  local stepped = ride("Right")
  local saw, back = driveHatch(tag, "tap")
  F.check(tag .. ": a ride along the rail started it", stepped, state())
  expectHatched(tag, saw, back, kept, ROUTE119, 16, 18)
  stillBikeGfx(tag)
  F.check(tag .. ": the bike is back to a normal ride", acroState() == ACRO_NORMAL, state())
  F.shot("r119_mid_after")
  ride("Up"); settle(); ride("Down"); settle()
  F.check(tag .. ": Up and Down on the rail move nothing", at(ROUTE119, 16, 18), state())
  F.check(tag .. ": rides on to the rail's end (17,18)", rideTo("Right", ROUTE119, 17, 18), state())
  F.check(tag .. ": and back off the rail to (14,18)", rideTo("Left", ROUTE119, 14, 18), state())
end)

-- The step onto the rail's last tile (17,18), then the sideways hop to the isolated stone above it.
case("r119 last tile", function(tag)
  if not prepare(tag, ROUTE119, 13, 20) then return end
  if not F.check(tag .. ": rode to (16,18)", rideTo("Up", ROUTE119, 13, 18) and rideTo("Right", ROUTE119, 16, 18), state()) then return end
  settle(); F.idle(10)
  local kept = others()
  arm()
  local stepped = ride("Right")
  local saw, back = driveHatch(tag, "tap")
  F.check(tag .. ": a ride onto the last tile started it", stepped, state())
  expectHatched(tag, saw, back, kept, ROUTE119, 17, 18)
  stillBikeGfx(tag)
  F.shot("r119_last_after")
  ride("Right"); settle()
  F.check(tag .. ": the river past the end stops the bike", at(ROUTE119, 17, 18), state())
  F.check(tag .. ": a sideways hop reaches the isolated stone (17,17)", sideJump("Up") and settle() and at(ROUTE119, 17, 17), state())
  F.check(tag .. ": and back down to (17,18)", sideJump("Down") and settle() and at(ROUTE119, 17, 18), state())
end)

-- A moving bunny hop along the rail: B held to hop at (15,18), then B and Right. The scene is paged
-- with A taps (B is let go once the script starts).
case("r119 bunny hop", function(tag)
  if not prepare(tag, ROUTE119, 13, 20) then return end
  if not F.check(tag .. ": rode onto the rail's first tile (15,18)", rideTo("Up", ROUTE119, 13, 18) and rideTo("Right", ROUTE119, 15, 18), state()) then return end
  settle(); F.idle(10)
  if not F.check(tag .. ": holding B on the rail starts a bunny hop", startHop(), state()) then return end
  local kept = others()
  arm()
  local stepped = hopMove("Right")
  local saw, back = driveHatch(tag, "tap", { B = true, Right = true })
  F.check(tag .. ": a hop along the rail started it", stepped, state())
  expectHatched(tag, saw, back, kept, ROUTE119, 16, 18)
  stillBikeGfx(tag)
  F.check(tag .. ": with B let go the bike rides normally", acroState() == ACRO_NORMAL, state())
  F.shot("r119_hop_after")
  F.check(tag .. ": rides on to the rail's end (17,18)", rideTo("Right", ROUTE119, 17, 18), state())
  settle(); F.idle(10)
  local hopped = startHop() and hopMove("Left")
  for _ = 1, 30 do joypad.set({ B = true }); emu.frameadvance() end
  F.check(tag .. ": and hops back west along it to (16,18)", hopped and at(ROUTE119, 16, 18), state())
  joypad.set({}); settle(); F.idle(10)
  F.check(tag .. ": control after the hop", hasControl() and acroState() == ACRO_NORMAL, state())
end)

-- The same hop, paged with B, and B held down again from the frame the field comes back.
case("r119 bunny hop B held", function(tag)
  if not prepare(tag, ROUTE119, 13, 20) then return end
  if not F.check(tag .. ": rode onto the rail's first tile (15,18)", rideTo("Up", ROUTE119, 13, 18) and rideTo("Right", ROUTE119, 15, 18), state()) then return end
  settle(); F.idle(10)
  if not F.check(tag .. ": holding B on the rail starts a bunny hop", startHop(), state()) then return end
  local kept = others()
  arm()
  local stepped = hopMove("Right")
  local saw, back = driveHatch(tag, "holdB", { B = true, Right = true })
  F.check(tag .. ": a hop along the rail started it", stepped, state())
  expectHatched(tag, saw, back, kept, ROUTE119, 16, 18)
  stillBikeGfx(tag)
  -- B has been held for 30 frames since the field came back. The bike reads a new B press for a
  -- wheelie (AcroBikeHandleInputNormal tests newKeys, as pokeemerald's does), so a B still down
  -- from the scene leaves a normal ride; letting go and pressing again pops the wheelie.
  for _ = 1, 30 do joypad.set({ B = true }); emu.frameadvance() end
  F.L("  " .. tag .. ": B held after the scene: " .. state())
  F.shot("r119_hopB_held")
  F.check(tag .. ": a B still held from the scene leaves a normal ride", acroState() == ACRO_NORMAL and at(ROUTE119, 16, 18), state())
  joypad.set({}); F.idle(4)
  F.check(tag .. ": a fresh B press hops again", startHop(), state())
  local hopped = hopMove("Right")
  for _ = 1, 30 do joypad.set({ B = true }); emu.frameadvance() end
  F.check(tag .. ": and hops on east to the rail's end (17,18)", hopped and at(ROUTE119, 17, 18), state())
  joypad.set({}); settle(); F.idle(10)
  F.check(tag .. ": B let go: a normal ride on the rail", hasControl() and acroState() == ACRO_NORMAL and at(ROUTE119, 17, 18), state())
  F.shot("r119_hopB_after")
end)

-- A wheelie ridden along the rail: B pressed at (15,18), then B and Right before the hop starts.
case("r119 wheelie ride", function(tag)
  if not prepare(tag, ROUTE119, 13, 20) then return end
  if not F.check(tag .. ": rode onto the rail's first tile (15,18)", rideTo("Up", ROUTE119, 13, 18) and rideTo("Right", ROUTE119, 15, 18), state()) then return end
  settle(); F.idle(10)
  for _ = 1, 6 do joypad.set({ B = true }); emu.frameadvance() end
  if not F.check(tag .. ": B pops a standing wheelie on the rail", acroState() == ACRO_WHEELIE, state()) then return end
  local kept = others()
  arm()
  local stepped = hopMove("Right")
  local moving = acroState()
  local saw, back = driveHatch(tag, "tap", { B = true, Right = true })
  F.check(tag .. ": a wheelie along the rail started it", stepped and moving == 4, state() .. " acro at the step=" .. moving)
  expectHatched(tag, saw, back, kept, ROUTE119, 16, 18)
  stillBikeGfx(tag)
  F.check(tag .. ": with B let go the bike rides normally", acroState() == ACRO_NORMAL, state())
  F.shot("r119_wheelie_after")
  F.check(tag .. ": rides on to the rail's end (17,18)", rideTo("Right", ROUTE119, 17, 18), state())
end)

-- A bunny hop off Route 119's ledge (9,19): the hatch step is the wheelie's landing on (9,20).
case("r119 ledge hop", function(tag)
  if not prepare(tag, ROUTE119, 9, 17) then return end
  if not F.check(tag .. ": rode down to the ledge's top (9,18)", rideTo("Down", ROUTE119, 9, 18), state()) then return end
  settle(); F.idle(10)
  if not F.check(tag .. ": holding B starts a bunny hop", startHop(), state()) then return end
  local kept = others()
  arm()
  local stepped = hopMove("Down")
  local saw, back = driveHatch(tag, "tap", { B = true, Down = true })
  F.check(tag .. ": a hop off the ledge started it", stepped, state())
  expectHatched(tag, saw, back, kept, ROUTE119, 9, 20)
  stillBikeGfx(tag)
  F.check(tag .. ": with B let go the bike rides normally", acroState() == ACRO_NORMAL, state())
  F.shot("r119_ledge_after")
  F.check(tag .. ": rides on below the ledge", rideTo("Down", ROUTE119, 9, 21), state())
end)

-- A sideways hop from the rail's end (17,18) onto the isolated stone (17,17): the stone allows no
-- ride, only another sideways hop.
case("r119 isolated stone", function(tag)
  if not prepare(tag, ROUTE119, 13, 20) then return end
  if not F.check(tag .. ": rode to the rail's end (17,18)", rideTo("Up", ROUTE119, 13, 18) and rideTo("Right", ROUTE119, 17, 18), state()) then return end
  settle(); F.idle(10)
  local kept = others()
  arm()
  local stepped = sideJump("Up")
  local saw, back = driveHatch(tag, "tap")
  F.check(tag .. ": a sideways hop onto the stone started it", stepped, state())
  expectHatched(tag, saw, back, kept, ROUTE119, 17, 17)
  stillBikeGfx(tag)
  F.shot("r119_stone_after")
  ride("Left"); settle(); ride("Right"); settle()
  F.check(tag .. ": riding along the stone is refused", at(ROUTE119, 17, 17), state())
  F.check(tag .. ": a sideways hop north to the upper rail (17,16)", sideJump("Up") and settle() and at(ROUTE119, 17, 16), state())
  F.check(tag .. ": and rides off it east to (20,16)", rideTo("Right", ROUTE119, 20, 16), state())
end)

-- The vertical rail (5,7) to (5,10): the hatch step rides down onto (5,8).
case("r119 vertical rail", function(tag)
  if not prepare(tag, ROUTE119, 5, 6) then return end
  if not F.check(tag .. ": rode onto the vertical rail (5,7)", rideTo("Down", ROUTE119, 5, 7), state()) then return end
  settle(); F.idle(10)
  local kept = others()
  arm()
  local stepped = ride("Down")
  local saw, back = driveHatch(tag, "tap")
  F.check(tag .. ": a ride down the rail started it", stepped, state())
  expectHatched(tag, saw, back, kept, ROUTE119, 5, 8)
  stillBikeGfx(tag)
  F.shot("r119_vertical_after")
  ride("Left"); settle(); ride("Right"); settle()
  F.check(tag .. ": Left and Right on the vertical rail move nothing", at(ROUTE119, 5, 8), state())
  F.check(tag .. ": rides back up off the rail to (5,6)", rideTo("Up", ROUTE119, 5, 6), state())
end)

-- A seeded mash of every button through the scene after a ride onto the rail, the Egg leading.
case("r119 mash", function(tag)
  if not prepare(tag, ROUTE119, 13, 20, { text = TEXT_INSTANT, nicknames = true, eggFirst = true }) then return end
  if not F.check(tag .. ": rode onto the rail's first tile (15,18)", rideTo("Up", ROUTE119, 13, 18) and rideTo("Right", ROUTE119, 15, 18), state()) then return end
  settle(); F.idle(10)
  local kept = others()
  arm()
  seedFor(tag)
  local stepped = ride("Right")
  local saw, back = driveHatch(tag, "mash")
  for _ = 1, 20 do if hasControl() then break end; F.press("B", 2); F.idle(20) end
  back = back or hasControl()
  F.check(tag .. ": a ride along the rail started it", stepped, state())
  -- The mash itself may ride the bike along the rail after the scene; it can never leave it sideways.
  local x, y = F.pos()
  F.L("  " .. tag .. ": after the mash " .. state())
  local onRail = F.grp() == 0 and F.mapn() == 34 and y == 18 and x >= 13 and x <= 17
  local e = info(EGG)
  F.check(tag .. ": the hatch scene ran", saw)
  F.check(tag .. ": control returns", back, state())
  F.check(tag .. ": one Togepi hatched with a valid checksum", e.species == SPECIES_TOGEPI and not e.egg and e.ok, describe(EGG))
  F.check(tag .. ": the rest of the party is untouched", #kept == 1 and blob(slot(kept[1][1]), MON) == kept[1][2], describe(1))
  F.check(tag .. ": no crash screen", not F.crashScreen())
  F.check(tag .. ": the bike is still on the rail's row", onRail, state())
  F.check(tag .. ": still on the Acro Bike", avatar() & AVATAR_ACRO ~= 0, state())
  F.shot("r119_mash_after")
end)

-- The Hoenn Safari Zone South rail (17,7) to (20,7): the hatch step rides onto (18,7), then a
-- second Egg hatches on the step onto the last tile (20,7). Neither hatch step is a Safari step.
case("safari south rail", function(tag)
  if not prepare(tag, SAFARI_SOUTH, 16, 7, { safari = true }) then return end
  if not F.check(tag .. ": rode onto the rail (17,7)", rideTo("Right", SAFARI_SOUTH, 17, 7), state()) then return end
  settle(); F.idle(10)
  local kept = others()
  local steps = F.r16(S.gSafariZoneStepCounter)
  arm()
  local stepped = ride("Right")
  local saw, back = driveHatch(tag, "tap")
  F.check(tag .. ": a ride along the rail started it", stepped, state())
  expectHatched(tag, saw, back, kept, SAFARI_SOUTH, 18, 7)
  stillBikeGfx(tag)
  F.check(tag .. ": still in Safari mode", flag(FLAG_SYS_SAFARI_MODE), state())
  F.check(tag .. ": the hatch step is not a Safari step", F.r16(S.gSafariZoneStepCounter) == steps,
    string.format("steps %d -> %d", steps, F.r16(S.gSafariZoneStepCounter)))
  F.shot("safari_south_mid_after")

  giveEgg(SPECIES_TOGEPI)
  EGG = 2
  F.check(tag .. " last: rode to (19,7)", rideTo("Right", SAFARI_SOUTH, 19, 7), state())
  settle(); F.idle(10)
  kept = others()
  arm()
  stepped = ride("Right")
  saw, back = driveHatch(tag .. " last", "tap")
  F.check(tag .. " last: a ride onto the last tile started it", stepped, state())
  expectHatched(tag .. " last", saw, back, kept, SAFARI_SOUTH, 20, 7)
  stillBikeGfx(tag .. " last")
  F.shot("safari_south_last_after")
  F.check(tag .. " last: a sideways hop onto the isolated stone (20,6)", sideJump("Up") and settle() and at(SAFARI_SOUTH, 20, 6), state())
  F.check(tag .. " last: and up onto the next rail (20,5)", sideJump("Up") and settle() and at(SAFARI_SOUTH, 20, 5), state())
end)

-- The Safari Zone North bumpy slope (22,21) to (22,23): a hop down onto the slope, then the hatch
-- step hops on to (22,22). Off the slope's bumps the bike keeps its wheelie and moves only by hops.
case("safari north bumpy slope", function(tag)
  if not prepare(tag, SAFARI_NORTH, 22, 19, { safari = true }) then return end
  if not F.check(tag .. ": rode down to the slope's top (22,20)", rideTo("Down", SAFARI_NORTH, 22, 20), state()) then return end
  settle(); F.idle(10)
  if not F.check(tag .. ": holding B starts a bunny hop", startHop(), state()) then return end
  local onSlope = hopMove("Down")
  for _ = 1, 30 do joypad.set({ B = true }); emu.frameadvance() end
  if not F.check(tag .. ": hopped down onto the slope (22,21)", onSlope and at(SAFARI_NORTH, 22, 21), state()) then return end
  local kept = others()
  arm()
  local stepped = hopMove("Down")
  local saw, back = driveHatch(tag, "tap", { B = true, Down = true })
  F.check(tag .. ": a hop down the slope started it", stepped, state())
  expectHatched(tag, saw, back, kept, SAFARI_NORTH, 22, 22)
  stillBikeGfx(tag)
  F.L("  " .. tag .. ": after the scene " .. state())
  F.shot("safari_north_slope_after")
  F.check(tag .. ": the bike kept its wheelie on the slope", acroState() == ACRO_WHEELIE or acroState() == ACRO_HOP, state())
  ride("Down"); settle()
  F.check(tag .. ": riding down the bumps without a hop is refused", at(SAFARI_NORTH, 22, 22), state())
  local hopped = startHop() and hopMove("Down")
  for _ = 1, 30 do joypad.set({ B = true }); emu.frameadvance() end
  F.check(tag .. ": a hop goes on down to (22,23)", hopped and at(SAFARI_NORTH, 22, 23), state())
  hopped = hopMove("Down")
  for _ = 1, 30 do joypad.set({ B = true }); emu.frameadvance() end
  joypad.set({}); settle(); F.idle(20)
  F.check(tag .. ": and off the slope to (22,24), riding normally", hopped and at(SAFARI_NORTH, 22, 24) and acroState() == ACRO_NORMAL, state())
end)

-- The slope's last bump (22,23) and the first flat tile below it (22,24), each a hatch step, hopped
-- with Instant text and the scene paged by a seeded mash on the second.
case("safari north slope end", function(tag)
  if not prepare(tag, SAFARI_NORTH, 22, 19, { safari = true, text = TEXT_INSTANT }) then return end
  if not F.check(tag .. ": rode down to the slope's top (22,20)", rideTo("Down", SAFARI_NORTH, 22, 20), state()) then return end
  settle(); F.idle(10)
  if not F.check(tag .. ": holding B starts a bunny hop", startHop(), state()) then return end
  local down = hopMove("Down")
  for _ = 1, 30 do joypad.set({ B = true }); emu.frameadvance() end
  down = down and hopMove("Down")
  for _ = 1, 30 do joypad.set({ B = true }); emu.frameadvance() end
  if not F.check(tag .. ": hopped down to (22,22)", down and at(SAFARI_NORTH, 22, 22), state()) then return end
  local kept = others()
  arm()
  local stepped = hopMove("Down")
  local saw, back = driveHatch(tag, "tap", { B = true, Down = true })
  F.check(tag .. ": a hop onto the last bump started it", stepped, state())
  expectHatched(tag, saw, back, kept, SAFARI_NORTH, 22, 23)
  stillBikeGfx(tag)
  F.check(tag .. ": the bike kept its wheelie on the last bump", acroState() == ACRO_WHEELIE or acroState() == ACRO_HOP, state())
  F.shot("safari_north_last_bump_after")

  giveEgg(SPECIES_TOGEPI)
  EGG = 2
  kept = others()
  if not F.check(tag .. " off: holding B hops again on the bump", startHop(), state()) then return end
  arm()
  seedFor(tag)
  stepped = hopMove("Down")
  saw, back = driveHatch(tag .. " off", "mash", { B = true, Down = true })
  for _ = 1, 20 do if hasControl() then break end; F.press("B", 2); F.idle(20) end
  back = back or hasControl()
  joypad.set({}); settle(); F.idle(20)
  F.L("  " .. tag .. " off: after the mash " .. state())
  local x, y = F.pos()
  local e = info(EGG)
  F.check(tag .. " off: a hop off the slope started it", stepped, state())
  F.check(tag .. " off: the hatch scene ran", saw)
  F.check(tag .. " off: control returns", back, state())
  F.check(tag .. " off: one Togepi hatched with a valid checksum", e.species == SPECIES_TOGEPI and not e.egg and e.ok, describe(EGG))
  F.check(tag .. " off: no crash screen", not F.crashScreen())
  F.check(tag .. " off: below the slope, never back on it", F.grp() == 26 and F.mapn() == 1 and y >= 24, state())
  F.check(tag .. " off: still on the Acro Bike", avatar() & AVATAR_ACRO ~= 0, state())
  F.check(tag .. " off: riding normally off the bumps", acroState() == ACRO_NORMAL, state())
  F.shot("safari_north_off_slope_after")
end)

F.run(function()
  if not F.boot(HUB) then F.check("fresh boot", false); F.finish(); return end
  setflag(FLAG_SYS_POKEMON_GET)
  addItem(ITEM_ACRO_BIKE, 1)
  F.check("setup: the Acro Bike is in the Bag", F.itemCount(ITEM_ACRO_BIKE) == 1)
  for _, c in ipairs(CASES) do
    if ONLY == "" or c.tag:find(ONLY, 1, true) then
      F.L("== " .. c.tag .. " ==")
      local ok, err = pcall(c.fn, c.tag)
      if not ok then F.check(c.tag .. ": ran without a Lua error", false, tostring(err)) end
      joypad.set({})
      EGG = 1
    end
  end
  F.check("no crash screen", not F.crashScreen())
  F.finish()
end)
