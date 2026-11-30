-- Walk from the port entrance to the notice. Only ticket and progression fixtures are staged.
local S = require("symbols")
local F = require("lib").new(S, "OlivineJettyNotice")
local tickets = {727, 728, 730, 731} -- S.S. Ticket, Eon Ticket, Aurora Ticket, Old Sea Map
local routes = {0x99B, 0x9BD, 0x9BE} -- FLAG_ENABLE_SHIP_{SOUTHERN,BIRTH,FARAWAY}_ISLAND
local shownTickets = {0x1AE, 0x1AF, 0x1B0}
local LAB_STATE, SHIP_STATE = 0x81, 0xA8 -- offsets in the regional variable bank

local function regionVar(offset)
  return F.sb3() + S.SaveBlock3.regionVars + offset * 2
end

local function flag(id, value)
  local addr = F.sb1() + S.SaveBlock1.flags + id // 8
  local mask = 1 << (id % 8)
  if value ~= nil then
    F.w8(addr, value and F.r8(addr) | mask or F.r8(addr) & ~mask)
  end
  return F.r8(addr) & mask
end

local function setTicket(item, present)
  if (F.itemCount(item) > 0) == present then return end
  -- Execute the field engine's additem or removeitem so the encrypted Bag remains valid.
  local script = S.gStringVar4 + 900
  for i, byte in ipairs({present and 0x44 or 0x45, item & 0xFF, item >> 8, 1, 0, 2}) do
    F.w8(script + i - 1, byte)
  end
  F.w8(S.sGlobalScriptContext, 0)
  F.w8(S.sGlobalScriptContext + 1, 1)
  F.w32(S.sGlobalScriptContext + 4, 0)
  F.w32(S.sGlobalScriptContext + S.ScriptCtx.scriptPtr, script)
  F.w8(S.sGlobalScriptContextStatus, 0)
  F.idle(24)
  assert((F.itemCount(item) > 0) == present, "failed to stage ticket " .. item)
end

local function voyage()
  local x, y = F.pos()
  local values = {F.grp(), F.mapn(), x, y, F.r16(regionVar(LAB_STATE)), F.r16(regionVar(SHIP_STATE)),
    F.r16(F.sb1() + S.SaveBlock1.vars + 0xFA * 2)} -- VAR_FERRY_DEPARTURE
  for _, id in ipairs(tickets) do table.insert(values, F.itemCount(id)) end
  for _, id in ipairs(routes) do table.insert(values, flag(id)) end
  for _, id in ipairs(shownTickets) do table.insert(values, flag(id)) end
  return table.concat(values, ",")
end

local punctuation = {[0] = " ", [0xAD] = ".", [0xF0] = ":", [0xFE] = "\n"}
local function shownText()
  local chars = {}
  for i = 0, 255 do
    local c = F.r8(S.gStringVar4 + i)
    if c == 0xFF then break end
    if c >= 0xBB and c <= 0xD4 then chars[#chars + 1] = string.char(65 + c - 0xBB)
    elseif c >= 0xD5 and c <= 0xEE then chars[#chars + 1] = string.char(97 + c - 0xD5)
    else chars[#chars + 1] = punctuation[c] or "?" end
  end
  return table.concat(chars)
end

local function readNotice(name, pages)
  local before = voyage()
  F.w8(S.gStringVar4, 0xFF)
  for i, page in ipairs(pages) do
    F.press("A", 2)
    F.idle(400) -- allow the slowest text speed to finish both lines
    local text = shownText()
    F.check(name .. " page " .. i, F.r8(S.sLockFieldControls) ~= 0 and text == page, text)
    if name == "MaidenReady" or name == "MixedRoutes" then F.shot(name .. i) end
  end
  F.press("B", 2)
  F.idle(60)
  F.check(name .. " returns control ashore with tickets and voyage unchanged",
    F.r8(S.sLockFieldControls) == 0 and F.ow() and before == voyage())
end

local function regular(southern, birth, faraway, frontier)
  return {"Olivine departures\nVermilion City: ready to sail.", "Southern Island\nEon Ticket" .. southern,
    "Birth Island\nAurora Ticket" .. birth, "Faraway Island\nOld Sea Map" .. faraway,
    "Battle Frontier\nS.S. Ticket" .. frontier}
end

F.run(function()
  if not F.check("new game", F.boot(100)) then F.finish(); return end
  if not F.check("enter Olivine port", F.warpTo(0,8,8, 0,0,8, 0,0,0, 88,8, "port")) then F.finish(); return end
  if not F.check("walk to jetty notice", F.route({{8,11},{9,14}}, "notice")) then F.finish(); return end
  F.face("Down")
  F.shot("Jetty")
  F.w16(regionVar(SHIP_STATE), 0)
  F.w16(regionVar(LAB_STATE), 10)
  setTicket(tickets[1], true) -- A ticket from Hoenn cannot substitute for Elm's clearance.
  readNotice("AwaitingElm", {"First sailing: Vermilion City.\nAwaiting clearance from Prof. Elm."})
  F.w16(regionVar(LAB_STATE), 11)
  setTicket(tickets[1], false)
  readNotice("MaidenNoTicket", {"Maiden voyage: Vermilion City.\nS.S. Ticket needed."})
  setTicket(tickets[1], true)
  readNotice("MaidenReady", {"Maiden voyage: Vermilion City.\nS.S. Ticket: ready to sail."})

  F.w16(regionVar(SHIP_STATE), 7)
  local needed, closed, ready = " needed.", " held. Route closed.", ": ready to sail."
  for _, id in ipairs(routes) do flag(id, true) end
  for _, id in ipairs(tickets) do setTicket(id, false) end
  readNotice("NoTickets", regular(needed, needed, needed, needed))
  for _, id in ipairs(tickets) do setTicket(id, true) end
  for _, id in ipairs(routes) do flag(id, false) end
  readNotice("ClosedRoutes", regular(closed, closed, closed, ready))
  flag(routes[1], true)
  flag(routes[3], true)
  readNotice("MixedRoutes", regular(ready, closed, ready, ready))
  flag(routes[2], true)
  readNotice("AllOpen", regular(ready, ready, ready, ready))
  F.check("can walk off after reading", F.leg(8,14))
  F.finish()
end)
