-- The Slateport tent of FollowerChoiceTentLobby.lua (same file, same checks; see its header and the
-- MANIFEST entry).
--
-- Run via: test/overworld/mgba-run.sh test/overworld/lua/FollowerChoiceTentLobbySlateport.lua <rom.gba>

local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
PW_TENT_CASE = "FollowerChoiceTentLobbySlateport"
dofile(here .. "FollowerChoiceTentLobby.lua")
