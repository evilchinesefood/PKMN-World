-- Pressing A on fast water from the shore: the refusal the player gets.
--
-- MB_FAST_WATER reaches the player only on the FRLG-ported Kanto maps. `GetInteractedWaterScript`
-- (src/field_control_avatar.c) answers it BEFORE the Surf branch, so facing one of those tiles on
-- foot always runs `EventScript_CurrentTooFast` -- "The current is much too fast! SURF can't be
-- used here..." -- whatever badges and Pokemon the player holds, as in pokefirered. Two sites on
-- Four Island's west beach, each a sand tile the player walks to with the sea beside it.
--
-- The refusal belongs to the tile, so all three party shapes must read it. They differ only in
-- where a Surf user sits, which is what `checkfieldmove FIELD_MOVE_SURF` reports in VAR_RESULT:
--   lead surfer    a Lapras that knows SURF alone in the party -> slot 0
--   second surfer  a Caterpie in slot 0, the Lapras in slot 1  -> slot 1
--   no surfer      a Caterpie alone                            -> PARTY_SIZE
-- The slot is logged with each case, because the slot is what the refusal used to turn on: the
-- guard compared it against FALSE, so the one party shape that silenced the message was the
-- ordinary one, a Surf user leading.
--
-- Every case also asserts the player did not move, is not surfing, gets control back and can walk
-- away, and a control on ordinary deep water shows the same party still being offered SURF.
--
-- PW_FASTWATER_ONLY=<text> runs only the cases whose tag contains it.
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/FastWaterSurfRefusal.lua <rom>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, "FastWaterSurfRefusal")

local HUB_GROUP = 100
local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local PARTY_SIZE = 6
local MON = S.Pokemon.size
local REGION_KANTO = 1
local SPECIES_LAPRAS, SPECIES_CATERPIE = 131, 10
local MOVE_SURF = 57
local AVATAR_SURFING = 1 << 3
local VARS_START = 0x4000
local VAR_REPEL_STEP_COUNT = 0x4021
local FIELD_MOVE_SURF = 4
local FLAG_KANTO_BASE = 0xA40
local function FLAG_KANTO_BADGE(i) return FLAG_KANTO_BASE + 0x0B + i end
local ONLY = os.getenv("PW_FASTWATER_ONLY")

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
local function createMon(species, level, moves)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = PARTY_SIZE
  le16(b, species); le16(b, level)
  le32(b, (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
  for k = 1, 4 do le16(b, moves[k] or 0) end
  b[#b + 1] = 0x02
  runScript(b); F.idle(20)
  return F.r8(S.gPartiesCount)
end
local function zeroParty()
  for off = 0, PARTY_SIZE * MON - 4, 4 do F.w32(S.gParties + off, 0) end
  F.w8(S.gPartiesCount, 0)
end

local function d(n) return (n // 100) % 10, (n // 10) % 10, n % 10 end
local function avatar() return F.r8(S.gPlayerAvatar) end
local function surfing() return (avatar() & AVATAR_SURFING) ~= 0 end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_RUNNING
end
local function awaitControl(budget)
  for _ = 1, budget or 900 do
    if hasControl() then return true end
    F.idle(1)
  end
  return hasControl()
end
local function instantText()
  local a = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(a, (F.r16(a) & ~7) | 3)
end
local function setFlag(n, on)
  local a, m = F.sb1() + S.SaveBlock1.flags + n // 8, 1 << (n % 8)
  F.w8(a, on and (F.r8(a) | m) or (F.r8(a) & ~m & 0xFF))
end
local function setVar(id, v) F.w16(F.sb1() + S.SaveBlock1.vars + (id - VARS_START) * 2, v) end
local function setKanto()
  F.w32(S.gCurrentRegion, REGION_KANTO)
  F.w8(F.sb2() + S.SaveBlock2.currentRegion, REGION_KANTO)
  for i = 0, 7 do setFlag(FLAG_KANTO_BADGE(i), true) end
end

-- The charmap letters, plus the punctuation these two lines use.
local function decode(addr, max)
  local out = {}
  for i = 0, (max or 200) - 1 do
    local c = F.r8(addr + i)
    if c == 0xFF then break end
    if c == 0x00 then out[#out + 1] = " "
    elseif c >= 0xBB and c <= 0xD4 then out[#out + 1] = string.char(65 + c - 0xBB)
    elseif c >= 0xD5 and c <= 0xEE then out[#out + 1] = string.char(97 + c - 0xD5)
    elseif c == 0xAB then out[#out + 1] = "!"
    elseif c == 0xAD then out[#out + 1] = "."
    elseif c == 0xB0 then out[#out + 1] = "."     -- the ellipsis glyph
    elseif c == 0xB8 then out[#out + 1] = ","
    elseif c == 0xB4 then out[#out + 1] = "'"
    elseif c == 0xAC then out[#out + 1] = "?"
    elseif c == 0xFE or c == 0xFA or c == 0xFB then out[#out + 1] = " "
    else out[#out + 1] = "~" end
  end
  return table.concat(out)
end
local function clearText() F.w8(S.gStringVar4, 0xFF) end

local function warpToCoords(g, m, x, y, tag)
  for _ = 1, 4 do
    F.dbg(); F.sel(0); F.sel(1); F.idle(20)
    F.spin(d(g)); F.spin(d(m))
    F.press("A", 2)
    for _ = 1, 400 do
      F.w8(S.sWarpDestination + 2, 0xFF)
      F.w16(S.sWarpDestination + 4, x)
      F.w16(S.sWarpDestination + 6, y)
      F.idle(1)
      local px, py = F.pos()
      if F.ow() and F.grp() == g and F.mapn() == m and px == x and py == y then
        F.idle(120)
        for i = 1, 900 do
          if hasControl() then break end
          if i % 20 == 0 then F.press("B", 2) else F.idle(1) end
        end
        F.L(string.format("  WARP %s ok (%d,%d)", tag, px, py))
        return true
      end
    end
    F.bOut(5)
  end
  F.shot(tag .. "_warpfail")
  return false
end

local function case(tag, body)
  if ONLY and not tag:find(ONLY, 1, true) then return end
  F.L("== " .. tag .. " ==")
  local ok, err = pcall(body)
  if not ok then F.check(tag .. ": ran without a Lua error", false, tostring(err)) end
  if F.reportCrash(tag) then F.check(tag .. ": no crash screen", false) end
end

-- The tile the player stands on is sand at the water's edge; `dir` faces the fast water beside it.
local SITES = {
  { tag = "four island shore", g = 37, m = 15, x = 5, y = 6, dir = "Left" },
  { tag = "four island north shore", g = 37, m = 15, x = 5, y = 9, dir = "Left" },
}
-- Ordinary surfable water, to show the same party, badges and reader do get an answer there.
local CONTROL = { tag = "seafoam b3f deep water", g = 35, m = 86, x = 20, y = 10, dir = "Down" }
-- The refusal belongs to the tile, not to the party: all three must read it. `build` returns the
-- party count it made, which is what tells the three shapes apart.
local PARTIES = {
  {
    tag = "lead surfer", count = 1, slot = 0,
    build = function()
      return createMon(SPECIES_LAPRAS, 60, { MOVE_SURF })
    end,
  },
  {
    tag = "second surfer", count = 2, slot = 1,
    build = function()
      createMon(SPECIES_CATERPIE, 5, {})
      return createMon(SPECIES_LAPRAS, 60, { MOVE_SURF })
    end,
  },
  {
    tag = "no surfer", count = 1, slot = PARTY_SIZE,
    build = function()
      return createMon(SPECIES_CATERPIE, 5, {})
    end,
  },
}

F.run(function()
  if not F.boot(HUB_GROUP) then F.check("boot to the hub", false); F.finish(); return end
  instantText()
  setKanto()
  -- flush the debug menu once, or its D-pad leaks a step into the first warp
  F.dbg(); F.idle(30); F.bOut(4); F.idle(30)

  case(CONTROL.tag, function()
    local tag = CONTROL.tag
    zeroParty()
    createMon(SPECIES_LAPRAS, 60, { MOVE_SURF })
    instantText()
    if not warpToCoords(CONTROL.g, CONTROL.m, CONTROL.x, CONTROL.y, tag) then
      F.check(tag .. ": warp", false); return
    end
    setKanto()
    F.face(CONTROL.dir)
    clearText()
    F.w16(S.gSpecialVar_Result, 0xFFFF)
    F.press("A", 2)
    for _ = 1, 300 do
      if decode(S.gStringVar4) ~= "" then break end
      F.idle(1)
    end
    F.idle(60)
    local text = decode(S.gStringVar4)
    F.L(string.format("  %s: text=%q", tag, text))
    F.shot((tag:gsub("%W", "_")))
    F.check(tag .. ": ordinary deep water still offers SURF to the same party",
      text:find("Would you like to SURF", 1, true) ~= nil, string.format("text=%q", text))
    F.press("B", 2); F.idle(40)
    F.check(tag .. ": NO leaves the player on foot with control", not surfing() and awaitControl(600))
  end)

  -- The first arrival on Four Island lands the player a tile west of the asked-for one; visit once
  -- and throw it away so every case below starts from the same sand tile.
  warpToCoords(37, 15, 5, 12, "four island warm-up")
  awaitControl(600)

  for _, party in ipairs(PARTIES) do
    for _, site in ipairs(SITES) do
      case(site.tag .. ", " .. party.tag, function()
        local tag = site.tag .. ", " .. party.tag
        zeroParty()
        F.check(tag .. ": the party is the shape the case needs", party.build() == party.count)
        instantText()
        if not warpToCoords(site.g, site.m, site.x, site.y, tag) then
          F.check(tag .. ": warp to the shore tile", false); return
        end
        setKanto()
        setVar(VAR_REPEL_STEP_COUNT, 0)
        awaitControl(600); F.idle(30)
        -- the debug menu's own D-pad can leak one step into the first warp of a run
        if select(1, F.pos()) ~= site.x or select(2, F.pos()) ~= site.y then F.leg(site.x, site.y) end
        F.face(site.dir); F.idle(20)
        local x0, y0 = F.pos()
        F.check(tag .. ": stands on the sand on foot facing the water",
          x0 == site.x and y0 == site.y and not surfing(),
          string.format("(%d,%d) avatar %02X", x0, y0, avatar()))

        -- Ask checkfieldmove where the Surf user is, the way the refusal's old guard did, so the
        -- log names the party shape whether or not the refusal still looks at it.
        F.w16(S.gSpecialVar_Result, 0xFFFF)
        runScript({ 0x7C, FIELD_MOVE_SURF, 0, 0x02 }); F.idle(20)
        local slot = F.r16(S.gSpecialVar_Result)

        clearText()
        F.press("A", 2)
        -- let the script run and the box type out, then clear it like a player would
        local sawScript = false
        for i = 1, 600 do
          if F.r8(S.sGlobalScriptContextStatus) == CONTEXT_RUNNING then sawScript = true end
          if sawScript and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN then break end
          F.idle(1)
        end
        F.idle(90)
        local text = decode(S.gStringVar4)
        F.L(string.format("  %s: script=%s surf slot=%d text=%q", tag, tostring(sawScript), slot, text))
        F.shot((tag:gsub("%W", "_")))

        F.check(tag .. ": the Surf user sits where the case puts it", slot == party.slot,
          string.format("slot=%d want=%d", slot, party.slot))
        F.check(tag .. ": an A press at the water runs a script", sawScript)
        F.check(tag .. ": the current-too-fast refusal prints",
          text:find("current is much too fast", 1, true) ~= nil, string.format("text=%q", text))

        for _ = 1, 4 do F.press("B", 2); F.idle(24) end
        local x1, y1 = F.pos()
        F.check(tag .. ": the player has not moved and is not surfing",
          x1 == x0 and y1 == y0 and not surfing(), string.format("(%d,%d) avatar %02X", x1, y1, avatar()))
        F.check(tag .. ": control comes back", awaitControl(600))
        -- trees hem the sand in to the east, so walk along the beach instead
        F.check(tag .. ": the player can walk along the beach afterwards", F.step("Down") or F.step("Up"))
      end)
    end
  end

  F.finish()
end)
