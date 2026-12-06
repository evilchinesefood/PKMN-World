-- The Battle Frontier is a set of Hoenn maps that a Kanto or a Johto campaign reaches through the
-- hub's Frontier attendant, and the attendant leaves SaveBlock2.currentRegion alone. Every field
-- move asks HasFieldMoveBadge(GetActiveRegion(), move), so at the Frontier a Kanto player must still
-- be measured against Kanto's badges and a Johto player against Johto's, never against the Hoenn
-- bank the maps' MAPSEC names. FieldMoveBadgeMatrix stages the campaign by hand at the Frontier West
-- shore and has no Frontier waterfall; this suite travels there with real input instead.
--
-- For each campaign (champion flag and campaign region are setup): walk to the attendant at (4,2),
-- talk, YES; walk through the reception gate (the first visit's welcome walks the player off the
-- door, so the walk goes back to its column) out to Battle Frontier West, then 80 steps east to the
-- Frontier East shore at (34,58), the nearest shore a walker reaches, and face the sea. A runs these
-- cells: a Magikarp with the campaign's Surf badge, and with the Surf tool, runs nothing; a Mew that
-- can learn Surf runs nothing with no badges or with only the other two banks, is offered Surf with
-- the tool or the campaign's own badge (NO stays ashore), and a Mew that knows Surf surfs on YES. On
-- the sea, A with every badge and the Dive tool runs nothing (no dive map here). Then, warped
-- surfing into the pool below the Frontier East falls (the upper pond at the shore is walled off
-- from the falls), A facing the falls refuses with the falls' own line with no badges, with the other
-- banks plus every own badge but the gate, and for a Magikarp with the badge; offers with the tool or
-- the badge; and YES rides up. Gates from each source game: Kanto Surf = Soul (4), Waterfall =
-- Volcano (6); Johto Surf = Fog (3), Waterfall = Rising (7).
--
-- Run via test/overworld/mgba-run.sh test/overworld/lua/FrontierCampaignWaterPrompts.lua <rom.gba>
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "FrontierCampaignWaterPrompts")

local HUB = 100
local FRONTIER_GRP, WEST, EAST, GATE_MAP = 26, 4, 14, 50
local CONTEXT_RUNNING, CONTEXT_SHUTDOWN = 0, 2
local SPECIES_MEW, SPECIES_MAGIKARP = 151, 129
local MOVE_SURF, MOVE_WATERFALL, MOVE_DIVE, MOVE_POUND, MOVE_SPLASH = 57, 127, 291, 1, 150
local FLAG_SYS_POKEMON_GET = 0x948
local CHAMPION = { kanto = 0xA48, johto = 0xA49 }
local BADGE = { hoenn = 0x94F, kanto = 0xA4B, johto = 0x63F8 }
local REGION_ID = { kanto = 1, johto = 2, hoenn = 3 }
local GATE = { kanto = { surf = 4, waterfall = 6 }, johto = { surf = 3, waterfall = 7 } }
local TOOL = { surf = 876, waterfall = 879, dive = 880 }
local AVATAR_SURFING = 1 << 3
local ONLY = os.getenv("PW_FCWP_ONLY")

local function want(tag)
  if not ONLY then return true end
  for part in ONLY:gmatch("[^,]+") do if tag:find(part, 1, true) then return true end end
  return false
end
local function freeOnField()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) == CONTEXT_SHUTDOWN
end
local function hasControl()
  return F.ow() and F.r8(S.sLockFieldControls) == 0 and F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_RUNNING
end
local function avatar() return F.r8(S.gPlayerAvatar) end
local function surfing() return (avatar() & AVATAR_SURFING) ~= 0 end
local function campaign() return F.r8(F.sb2() + S.SaveBlock2.currentRegion) end
local function where()
  local x, y = F.pos()
  return string.format("%d/%d (%d,%d) avatar=%02X campaign=%d", F.grp(), F.mapn(), x, y, avatar(), campaign())
end

local SCRIPT_BUF = S.gStringVar4 + 960
local function runScript(bytes)
  for i, b in ipairs(bytes) do F.w8(SCRIPT_BUF + i - 1, b) end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus, CONTEXT_RUNNING)
  for _ = 1, 200 do F.idle(4); if hasControl() then break end end
  F.idle(20)
end
local function le16(t, v) t[#t + 1] = v & 0xFF; t[#t + 1] = (v >> 8) & 0xFF end
local function le32(t, v) le16(t, v & 0xFFFF); le16(t, (v >> 16) & 0xFFFF) end
local function createMon(species, level, moves)
  local b = { 0x23 }; le32(b, S.ScrCmd_createmon | 1)
  b[#b + 1] = 0; b[#b + 1] = 6
  le16(b, species); le16(b, level)
  le32(b, (1 << 17) | (1 << 18) | (1 << 19) | (1 << 20))
  for i = 1, 4 do le16(b, (moves and moves[i]) or 0) end
  b[#b + 1] = 0x02
  runScript(b)
end
local function clearParty()
  for i = 0, 6 * S.Pokemon.size - 4, 4 do F.w32(S.gParties + i, 0) end
  F.w8(S.gPartiesCount, 0)
end
local function party(kind)
  clearParty()
  if kind == "nomon" then createMon(SPECIES_MAGIKARP, 50, { MOVE_SPLASH })
  elseif kind == "learn" then createMon(SPECIES_MEW, 50, { MOVE_POUND })
  else createMon(SPECIES_MEW, 50, { MOVE_SURF, MOVE_WATERFALL, MOVE_DIVE, MOVE_POUND }) end
  local a = F.sb1() + S.SaveBlock1.flags + FLAG_SYS_POKEMON_GET // 8
  F.w8(a, F.r8(a) | (1 << (FLAG_SYS_POKEMON_GET % 8)))
end
local function flagAddr(n)
  if n >= 0x6000 then return F.sb3() + S.SaveBlock3.johtoFlags + (n - 0x6000) // 8 end
  return F.sb1() + S.SaveBlock1.flags + n // 8
end
local function putFlag(n, on)
  local a, m = flagAddr(n), 1 << (n % 8)
  F.w8(a, on and (F.r8(a) | m) or (F.r8(a) & ~m & 0xFF))
end
local function putBadges(region, own, others)
  for name, base in pairs(BADGE) do
    for i = 0, 7 do
      if name == region then putFlag(base + i, own[i] == true) else putFlag(base + i, others) end
    end
  end
end
local function tool(id, on)
  local b = { on and 0x44 or 0x45 }; le16(b, id); le16(b, 1); b[#b + 1] = 0x02
  runScript(b)
end
local function instantText()
  local a = F.sb2() + S.SaveBlock2.optionsU16
  F.w16(a, (F.r16(a) & ~7) | 3)
end
local function repel() F.w16(F.sb1() + S.SaveBlock1.vars + (0x4021 - 0x4000) * 2, 250) end

local CHARS = { [0x00] = " ", [0x1B] = "e", [0xAB] = "!", [0xAC] = "?", [0xAD] = ".", [0xAE] = "-", [0xB0] = "...",
                [0xB4] = "'", [0xB3] = "'", [0xB8] = ",", [0xFE] = " ", [0xFA] = " ", [0xFB] = " " }
local function decode(addr, max)
  local t = {}
  for i = 0, (max or 300) - 1 do
    local b = F.r8(addr + i)
    if b == 0xFF then break end
    if b >= 0xA1 and b <= 0xAA then t[#t + 1] = string.char(48 + b - 0xA1)
    elseif b >= 0xBB and b <= 0xD4 then t[#t + 1] = string.char(65 + b - 0xBB)
    elseif b >= 0xD5 and b <= 0xEE then t[#t + 1] = string.char(97 + b - 0xD5)
    elseif CHARS[b] then t[#t + 1] = CHARS[b]
    else t[#t + 1] = "~" end
  end
  return (table.concat(t):gsub("%s+", " "):gsub("^ ", ""):gsub(" $", ""))
end

-- A (or B) once; answer the first YES/NO box; B through messages. Returns texts, asked, ran.
local function press(tag, key, answer)
  F.w8(S.gStringVar4, 0xFF)
  local ran, texts, last, asked, free, stood = false, {}, nil, false, 0, 0
  F.press(key, 2)
  for i = 1, 2400 do
    if F.r8(S.sGlobalScriptContextStatus) ~= CONTEXT_SHUTDOWN or F.r8(S.sLockFieldControls) ~= 0 then ran = true end
    local t = decode(S.gStringVar4)
    if t ~= "" and t ~= last then texts[#texts + 1] = t; last = t; stood = 0 else stood = stood + 1 end
    if F.taskLive(S.Task_HandleYesNoInput) then
      if not asked then
        asked = true
        F.idle(8)
        F.shot(tag .. "_ask")
        F.press(answer == "yes" and "A" or "B", 2)
        stood = 0
      end
    elseif i > 30 and freeOnField() then
      free = free + 1
      if free > 20 then break end
    else
      free = 0
      if stood >= 30 and last ~= nil then F.press("B", 2); stood = 0 end
    end
    if i % 40 == 0 and F.reportCrash(tag) then break end
    F.idle(1)
  end
  F.L(string.format("    %s: ran=%s asked=%s texts=[%s] %s", tag, tostring(ran), tostring(asked),
    table.concat(texts, " | "), where()))
  return texts, asked, ran
end

local function move(dir)
  local x0, y0, m0 = F.pos(), select(2, F.pos()), F.mapn()
  for _ = 1, 40 do
    joypad.set({ [dir] = true }); emu.frameadvance()
    local x, y = F.pos()
    if x ~= x0 or y ~= y0 or F.mapn() ~= m0 then F.idle(12); return true end
  end
  F.idle(8)
  return false
end
local function walkRuns(runs, tag)
  for _, r in ipairs(runs) do
    for _ = 1, r[2] do
      local ok = false
      for _ = 1, 6 do if move(r[1]) then ok = true; break end F.idle(30) end
      if not ok then F.L(string.format("    %s: blocked going %s at %s", tag, r[1], where())); return false end
    end
  end
  return true
end
local function d3(n) return (n // 100) % 10, (n // 10) % 10, n % 10 end
local function warpToCoords(g, m, x, y, tag)
  for _ = 1, 4 do
    F.dbg(); F.sel(0); F.sel(1); F.idle(20)
    F.spin(d3(g)); F.spin(d3(m))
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
          if freeOnField() then break end
          if i % 20 == 0 then F.press("B", 2) else F.idle(1) end
        end
        return true
      end
    end
    F.bOut(5)
  end
  F.shot(tag .. "_warpfail")
  return false
end

local SURF_ASK = "The water is dyed a deep blue... Would you like to SURF?"
local FALLS_CANT = "A wall of water is crashing down with a mighty roar."
local FALLS_ASK = "It's a large waterfall. Would you like to use WATERFALL?"

-- From the gate's Frontier door, west (26,61), to the shore at east (34,58), facing Down.
local TO_SHORE = { { "Up", 1 }, { "Right", 1 }, { "Up", 6 }, { "Right", 1 }, { "Up", 3 }, { "Right", 1 }, { "Up", 1 },
  { "Right", 19 }, { "Down", 2 }, { "Right", 37 }, { "Down", 3 }, { "Right", 1 }, { "Down", 1 }, { "Right", 1 },
  { "Down", 1 }, { "Right", 3 }, { "Down", 1 } }

local function travel(region)
  local tag = region .. "_travel"
  F.check(tag .. ": walked to the hub's Frontier attendant", F.leg(4, 3), where())
  F.face("Up")
  local texts, asked = press(tag .. "_attendant", "A", "yes")
  F.check(tag .. ": the attendant offered the Frontier", asked, table.concat(texts, " | "))
  for _ = 1, 600 do if F.grp() == FRONTIER_GRP and freeOnField() then break end F.idle(2) end
  F.check(tag .. ": arrived in the reception gate", F.grp() == FRONTIER_GRP and F.mapn() == GATE_MAP, where())
  instantText(); repel()
  -- A first visit runs the gate's welcome, which walks the player off the door; go back to the
  -- door's column, then north to the Frontier door at (4,1).
  local gx, gy = F.pos()
  if gx ~= 4 then F.leg(4, gy) end
  local ok = walkRuns({ { "Up", select(2, F.pos()) - 1 } }, tag .. "_gate")
  for _ = 1, 400 do if F.mapn() == WEST and freeOnField() then break end F.idle(2) end
  F.check(tag .. ": out on Battle Frontier West", F.grp() == FRONTIER_GRP and F.mapn() == WEST, where())
  local x, y = F.pos()
  local runs = TO_SHORE
  if not (x == 26 and y == 61) then runs = { table.unpack(TO_SHORE, 2) } end
  repel()
  ok = walkRuns(runs, tag .. "_shore")
  x, y = F.pos()
  F.shot(tag .. "_shore")
  F.check(tag .. ": walked to the Frontier East shore (34,58)", F.mapn() == EAST and x == 34 and y == 58, where())
  F.check(tag .. ": the campaign is still " .. region, campaign() == REGION_ID[region], where())
end

local function surfCells(region)
  local gate = GATE[region].surf
  local cells = {
    { id = "nomon_badge", party = "nomon", own = { [gate] = true }, others = false, tool = false, want = "none" },
    { id = "nomon_tool", party = "nomon", own = {}, others = false, tool = true, want = "none" },
    { id = "no_badge", party = "learn", own = {}, others = false, tool = false, want = "none" },
    { id = "other_banks", party = "learn", own = {}, others = true, tool = false, want = "none" },
    { id = "tool_only", party = "learn", own = {}, others = false, tool = true, want = "ask" },
    { id = "own_badge", party = "learn", own = { [gate] = true }, others = false, tool = false, want = "ask" },
    { id = "use", party = "knows", own = { [gate] = true }, others = false, tool = false, want = "use" },
  }
  for _, c in ipairs(cells) do
    local tag = region .. "_surf_" .. c.id
    party(c.party); putBadges(region, c.own, c.others); tool(TOOL.surf, c.tool); repel()
    F.face("Down")
    local texts, asked, ran = press(tag, "A", c.want == "use" and "yes" or "no")
    if c.want == "none" then
      F.check(tag .. ": nothing happens", not ran and #texts == 0 and not surfing(), where())
    elseif c.want == "ask" then
      F.check(tag .. ": offered, NO stays ashore", asked and texts[1] == SURF_ASK and not surfing(), table.concat(texts, " | "))
    else
      F.check(tag .. ": offered, YES surfs", asked and texts[1] == SURF_ASK and surfing(), table.concat(texts, " | ") .. " " .. where())
      F.shot(tag .. "_after")
    end
    F.check(tag .. ": control returns", freeOnField(), where())
    tool(TOOL.surf, false)
  end
  -- On the pond: A at shallow sea with Dive's badge and tool runs nothing (no dive map here).
  putBadges(region, { [0] = true, [1] = true, [2] = true, [3] = true, [4] = true, [5] = true, [6] = true, [7] = true }, false)
  tool(TOOL.dive, true)
  move("Down")
  local texts, asked, ran = press(region .. "_pond_dive", "A", "no")
  F.check(region .. " pond: A on the Frontier sea runs nothing", not ran and #texts == 0 and surfing(), where())
  tool(TOOL.dive, false)
end

local function fallsCells(region)
  local tag0 = region .. "_falls"
  party("knows")
  F.check(tag0 .. ": placed in the pool below the Frontier East falls", warpToCoords(FRONTIER_GRP, EAST, 36, 68, tag0), where())
  F.w32(S.gCurrentRegion, REGION_ID[region]); F.w8(F.sb2() + S.SaveBlock2.currentRegion, REGION_ID[region])
  instantText(); repel()
  move("Up")
  F.check(tag0 .. ": surfing at (36,67)", surfing() and select(2, F.pos()) == 67, where())
  local gate = GATE[region].waterfall
  local gap = {}
  for i = 0, 7 do if i ~= gate then gap[i] = true end end
  local cells = {
    { id = "no_badge", party = "learn", own = {}, others = false, tool = false, want = "cant" },
    { id = "other_banks", party = "learn", own = gap, others = true, tool = false, want = "cant" },
    { id = "nomon_badge", party = "nomon", own = { [gate] = true }, others = false, tool = false, want = "cant" },
    { id = "tool_only", party = "learn", own = {}, others = false, tool = true, want = "ask" },
    { id = "own_badge", party = "learn", own = { [gate] = true }, others = false, tool = false, want = "ask" },
    { id = "use", party = "knows", own = { [gate] = true }, others = false, tool = false, want = "use" },
  }
  for _, c in ipairs(cells) do
    local tag = tag0 .. "_" .. c.id
    party(c.party); putBadges(region, c.own, c.others); tool(TOOL.waterfall, c.tool); repel()
    local DIR = 2
    for i = 0, 15 do
      local b = S.gObjectEvents + i * S.ObjectEvent.stride
      if (F.r8(b) & 1) == 1 and F.r8(b + S.ObjectEvent.localId) == 255 then
        if (F.r8(b + S.ObjectEvent.facing) & 0xF) ~= DIR then F.face("Up") end
        break
      end
    end
    local y0 = select(2, F.pos())
    local texts, asked = press(tag, "A", c.want == "use" and "yes" or "no")
    if c.want == "cant" then
      F.check(tag .. ": refused with the falls' own line", not asked and texts[1] == FALLS_CANT, table.concat(texts, " | "))
    elseif c.want == "ask" then
      F.check(tag .. ": offered, NO stays below", asked and texts[1] == FALLS_ASK and select(2, F.pos()) == y0, table.concat(texts, " | "))
    else
      for _ = 1, 300 do if freeOnField() then break end F.idle(2) end
      local _, y = F.pos()
      F.check(tag .. ": offered, YES rides up the falls", asked and texts[1] == FALLS_ASK and y < y0 - 1, table.concat(texts, " | ") .. " " .. where())
      F.shot(tag .. "_after")
    end
    F.check(tag .. ": control returns", freeOnField(), where())
    tool(TOOL.waterfall, false)
  end
end

local function campaignRun(region)
  F.w32(S.gCurrentRegion, REGION_ID[region]); F.w8(F.sb2() + S.SaveBlock2.currentRegion, REGION_ID[region])
  putFlag(CHAMPION[region], true)
  party("learn"); instantText()
  travel(region)
  if want(region .. "_surf") then surfCells(region) end
  if want(region .. "_falls") then fallsCells(region) end
  putFlag(CHAMPION[region], false)
end

F.run(function()
  if not F.boot(HUB) then F.check("boot", false); F.finish(); return end
  for _, region in ipairs({ "kanto", "johto" }) do
    if want(region) then
      if F.grp() ~= HUB then
        F.check(region .. ": back to the hub", warpToCoords(HUB, 0, 4, 5, region .. "_hub"), where())
      end
      campaignRun(region)
    end
  end
  F.L(string.format("  frames used: %d", emu.framecount()))
  F.check("no crash screen", not F.crashScreen())
  F.finish()
end)
