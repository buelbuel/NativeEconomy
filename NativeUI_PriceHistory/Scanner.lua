local _,ns=...
local E=ns.economy
local AH=C_AuctionHouse
local request,job,message
local cooldown=900
local cities={
    Horde={[85]=true,[88]=true,[90]=true,[1454]=true,[1456]=true,[1458]=true},
    Alliance={[84]=true,[87]=true,[89]=true,[1453]=true,[1455]=true,[1457]=true}
}
-- Keep neutral houses out of the faction database. Only known faction
-- capital maps are enabled in this first scanner version.
local function AtFactionHouse()
    local faction=UnitFactionGroup("player")
    local allowed=cities[faction]
    if not allowed or not C_Map then return false end
    local id=C_Map.GetBestMapForUnit("player")
    for i=1,8 do
        if not E.Number(id) or id==0 then break end
        if allowed[id] then return true end
        local info=C_Map.GetMapInfo(id)
        id=info and info.parentMapID
    end
    return false
end
local marketCache
function E.Market()
    if marketCache then return marketCache end
    local faction=UnitFactionGroup("player")
    if not cities[faction] then return end
    local regionID=GetCurrentRegion and GetCurrentRegion()
    local region=regionID==3 and "EU" or regionID==1 and "US" or nil
    local rules
    local gr=Enum and Enum.GameRule
    if gr and gr.PvPRuleset and gr.RPRuleset and C_GameRules and C_GameRules.IsGameRuleActive then
        local ok,pvp,rp,hc=pcall(function()
            return C_GameRules.IsGameRuleActive(gr.PvPRuleset),C_GameRules.IsGameRuleActive(gr.RPRuleset),
                gr.HardcoreRuleset and C_GameRules.IsGameRuleActive(gr.HardcoreRuleset)
        end)
        if ok and not hc then rules=rp and (pvp and "rppvp" or "rp") or (pvp and "pvp" or "normal") end
        if ok and hc then return end
    end
    if region and rules then
        marketCache=region.." / "..rules.." / "..faction:lower()
        return marketCache
    end
    local db=NativeUIPriceEconomyDB
    local known=ns.data and ns.data.market or db and db.lastMarket
    if type(known)=="string" then
        local r,rule,f=known:match("^(%u+) / (%a+) / (%a+)$")
        if f==faction:lower() and (r=="EU" or r=="US") and (not region or region==r)
            and (not rules or rules==rule) then
            marketCache=known
            return marketCache
        end
    end
end
function E.Online()
    local d=ns.data
    if d and d.version==1 and d.market==E.Market() then return d end
end
local function DB()
    local root=NativeUIPriceEconomyDB
    if not root then return end
    local market=E.Market()
    if not market then return end
    root.localScans=root.localScans or {}
    root.localScans[market]=root.localScans[market] or {hours={},days={}}
    return root.localScans[market]
end
function E.LocalSnapshot()
    local db=DB()
    return db and db.hours[#db.hours]
end
function E.Latest()
    local localData,online=E.LocalSnapshot(),E.Online()
    if localData and (not online or localData.at>=online.updated) then
        return localData.prices,localData.at,"AH scan"
    end
    if online then return online.current,online.updated,"Umbral Market" end
end
function E.HasPrices()
    local prices=E.Latest()
    return prices~=nil
end
function E.History(id,hourly,days)
    local now=time()
    local start=hourly and now-86400 or math.floor(now/86400)*86400-(days-1)*86400
    local finish=hourly and now or math.floor(now/86400)*86400+86400
    local points={}
    local function add(stamp,price)
        if not E.Number(stamp) or stamp<start or stamp>finish or (not hourly and stamp==finish) then return end
        price=E.Number(price) and price>0 and price or false
        if hourly then points[stamp]=price
        else
            local old=points[stamp]
            if price then points[stamp]=old and math.min(old,price) or price
            elseif old==nil then points[stamp]=false end
        end
    end
    local online=E.Online()
    if online then
        local stamps=hourly and online.hours or online.days
        local values=hourly and online.hourly[id] or (not hourly and online.daily[id])
        if values then
            local n=0
            for v in values:gmatch("[^,]+") do n=n+1;add(stamps[n],tonumber(v)) end
        end
    end
    local db=DB()
    if db then
        for _,sample in ipairs(hourly and db.hours or db.days) do
            add(sample.at,sample.prices[id])
        end
    end
    local result={}
    for stamp,price in pairs(points) do result[#result+1]={stamp,price} end
    table.sort(result,function(a,b)return a[1]<b[1] end)
    return result,start,finish
end
local function Notify()
    if ns.scanStatusChanged then ns.scanStatusChanged() end
end
local function Finish(reason)
    request=nil;job=nil;message=reason
    Notify()
end
function E.ScanState()
    if job then return false,"Scanning…",string.format("%d / %d auctions",job.index,job.total) end
    if request then return false,"Requesting…","Waiting for auction house" end
    if InCombatLockdown() then return false,"Scan AH","Unavailable in combat" end
    if not AH or not AH.ReplicateItems or not AH.GetReplicateItemInfo or not AH.GetNumReplicateItems then return false,"Scan AH","Full scan API unavailable" end
    if not AuctionHouseFrame or not AuctionHouseFrame:IsShown() then return false,"Scan AH","Open faction auction house" end
    if not AtFactionHouse() or not E.Market() then return false,"Scan AH","Faction capital / known market required" end
    local db=NativeUIPriceEconomyDB
    local remaining=math.max(0,(db and db.lastScanAttempt or 0)+cooldown-time())
    if remaining>0 then return false,string.format("Scan in %d:%02d",math.floor(remaining/60),remaining%60),message end
    return true,"Scan AH",message
end
function E.StartScan()
    local allowed=E.ScanState()
    if not allowed then return end
    local market=E.Market()
    request={market=market,at=time()}
    local token=request
    NativeUIPriceEconomyDB.lastScanAttempt=time()
    message=nil
    Notify()
    local ok,err=pcall(AH.ReplicateItems)
    if not ok then Finish("Scan request failed: "..tostring(err));return end
    C_Timer.After(45,function()
        if request==token then Finish("No scan response; server may be throttling") end
    end)
end
local function Commit(j)
    local db=DB()
    if not db or E.Market()~=j.market then Finish("Market changed; scan discarded");return end
    local at=j.at
    local hours={}
    for _,sample in ipairs(db.hours) do
        if sample.at>=at-86400 and sample.at<at then hours[#hours+1]=sample end
    end
    hours[#hours+1]={at=at,prices=j.prices}
    while #hours>97 do table.remove(hours,1) end
    db.hours=hours
    local day=math.floor(at/86400)*86400
    local days={}
    local current
    for _,sample in ipairs(db.days) do
        if sample.at>=day-89*86400 and sample.at<=day then
            days[#days+1]=sample
            if sample.at==day then current=sample end
        end
    end
    if not current then current={at=day,prices={}};days[#days+1]=current end
    for id,price in pairs(j.prices) do
        local old=current.prices[id]
        if not old or price<old then current.prices[id]=price end
    end
    db.days=days
    Finish(string.format("Scanned %d auctions / %d items",j.total,j.items))
    if ns.pricesChanged then ns.pricesChanged() end
end
local function Process(j)
    if job~=j then return end
    if InCombatLockdown() or not AuctionHouseFrame or not AuctionHouseFrame:IsShown()
        or E.Market()~=j.market or AH.GetNumReplicateItems()~=j.total then
        Finish("Scan interrupted; previous prices kept");return
    end
    local begin=debugprofilestop()
    for _=1,350 do
        if j.index>=j.total then
            if j.bad>0 or j.items==0 then Finish("Incomplete scan; previous prices kept")
            else Commit(j) end
            return
        end
        local _,_,count,_,_,_,_,_,_,buyout,_,_,_,_,_,_,id=AH.GetReplicateItemInfo(j.index)
        if E.Number(buyout) and buyout==0 then
            -- Bid-only listing, no usable buyout.
        elseif E.Number(count) and count>0 and E.Number(buyout) and buyout>0 and E.Number(id) and id>0 then
            local price=math.max(1,math.floor(buyout/count+0.5))
            local old=j.prices[id]
            if not old then j.items=j.items+1 end
            if not old or price<old then j.prices[id]=price end
        else j.bad=j.bad+1 end
        j.index=j.index+1
        if debugprofilestop()-begin>=3 then break end
    end
    C_Timer.After(0,function()
        local ok,err=pcall(Process,j)
        if not ok and job==j then Finish("Scan error: "..tostring(err)) end
    end)
end
local event=CreateFrame("Frame")
for _,name in ipairs({"REPLICATE_ITEM_LIST_UPDATE","AUCTION_HOUSE_SHOW","AUCTION_HOUSE_CLOSED","PLAYER_REGEN_DISABLED","PLAYER_REGEN_ENABLED"}) do
    event:RegisterEvent(name)
end
event:SetScript("OnEvent",function(self,name)
    if name=="REPLICATE_ITEM_LIST_UPDATE" and request then
        if not AtFactionHouse() or E.Market()~=request.market then Finish("Market changed; scan discarded");return end
        local count=AH.GetNumReplicateItems()
        if not E.Number(count) or count<=0 then Finish("Empty scan; previous prices kept");return end
        local j={market=request.market,at=time(),total=count,index=0,bad=0,items=0,prices={}}
        request=nil;job=j;Notify()
        local ok,err=pcall(Process,j)
        if not ok then Finish("Scan error: "..tostring(err)) end
    elseif name=="REPLICATE_ITEM_LIST_UPDATE" and job then
        Finish("Scan results replaced; previous prices kept")
    elseif (name=="AUCTION_HOUSE_CLOSED" or name=="PLAYER_REGEN_DISABLED") and (job or request) then
        Finish("Scan interrupted; previous prices kept")
    else Notify() end
end)
