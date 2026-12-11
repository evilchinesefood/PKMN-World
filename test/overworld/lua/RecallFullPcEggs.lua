-- Gate team recall with every PC box full, a full party, Eggs and a Mail holder.
--
-- RegionalRecallMail refuses a recall into a full PC that would deposit more than it withdraws.
-- This suite plays the other side of that edge and the Egg cases around it. Hoenn remembers a team
-- of five Pokemon and an Egg (A). In the hub the player carries six others (Y): two Eggs, one Mail
-- holder and three Pokemon, and A sits in the PC with every other box slot full.
--   keep_preview: the gate's keep-current preview must list the party's Eggs as Eggs, without the
--     species inside them, and B at the confirmation must leave everything as it was.
--   recall_preview: the recall preview must list A's Egg the same way.
--   exact: the recall withdraws six and deposits six into the full PC. A must come back in its
--     order, the Egg still an Egg; every Y must be boxed, its Eggs still Eggs, the Mail holder
--     without its Mail and its letter in the PC mailbox intact; the PC must stay full with no
--     Pokemon lost or doubled, and every boxed and party Pokemon must decrypt.
--   short: with one of A released, five withdrawals for six deposits must be refused with the
--     "will not fit" line and touch nothing; then keep-current must still cross with the full PC.
-- Both previews must name each Egg "Egg", as the party menu does (#1292, the owner's choice B): the
-- message box is searched for the name drawn from the ROM's font, and "EGG" must not be found.
-- Debug and memory setup stand in for hub PC edits and for writing Mail; every gate talk, menu
-- choice and crossing, and the Hub Pass, use real input.
--
-- Run: test/overworld/mgba-run.sh test/overworld/lua/RecallFullPcEggs.lua <rom>
local here = (debug.getinfo(1, "S").source:sub(2)):match("^(.*[/\\])") or ""
package.path = here .. "?.lua;" .. package.path
local S = require("symbols")
local F = require("lib").new(S, os.getenv("PW_CASE_NAME") or "RecallFullPcEggs")
local G = require("glyphtext").new(F, S)

local HUB = {100, 0}
local SLOTS = 14 * 30
local gates = {
  {attendant=11, standardG=37, standardM=5},
  {attendant=16, standardG=84, standardM=23},
  {attendant=21, standardG=9, standardM=9},
}
local ITEM_ORANGE_MAIL, ITEM_HARBOR_MAIL = 199, 200
local MAIL_SIZE, MAIL_COUNT, PARTY_MAIL, MAIL_NONE = 36, 16, 6, 0xFF
local MON_MAIL = 85
local FLAG_SYS_POKEMON_GET = 0x948
local USM_ICO_PARTY = 1
local hubPass
local function where() local x,y=F.pos(); return string.format("%d/%d (%d,%d)",F.grp(),F.mapn(),x,y) end
local function mapIs(g,m) return F.grp()==g and F.mapn()==m end
local function travelBank() return F.sb3()+S.SaveBlock3.regionalTravel end
local function team(region) return travelBank()+4+(region-1)*52 end
local function teamCount(region) return F.r8(team(region)+48) end
local function count() return F.r8(S.gPartiesCount) end
local function party(slot) return S.gParties+(slot or 0)*S.Pokemon.size end
local function box(slot) return F.r32(S.gPokemonStoragePtr)+4+slot*80 end
local function mail(i) return F.sb1()+S.SaveBlock1.mail+i*MAIL_SIZE end
local function present(address) return (F.r8(address+19)&2)~=0 end
local function pid(address) return F.r32(address) end
local function followerSlot() return F.r8(F.sb2()+S.SaveBlock2.followerSlot) end
local function bytes(base,size)
  local result={}
  for i=0,size-1 do result[#result+1]=string.char(F.r8(base+i)) end
  return table.concat(result)
end
local function putBytes(base,value)
  for i=1,#value do F.w8(base+i-1,value:byte(i)) end
end
local function zero(address,size) for i=0,size-1 do F.w8(address+i,0) end end
local function flag(id,value)
  local base,offset
  if id>=0x6000 and id<0x6400 then base=F.sb3()+S.SaveBlock3.johtoFlags;offset=id-0x6000
  else base=F.sb1()+S.SaveBlock1.flags;offset=id end
  local a=base+offset//8
  local bit=1<<(offset%8)
  F.w8(a,value and (F.r8(a)|bit) or (F.r8(a)&(~bit&255)))
end

local function order(p)
  local o={}
  for i=0,3 do o[i]=F.r8(S.sSubstructOffsets+i*24+p%24)*3 end
  return o
end
local function decode(address)
  local key=F.r32(address)~F.r32(address+4)
  local w={}
  for i=0,11 do w[i]=F.r32(address+32+i*4)~key end
  local o=order(F.r32(address))
  local sub={}
  for i=0,3 do sub[i]={w[o[i]],w[o[i]+1],w[o[i]+2]} end
  return sub
end
local function encode(address,sub)
  local key=F.r32(address)~F.r32(address+4)
  local o=order(F.r32(address))
  local w={}
  for i=0,3 do for k=0,2 do w[o[i]+k]=sub[i][k+1] end end
  local checksum=0
  for i=0,11 do
    checksum=(checksum+(w[i]&65535)+(w[i]>>16))&65535
    F.w32(address+32+i*4,w[i]~key)
  end
  F.w16(address+28,checksum)
end
local function heldItem(address) return (decode(address)[0][1]>>16)&0x3FF end
local function setHeldItem(address,item)
  local sub=decode(address)
  sub[0][1]=(sub[0][1]&~(0x3FF<<16))|(item<<16)
  encode(address,sub)
end
-- A copy of the template with its own personality and no regional identity.
local function makeMon(dst,src,personality,size)
  putBytes(dst,src:sub(1,size))
  local sub=decode(dst)
  F.w32(dst,personality)
  sub[0][1]=sub[0][1]&0x03FFFFFF
  sub[0][2]=sub[0][2]&0x1FFFFFFF
  sub[0][3]=sub[0][3]&0x3FFFFFFF
  sub[1][2]=sub[1][2]&0xC7FF07FF
  sub[3][3]=sub[3][3]&0xEFFFFFFF
  encode(dst,sub)
end

local template
local function partyMon(slot,personality)
  makeMon(party(slot),template,personality,100)
  F.w8(party(slot)+MON_MAIL,MAIL_NONE)
end
local function boxMon(slot,personality) makeMon(box(slot),template,personality,80) end
local function setParty(pids)
  for i=0,5 do zero(party(i),100) end
  for i,p in ipairs(pids) do partyMon(i-1,p) end
  F.w8(S.gPartiesCount,#pids)
end
local function partyPids()
  local r={}
  for i=0,count()-1 do r[#r+1]=pid(party(i)) end
  return r
end
local function partyIs(pids,tag)
  local got=partyPids()
  local ok=#got==#pids
  for i=1,#pids do ok=ok and got[i]==pids[i] end
  local s={}
  for _,p in ipairs(got) do s[#s+1]=string.format("%X",p) end
  F.check(tag,ok,"party="..table.concat(s,","))
  return ok
end
local function findBox(p) for i=0,SLOTS-1 do if present(box(i)) and pid(box(i))==p then return i end end end
local function findParty(p) for i=0,count()-1 do if pid(party(i))==p then return i end end end
local function seq(base,n) local r={} for i=0,n-1 do r[#r+1]=base+i end return r end
-- The carried party as raw bytes, regional identities included, keyed by personality.
local function capture()
  local r={}
  for i=0,count()-1 do r[pid(party(i))]=bytes(party(i),100) end
  return r
end

-- Nine words of easy chat plus the item, so every message is distinct and checkable.
local function letter(seed,item)
  local w={}
  for i=0,8 do w[#w+1]=string.char((seed+i)&255,(seed>>8)&255) end
  return table.concat(w).."PLAYER\255\255\0\0\0\0"..string.char(25,0,item&255,item>>8,0,0)
end
local function giveMail(slot,index,seed,item)
  putBytes(mail(index),letter(seed,item))
  setHeldItem(party(slot),item)
  F.w8(party(slot)+MON_MAIL,index)
end
local function clearMailbox() for i=0,MAIL_COUNT-1 do zero(mail(i),MAIL_SIZE) end end
local function mailIndexOf(text)
  for i=0,MAIL_COUNT-1 do if bytes(mail(i),MAIL_SIZE)==text then return i end end
  return nil
end
-- Where the message is held now: the party holder's mail index, or nil.
local function heldLetter(p)
  local slot=findParty(p)
  if not slot then return nil end
  local index=F.r8(party(slot)+MON_MAIL)
  if index>=MAIL_COUNT then return nil end
  return index,bytes(mail(index),MAIL_SIZE),heldItem(party(slot))
end
local function mailSnapshot() return bytes(mail(0),MAIL_SIZE*MAIL_COUNT) end

local function drain()
  for _=1,30 do
    F.press("B",2); F.idle(16)
    if F.ensureFree() then return true end
  end
  return false
end
local function scriptMenuActive()
  for i=0,S.Task.count-1 do
    local a=S.gTasks+i*S.Task.stride
    local fn=F.r32(a+S.Task.func)&0xFFFFFFFE
    if F.r8(a+S.Task.isActive)~=0 and (fn==S.Task_HandleYesNoInput or fn==S.Task_HandleMultichoiceInput or fn==S.Task_CallYesOrNoCallback) then return true end
  end
  return false
end
local function menu(want,tag,maxA)
  for _=1,(maxA or 65) do
    if F.reportCrash(tag) then return false end
    if scriptMenuActive() then
      F.idle(12)
      for _=1,10 do
        local c=F.mcur()
        if c==want then
          F.shot(tag)
          for _=1,4 do
            F.press("A",2)
            for _=1,30 do
              if not scriptMenuActive() then F.idle(30);return true end
              F.idle(1)
            end
          end
          return false
        end
        F.press(c>want and "Up" or "Down",2);F.idle(12)
      end
      return false
    end
    F.press("A",2);F.idle(25)
  end
  F.shot(tag.."_nomenu")
  return false
end
local function awaitMap(g,m,tag)
  for _=1,220 do
    if mapIs(g,m) then F.idle(100);return true end
    if F.reportCrash(tag) then return false end
    F.press("A",2);F.idle(14)
  end
  F.shot(tag.."_failed")
  return false
end
local function debugParty()
  F.dbg();F.idle(40);F.sel(2);F.idle(40)
  for _=1,9 do F.press("Down",3);F.idle(16) end
  F.press("A",3);F.idle(180)
  drain()
  return count()==1
end
local function talkGate(region,tag)
  local x=gates[region].attendant
  if not F.route({{16,4},{x,4},{x,3}},tag.."_walk") then return false end
  F.face("Up");F.press("A",3);F.idle(60)
  return true
end
local function cross(region,teamChoice,tag,partial)
  if not talkGate(region,tag) then return false end
  if not menu(teamChoice,tag.."_team") then return false end
  if not menu(1,tag.."_arrival") then return false end
  if partial and not menu(0,tag.."_partial") then return false end
  if not menu(0,tag.."_confirm") then return false end
  return awaitMap(gates[region].standardG,gates[region].standardM,tag)
end
local function refusedCross(region,teamChoice,tag)
  if not talkGate(region,tag) then return false end
  if not menu(teamChoice,tag.."_team") then return false end
  for _=1,40 do
    if scriptMenuActive() then F.shot(tag.."_offered");return false end
    F.press("B",2);F.idle(20)
  end
  drain()
  return mapIs(HUB[1],HUB[2])
end
local function passToHub(tag)
  for attempt=1,3 do
    drain()
    F.w16(F.sb1()+S.SaveBlock1.registeredItem,hubPass)
    F.press("Select",2);F.idle(90)
    if menu(0,tag.."_confirm"..attempt) then return awaitMap(HUB[1],HUB[2],tag) end
  end
  return false
end
local function saveReload(tag)
  F.press("Start",2);F.idle(60)
  if not F.selectStartIcon(7) then F.check(tag.." save action available",false);return false end
  for _=1,8 do F.press("A",2);F.idle(90) end
  F.idle(300);drain()
  client.reboot_core();F.idle(240)
  if not F.boot(nil,true) then F.check(tag.." Continue",false);return false end
  drain()
  return true
end

local function menuMax() return F.rs8(S.sMenu+S.Menu.maxCursorPos) end
local function openParty()
  F.press("Start",2);F.idle(60)
  if not F.selectStartIcon(USM_ICO_PARTY) then F.L("  party icon not found");return false end
  F.press("A",2);F.idle(90)
  if F.cb2()~=(S.CB2_UpdatePartyMenu&~1) then F.L("  party menu did not open");return false end
  return true
end
local function closeParty()
  for _=1,4 do
    F.press("B",2);F.idle(60)
    if F.ow() then break end
  end
  drain()
end
-- The field action list ends Follow, Nickname, Cancel (src/swsh_party_menu.c).
local function partyFollow(slot,tag)
  if not openParty() then return false end
  for _=1,slot do F.press("Down",2);F.idle(12) end
  F.press("A",2);F.idle(40)
  for _=1,menuMax()-2 do F.press("Down",2);F.idle(12) end
  F.shot(tag.."_follow_row")
  F.press("A",2);F.idle(60)
  F.press("A",2);F.idle(40)
  closeParty()
  return true
end
local function partySwitch(a,b)
  if not openParty() then return false end
  for _=1,a do F.press("Down",2);F.idle(12) end
  F.press("L",2);F.idle(40)
  for _=1,b-a do F.press("Down",2);F.idle(12) end
  F.shot("switch_target")
  F.press("A",2);F.idle(90)
  closeParty()
  return true
end

local function setup()
  if not F.boot(HUB[1]) then return false end
  flag(0xDCF,true)
  flag(0x51,true)
  flag(0xA4B,true)
  flag(0x63F8,true)
  flag(0x94F,true)
  flag(0x95F,true) -- visited Slateport, so the standard Hoenn arrival is its harbor
  flag(FLAG_SYS_POKEMON_GET,true)
  F.w8(F.sb2()+S.SaveBlock2.introDoneBits,7)
  if not debugParty() then return false end
  template=bytes(party(),100)
  local seen={}
  for _,id in ipairs(select(2,F.keyItemSlot(0xFFFF))) do seen[id]=true end
  setParty(seq(0xA0,6))
  if not cross(3,1,"first_keep") then return false end
  for _,id in ipairs(select(2,F.keyItemSlot(0xFFFF))) do if not seen[id] then hubPass=id end end
  return hubPass~=nil and passToHub("depart_A") and teamCount(3)==6
end


local SPECIES_TOGEPI = 175
local function isEgg(address) return (F.r8(address+19)&4)~=0 end
local function checksumOk(address)
  local key=F.r32(address)~F.r32(address+4)
  local sum=0
  for i=0,11 do local w=F.r32(address+32+i*4)~key; sum=sum+(w&0xFFFF)+(w>>16) end
  return (sum&0xFFFF)==F.r16(address+28)
end
local function speciesOf(address) return decode(address)[0][1]&0x7FF end
local SCRIPT_BUF=S.gStringVar4+960
local function runScript(b)
  for i,v in ipairs(b) do F.w8(SCRIPT_BUF+i-1,v) end
  F.w8(S.sGlobalScriptContext,0); F.w8(S.sGlobalScriptContext+1,1)
  F.w32(S.sGlobalScriptContext+4,0)
  F.w32(S.sGlobalScriptContext+S.ScriptCtx.scriptPtr,SCRIPT_BUF)
  F.w8(S.sGlobalScriptContextStatus,0)
  for _=1,200 do F.idle(2); if F.r8(S.sGlobalScriptContextStatus)==2 then break end end
end
-- gStringVar4 as text (uppercase and lowercase letters, digits, a few marks).
local CH={}
for i=0,9 do CH[0xA1+i]=string.char(48+i) end
for i=0,25 do CH[0xBB+i]=string.char(65+i); CH[0xD5+i]=string.char(97+i) end
CH[0x00]=" "; CH[0xAD]="."; CH[0xB8]=","; CH[0xF0]=":"; CH[0xFE]="/"; CH[0xFA]="|"; CH[0xFB]="|"; CH[0x1B]="e"
local function text()
  local s={}
  for i=0,500 do
    local c=F.r8(S.gStringVar4+i)
    if c==0xFF then break end
    s[#s+1]=CH[c] or "?"
  end
  return table.concat(s)
end
local eggTemplate
local function partyEgg(slot,personality)
  makeMon(party(slot),eggTemplate,personality,100)
  F.w8(party(slot)+MON_MAIL,MAIL_NONE)
end
local function boxCount()
  local n=0
  for i=0,SLOTS-1 do if present(box(i)) then n=n+1 end end
  return n
end
local function allBoxedValid()
  for i=0,SLOTS-1 do if present(box(i)) and not checksumOk(box(i)) then return false,i end end
  return true
end
-- Where `text` is drawn in FONT_NORMAL in the field message box, with a blank column each side.
local MESSAGE_BAND = { x0 = 0, y0 = 104, x1 = 239, y1 = 159 }
local function inMessageBox(img, text)
  local w, h = G.width("normal", text) + 2, G.height("normal")
  return G.find(img, MESSAGE_BAND.x0, MESSAGE_BAND.y0, MESSAGE_BAND.x1 - w, MESSAGE_BAND.y1 - h, w, h,
    { { font = "normal", x = 1, y = 0, text = text } })
end
-- Talk to the Hoenn gate, choose the team row, then the arrival row, and read the preview at the
-- confirmation prompt. Leaves with B (cancel) unless confirm is true.
local function preview(teamChoice,tag)
  if not talkGate(3,tag) then return nil end
  if not menu(teamChoice,tag.."_team") then return nil end
  if not menu(1,tag.."_arrival") then return nil end
  local seen,last={},nil
  local shotEgg=false
  local eggShown,capsShown=false,false
  for _=1,200 do
    local t=text()
    if t~=last then last=t; seen[#seen+1]=t end
    if scriptMenuActive() then break end
    F.press("A",2); F.idle(20)
    local img=client.screenshotImage()
    if not eggShown and inMessageBox(img,"Egg") then eggShown=true; F.shot(tag.."_egg") end
    if not capsShown and inMessageBox(img,"EGG") then capsShown=true; F.shot(tag.."_egg_caps") end
    -- The second page is member 1 (an Egg in the keep preview): let it print, then shoot it.
    if not shotEgg and t:upper():find("EGG",1,true) then F.idle(60); F.press("A",2); F.idle(120); F.shot(tag.."_member1"); shotEgg=true end
  end
  F.shot(tag.."_confirm")
  for _=1,40 do
    if not scriptMenuActive() and F.ensureFree() then break end
    F.press("B",2); F.idle(20)
  end
  drain()
  F.check(tag..": an Egg's page names it Egg",eggShown)
  F.check(tag..": no page names an Egg EGG",not capsShown)
  return table.concat(seen," || ")
end

F.run(function()
  local ok=setup()
  F.check("setup: Hoenn remembers six and a Hub Pass is in hand",ok,where())
  if not ok then F.finish();return end
  -- An Egg template from the giveegg command, then A = five Pokemon and an Egg, remembered by a
  -- keep-current crossing into Hoenn and back.
  setParty({0xE0})
  runScript({0x7A,SPECIES_TOGEPI&255,SPECIES_TOGEPI>>8,0x02}); F.idle(20)
  eggTemplate=bytes(party(1),100)
  F.check("setup: an Egg template",isEgg(party(1)) and checksumOk(party(1)),string.format("flags=%02X",F.r8(party(1)+19)))
  local A={0xA0,0xA1,0xA2,0xA3,0xA4,0xA5}
  setParty({A[1],A[2]})
  partyEgg(2,A[3]); F.w8(S.gPartiesCount,3)
  for i=4,6 do partyMon(i-1,A[i]) end
  F.w8(S.gPartiesCount,6)
  F.check("A crosses into Hoenn with its Egg",cross(3,1,"keep_A"))
  F.check("back to the hub",passToHub("depart_A"))
  F.check("Hoenn remembers A",teamCount(3)==6,"count="..teamCount(3))
  local saved=capture()

  -- Hub: A boxed among a full PC; Y in the party (Eggs at 1 and 3, Mail on 2).
  local Y={0xD0,0xD1,0xD2,0xD3,0xD4,0xD5}
  local aSlots={0,29,30,211,418,419}
  local function fillPc(skip)
    for i=0,SLOTS-1 do zero(box(i),80) end
    for i,p in ipairs(A) do if i~=skip then putBytes(box(aSlots[i]),saved[p]:sub(1,80)) end end
    for i=0,SLOTS-1 do if not present(box(i)) then boxMon(i,0x10000+i) end end
  end
  local function setY()
    setParty({})
    partyEgg(0,Y[1]); partyMon(1,Y[2]); partyEgg(2,Y[3]); partyMon(3,Y[4]); partyMon(4,Y[5]); partyMon(5,Y[6])
    F.w8(S.gPartiesCount,6)
    clearMailbox()
    giveMail(1,0,0x5500,ITEM_ORANGE_MAIL)
  end
  fillPc(nil); setY()
  local letterY2=letter(0x5500,ITEM_ORANGE_MAIL)
  F.check("setup: the PC is full and Y carries two Eggs and a Mail holder",boxCount()==SLOTS and isEgg(party(0)) and isEgg(party(2))
    and heldItem(party(1))==ITEM_ORANGE_MAIL,"boxes="..boxCount())

  local keep=preview(1,"keep_preview")
  F.L("  keep preview: "..tostring(keep))
  F.check("keep_preview: the preview was read",keep~=nil and keep:find("Keep current party",1,true)~=nil)
  F.check("keep_preview: the party's Eggs are not named by species",keep~=nil and not keep:upper():find("TOGEPI",1,true),tostring(keep))
  partyIs(Y,"keep_preview: B left the party as it was")
  F.check("keep_preview: still in the hub",mapIs(HUB[1],HUB[2]),where())

  local rec=preview(0,"recall_preview")
  F.L("  recall preview: "..tostring(rec))
  F.check("recall_preview: the preview was read",rec~=nil and rec:find("Remembered regional team",1,true)~=nil)
  F.check("recall_preview: A's Egg is not named by species",rec~=nil and not rec:upper():find("TOGEPI",1,true),tostring(rec))
  partyIs(Y,"recall_preview: B left the party as it was")

  -- exact: six out, six in, the PC full before and after.
  local before=boxCount()+count()
  F.check("exact: recall A into the full PC",cross(3,0,"exact"))
  partyIs(A,"exact: A came back in its order")
  local ai=findParty(A[3])
  F.check("exact: A's Egg is still an Egg and decrypts",ai~=nil and isEgg(party(ai)) and checksumOk(party(ai)))
  local partyOk=true
  for i=0,count()-1 do partyOk=partyOk and checksumOk(party(i)) end
  F.check("exact: every party Pokemon decrypts",partyOk)
  local where1,where3,where2=findBox(Y[1]),findBox(Y[3]),findBox(Y[2])
  local allY=true
  for _,p in ipairs(Y) do allY=allY and findBox(p)~=nil end
  F.check("exact: every Y is boxed",allY)
  F.check("exact: Y's Eggs are still Eggs in the PC",where1 and where3 and isEgg(box(where1)) and isEgg(box(where3)))
  F.check("exact: the Mail holder was boxed without its Mail",where2 and heldItem(box(where2))==0)
  local moved=mailIndexOf(letterY2)
  F.check("exact: its letter is in the PC mailbox intact",moved~=nil and moved>=PARTY_MAIL,"index="..tostring(moved))
  F.check("exact: the PC is still full and nothing was lost or doubled",boxCount()==SLOTS and boxCount()+count()==before,
    string.format("boxes=%d party=%d before=%d",boxCount(),count(),before))
  local valid,bad=allBoxedValid()
  F.check("exact: every boxed Pokemon decrypts",valid,"slot "..tostring(bad))
  F.check("exact: Hoenn departure",passToHub("depart_exact"))

  -- short: A6 released, so five come out for six going in.
  saved=capture()
  fillPc(6); setY()
  local snapshot=bytes(box(0),80*SLOTS)
  local mailBefore=mailSnapshot()
  local tag="short"
  local said
  if talkGate(3,tag) and menu(0,tag.."_team") then
    local seen,last={},nil
    for _=1,60 do
      local t=text()
      if t~=last then last=t; seen[#seen+1]=t end
      if scriptMenuActive() then break end
      F.press("A",2); F.idle(20)
      if F.ensureFree() then break end
    end
    said=table.concat(seen," || ")
    F.shot(tag.."_refusal")
    drain()
  end
  F.L("  short said: "..tostring(said))
  F.check("short: the recall is refused with the PC line",said~=nil and said:find("will not fit",1,true)~=nil,tostring(said))
  F.check("short: still in the hub",mapIs(HUB[1],HUB[2]),where())
  partyIs(Y,"short: the party is untouched")
  F.check("short: no box slot changed",bytes(box(0),80*SLOTS)==snapshot)
  F.check("short: no Mail record changed",mailSnapshot()==mailBefore)
  F.check("short: keep-current still crosses with the full PC",cross(3,1,"short_keep"))
  partyIs(Y,"short: Y arrives in Hoenn")
  F.check("no crash",not F.crashScreen())
  F.finish()
end)
