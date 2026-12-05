-- Runtime crawl at night (22:30 in game) of every Hoenn map (map groups 0 to 33). See lua/mapcrawl.lua for what each
-- arrival asserts and test/overworld/lua/MANIFEST.md for the entry.
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "MapCrawlHoennNight")
local crawl = require("mapcrawl")

F.run(function()
  if not F.boot(100) then F.check("boot to the hub", false); F.finish(); return end
  crawl.new(S, F, { night = true }):run("Hoenn")
  F.finish()
end)
