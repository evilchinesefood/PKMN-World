-- A pressed again within the same frames as a talk that gives something: the gift comes once.
-- Three givers, one a region: Rustboro's Cutter (HM01), Route 1's Poke Mart clerk (Potion), who walks up
-- and down, and Cherrygrove's fisherman (Mystic Water), who asks first. From one savestate in front of each,
-- A is hammered in seven rhythms, from every other frame to one with a direction held, through the gift, the
-- last box and at least one whole talk after it. Every time: one gift, its flag set, control back, nobody
-- left frozen, and the giver answers again with the line that follows the gift.
-- Real input: the walk up to each giver and every press. Setup: a script warp near them.
-- PW_TTF_ONLY=<cutter|clerk|fisherman> runs one.
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "TalkTwiceSameFrames")
local W = require("livewalk").new(S, F, 24)
local ONLY = os.getenv("PW_TTF_ONLY") or ""
local HUB = 100
local FROZEN = 1                                 -- bit 8 of the object event's first word

-- on, off: frames A is down and up; with = a direction held along
local RHYTHMS = { { 1, 1 }, { 1, 2 }, { 2, 1 }, { 1, 3 }, { 3, 2 }, { 1, 1, "Down" }, { 1, 7, "Left" } }
local GIVERS = {
  { name = "cutter", map = { g = 11, m = 11 }, at = { 7, 7 }, id = 1, item = 682, flag = 0x89, after = "CUT" },
  { name = "clerk", map = { g = 37, m = 19 }, at = { 8, 28 }, id = 1, item = 28, flag = 0xC70, after = "Please come see us" },
  { name = "fisherman", map = { g = 75, m = 1 }, at = { 20, 19 }, id = 2, item = 427, flag = 0x6027, after = "Back to fishing" },
}

local function flagGet(id)
  if id < 0x6000 then return W.flagGet(id) end
  return (F.r8(F.sb3() + S.SaveBlock3.johtoFlags + (id - 0x6000) // 8) >> (id % 8)) & 1 == 1
end
local function object(localId)
  for i = 0, 15 do
    local o = S.gObjectEvents + i * S.ObjectEvent.stride
    if (F.r8(o) & 1) ~= 0 and F.r8(o + S.ObjectEvent.localId) == localId then return F.rs16(o + 0x10) - 7, F.rs16(o + 0x12) - 7 end
  end
end
local function anyFrozen()
  for i = 0, 15 do
    local o = S.gObjectEvents + i * S.ObjectEvent.stride
    if (F.r8(o) & 1) ~= 0 and (F.r8(o + 1) & FROZEN) ~= 0 then return F.r8(o + S.ObjectEvent.localId) end
  end
  return nil
end
-- Walk next to the giver, face them, and keep the state from which one A press starts the talk.
local function standBefore(g, path)
  for _ = 1, 40 do
    local bx, by = object(g.id)
    if not bx then return false end
    for _, d in ipairs({ { 0, 1, "Up" }, { 1, 0, "Left" }, { -1, 0, "Right" }, { 0, -1, "Down" } }) do
      local t = W.tile(bx + d[1], by + d[2])
      if t and t.col == 0 and W.plan(bx + d[1], by + d[2]) then
        W.go(bx + d[1], by + d[2], g.name); F.face(d[3])
        client.savestate(path)
        F.press("A", 2); F.idle(8)
        if not W.hasControl() then client.loadstate(path); return true end
        break
      end
    end
  end
  return false
end

F.run(function()
  if not F.check("setup", F.boot(HUB), W.where()) then F.finish(); return end
  W.createMon(130, 60, { 57, 33, 0, 0 })
  for _, g in ipairs(GIVERS) do
    if ONLY == "" or ONLY == g.name then
      local path = os.getenv("PW_OUT") .. g.name .. ".ss"
      F.check(g.name .. ": near the giver", W.warpScript(g.map, g.at[1], g.at[2]), W.where())
      if F.check(g.name .. ": A starts the talk", standBefore(g, path), W.where()) then
        for n, r in ipairs(RHYTHMS) do
          client.loadstate(path)
          local before, tag = W.qty(g.item), string.format("%s %d on %d off%s", g.name, r[1], r[2], r[3] and " with " .. r[3] or "")
          local starts, had, given = 0, true, nil
          for i = 0, 6000 do
            local keys = { A = i % (r[1] + r[2]) < r[1] or nil }
            if r[3] then keys[r[3]] = true end
            joypad.set(keys); emu.frameadvance()
            local free = W.hasControl()
            if had and not free then starts = starts + 1 end
            had = free
            if flagGet(g.flag) and not given then given = starts end
            if given and starts >= given + 3 then break end
          end
          joypad.set({})
          for _ = 1, 60 do if W.awaitControl(40) then break end; F.press("B", 2); F.idle(12) end
          F.idle(60)
          local detail = string.format("%d -> %d, talks=%d", before, W.qty(g.item), starts)
          F.check(tag .. ": one gift", W.qty(g.item) == before + 1 and flagGet(g.flag), detail)
          F.check(tag .. ": control back, nobody frozen", W.hasControl() and not anyFrozen(), W.where() .. " frozen=" .. tostring(anyFrozen()))
          if n == 1 then
            F.check(g.name .. ": the giver can be stood before again", standBefore(g, path .. "2"), W.where())
            F.check(g.name .. ": answers with the line after the gift", W.said(W.talk(nil, nil, nil, g.name .. "_after"), g.after))
            F.check(g.name .. ": and gives nothing more", W.qty(g.item) == before + 1)
            F.shot(g.name .. "_after")
          end
        end
      end
      os.remove(path); os.remove(path .. "2")
    end
  end
  F.check("no crash", not F.reportCrash("end"))
  F.L("  frames " .. emu.framecount())
  F.finish()
end)
