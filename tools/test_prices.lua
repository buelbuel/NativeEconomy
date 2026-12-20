local now=1800010000
local day=math.floor(now/86400)*86400
local frames,timers={},{}
function time() return now end
function UnitFactionGroup() return "Horde" end
function GetRealmName() return "Forever EU Normal" end
function InCombatLockdown() return false end
function hasanysecretvalues() return false end
function issecrettable() return false end
function debugprofilestop() return 0 end
C_Map={GetBestMapForUnit=function()return 85 end}
AuctionHouseFrame={IsShown=function()return true end}
C_Timer={After=function(_,f)frames[#frames+1]=f end,NewTimer=function(delay,f)
local t={delay=delay,f=f,Cancel=function(self) self.off=true end}
timers[#timers+1]=t
return t end}
local function drain() while #frames>0 do table.remove(frames,1)() end end
local ns={}
local market="EU / normal / horde"
local invalid
C_AuctionHouse={ReplicateItems=function()end,GetNumReplicateItems=function()return 351 end,
GetReplicateItemInfo=function(i)
 if i==0 then ns.scanEvent("REPLICATE_ITEM_LIST_UPDATE") end
 if invalid and i==350 then return end
 return "",1,2,0,0,0,0,0,0,i==350 and 100 or 200,0,0,0,0,0,0,7
end}
NativeEconomyCharacterDB={options={},localScans={[market]={hours={{at=now-5000,prices={[7]=30}}},days={{at=day,prices={[7]=30}}}}}}
local function data(stamp)
 ns.data={market=market,version=1,updated=stamp,current={[7]=500,[8]=20},hours={stamp},hourly={[7]="500"},days={day},daily={[7]="500"}}
end
data(now-3599)
for _,name in ipairs({"Core","Prices","Scanner"}) do assert(loadfile("NativeEconomy/"..name..".lua"))("",ns) end
C_AddOns={GetAddOnMetadata=function()end}
Enum={TooltipDataType={Item=1}}
local add
TooltipDataProcessor={AddTooltipPostCall=function(_,f)add=f end}
local item={id=7}
GameTooltip={HookScript=function(self,_,f)self.clear=f end,IsVisible=function()return true end,IsForbidden=function()return false end,GetPrimaryTooltipData=function()return item end,AddDoubleLine=function()end,AddLine=function()end,Show=function()end,RebuildFromTooltipInfo=function(self) self.clear();add(self,item);self.redrawn=true end}
ns.scanStatusChanged=function()end
ns.wealthPricesChanged=function()end
ns.craftingRefresh=function()end
ns.watchPricesChanged=function()end
NativeEconomyDB={period=3,dock=3,theme=2}
date=os.date
function wipe(t) for k in pairs(t) do t[k]=nil end end
local E=ns.economy
ns.initEconomy()
assert(NativeEconomyDB.theme==nil and NativeEconomyDB.period==3 and NativeEconomyDB.dock==3)
assert(E.Market()==market and E.Price(7)==500 and timers[1].delay==1)
add(GameTooltip,item)
now=now+1
assert(E.Price(7)==30 and timers[1].off)
drain()
assert(GameTooltip.redrawn and E.Price(7)==30 and ns.data.current==nil)
assert(#E.History(7,true,1)==2)
data(now-50)
E.ResolvePrices(market)
local expiry=timers[#timers]
local function start()
 E.StartScan()
 ns.scanEvent("REPLICATE_ITEM_LIST_UPDATE")
 ns.scanEvent("REPLICATE_ITEM_LIST_UPDATE")
end
start()
assert(E.Price(7)==500)
drain()
assert(expiry.off and E.Price(7)==50 and not E.Price(8))
assert(E.LocalScans().hours[1].blocks and E.Median7(7)==30)
assert(E.History(7,true,1)[1].price==30)
data(now)
E.ResolvePrices(market)
assert(E.Price(7)==50)
local hours=E.LocalScans().hours
now=now+901
invalid=true
start();drain()
assert(E.LocalScans().hours==hours and E.Price(7)==50)
now=now+901
invalid=false
start();ns.scanEvent("AUCTION_HOUSE_CLOSED");drain()
assert(E.LocalScans().hours==hours)
NativeEconomyCharacterDB.localScans=nil
data(now-3600)
E.ResolvePrices(market)
assert(not E.HasPrices() and E.Median7(7)==500 and not ns.data.current)
data(now+10)
E.ResolvePrices(market)
assert(not E.HasPrices())
data(now)
ns.data.market="US / normal / horde"
E.ResolvePrices(market)
assert(not E.HasPrices() and #E.History(7,true,1)==0)
data(now)
ns.data.hours={now,now}
E.ResolvePrices(market)
assert(not E.HasPrices())
data(now)
ns.data.current[8]=0
E.ResolvePrices(market)
assert(not E.Price(8))
now=now+3600
timers[#timers].f()
drain()
assert(not E.HasPrices() and E.Median7(7)==500)
ns.data=nil
E.ResolvePrices(market)
now=now+901
start();drain()
assert(E.Price(7)==50)
print("scanner, history, tooltip, precedence, expiry, standalone passed")
