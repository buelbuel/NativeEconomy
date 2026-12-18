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
-- capital maps are enabled.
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
    if marketCache~=nil then return marketCache or nil end
    marketCache=false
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
-- Only the newest scan and the open UTC day need mutable, direct lookups.
-- Older observations use small sparse blocks of ",offset:copper,..." so
-- reading one item never decodes the rest of the market.
local function ArchivePrice(sample,id,key,needle)
    if sample.prices then return sample.prices[id] end
    local block=sample.blocks[key]
    if not block then return end
    local _,pos=block:find(needle,1,true)
    if pos then return tonumber(block:sub(pos+1,block:find(",",pos+1,true)-1)) end
end

local prices,updated,source,online,scans
local charts,chartCount={},0
function E.ResolvePrices(market)
    local root=NativeUIPriceEconomyDB
    scans=market and root.localScans and root.localScans[market]
    online=ns.data and ns.data.version==1 and ns.data.market==market and ns.data or nil
    local latest=scans and scans.hours[#scans.hours]
    local previous=prices
    if latest and (not online or latest.at>=online.updated) then
        prices,updated,source=latest.prices,latest.at,"AH scan"
        -- The companion can only change on reload. Retain its encoded
        -- series, but release the superseded in-memory unit-price map.
        if online then online.current=nil end
    elseif online then
        prices,updated,source=online.current,online.updated,"Umbral Market"
    else
        prices,updated,source=nil,nil,nil
    end
    charts,chartCount={},0
    E.ClearQuotes()
    return previous~=prices
end
function E.Latest() return prices,updated,source end
function E.HasPrices() return prices~=nil end
function E.Price(id)
    if not prices or not E.Number(id) then return end
    local p=prices[id]
    if E.Number(p) and p>0 then return p end
end

local function Earlier(a,b) return a.at<b.at end
function E.History(id,hourly,days)
    local now=time()
    local day=math.floor(now/86400)*86400
    local start=hourly and now-86400 or day-(days-1)*86400
    local finish=hourly and now or day+86400
    local key=id*100+(hourly and 1 or days)
    local cached=charts[key]
    if cached and cached.day==day and (not hourly or start<=cached.first and start>=cached.start and now<cached.nextStamp) then
        return cached.points,start,finish
    end
    local values={}
    local nextStamp=math.huge
    if online then
        local stamps=hourly and online.hours or online.days
        local encoded=(hourly and online.hourly or online.daily)[id]
        if encoded then
            local i=0
            for value in encoded:gmatch("[^,]+") do
                i=i+1
                local stamp=stamps[i]
                if stamp>=start and stamp<=finish and (hourly or stamp<finish) then
                    local p=tonumber(value)
                    values[stamp]=p and p>0 and p or false
                elseif stamp>finish then nextStamp=math.min(nextStamp,stamp) end
            end
        end
    end
    if scans then
        local key,needle=math.floor(id/64),","..(id%64)..":"
        for _,sample in ipairs(hourly and scans.hours or scans.days) do
            local stamp=sample.at
            if stamp>=start and stamp<=finish and (hourly or stamp<finish) then
                local p=ArchivePrice(sample,id,key,needle)
                local old=values[stamp]
                if p and p>0 then values[stamp]=not hourly and old and math.min(old,p) or p
                elseif hourly or old==nil then values[stamp]=false end
            elseif stamp>finish then nextStamp=math.min(nextStamp,stamp) end
        end
    end
    local points={}
    for stamp,price in pairs(values) do
        points[#points+1]={at=hourly and stamp or stamp+43200,price=price}
    end
    table.sort(points,Earlier)
    if chartCount>=16 then charts,chartCount={},0 end
    if not charts[key] then chartCount=chartCount+1 end
    charts[key]={day=day,start=start,nextStamp=nextStamp,first=points[1] and points[1].at or finish,points=points}
    return points,start,finish
end
local function Notify()
    ns.scanStatusChanged()
end
local function Finish(reason)
    if request and request.timeout then request.timeout:Cancel() end
    request=nil;job=nil;message=reason
    Notify()
end
function E.ScanState()
    if job then return false,"Scanning…",string.format("%d / %d auctions",job.index,job.total),true end
    if request then return false,"Requesting…","Waiting for auction house" end
    if InCombatLockdown() then return false,"Scan AH","Unavailable in combat" end
    if not AH or not AH.ReplicateItems or not AH.GetReplicateItemInfo or not AH.GetNumReplicateItems then return false,"Scan AH","Full scan API unavailable" end
    if not AuctionHouseFrame or not AuctionHouseFrame:IsShown() then return false,"Scan AH","Open faction auction house" end
    if not AtFactionHouse() or not E.Market() then return false,"Scan AH","Faction capital / known market required" end
    local db=NativeUIPriceEconomyDB
    local remaining=math.max(0,(db and db.lastScanAttempt or 0)+cooldown-time())
    if remaining>0 then return false,string.format("Scan in %d:%02d",math.floor(remaining/60),remaining%60),message,true end
    return true,"Scan AH",message
end
function E.StartScan()
    local allowed=E.ScanState()
    if not allowed then return end
    request={market=E.Market()}
    local token=request
    NativeUIPriceEconomyDB.lastScanAttempt=time()
    message=nil
    Notify()
    local ok,err=pcall(AH.ReplicateItems)
    if not ok then Finish("Scan request failed: "..tostring(err));return end
    if request~=token then return end
    request.timeout=C_Timer.NewTimer(45,function()
        if request==token then Finish("No scan response; server may be throttling") end
    end)
end
-- Stage closed samples and today's lows without editing published data.
-- This also packs pre-existing raw history, only during a requested scan.
local function Prepare(j)
    local day=math.floor(j.at/86400)*86400
    j.hours,j.days,j.work={},{},{}
    local function Keep(list,sample)
        if sample.prices then
            local archived={at=sample.at,blocks={}}
            j.work[#j.work+1]={input=sample.prices,blocks=archived.blocks}
            sample=archived
        end
        list[#list+1]=sample
    end
    local lows={}
    if scans then
        for _,sample in ipairs(scans.hours) do
            if sample.at>=j.at-86400 and sample.at<j.at then Keep(j.hours,sample) end
        end
        for _,sample in ipairs(scans.days) do
            if sample.at==day then
                j.work[#j.work+1]={input=sample.prices,lows=lows}
            elseif sample.at>=day-89*86400 and sample.at<day then Keep(j.days,sample) end
        end
    end
    j.hours[#j.hours+1]={at=j.at,prices=j.prices}
    j.days[#j.days+1]={at=day,prices=lows}
    j.work[#j.work+1]={input=j.prices,lows=lows}
end

local function Store(work,id,p)
    if work.blocks then
        local key=math.floor(id/64)
        if work.blocks[key] then return end
        -- One reusable buffer avoids interning a growing prefix per item.
        local parts=work.parts or {","}
        work.parts=parts
        local n,base=1,key*64
        for offset=0,63 do
            local value=work.input[base+offset]
            if value then
                parts[n+1],parts[n+2],parts[n+3],parts[n+4]=offset,":",value,","
                n=n+4
            end
        end
        work.blocks[key]=table.concat(parts,"",1,n)
    else
        local old=work.lows[id]
        if not old or p<old then work.lows[id]=p end
    end
end

local function Commit(j)
    local root=NativeUIPriceEconomyDB
    root.localScans=root.localScans or {}
    local db=scans or {}
    db.hours,db.days=j.hours,j.days
    root.localScans[j.market]=db
    local changed=E.ResolvePrices(j.market)
    Finish(string.format("Scanned %d auctions / %d items",j.total,j.items))
    ns.pricesChanged(changed)
end

local RunBatch
local function Process(j)
    local deadline=debugprofilestop()+1.5
    if InCombatLockdown() or not AuctionHouseFrame or not AuctionHouseFrame:IsShown()
        or E.Market()~=j.market or AH.GetNumReplicateItems()~=j.total then
        Finish("Scan interrupted; previous prices kept");return
    end
    -- Limit both native calls and elapsed time. Packing and merging daily
    -- lows share the same deadline, including on the last auction batch.
    for _=1,350 do
        if j.index>=j.total then break end
        local _,_,count,_,_,_,_,_,_,buyout,_,_,_,_,_,_,id=AH.GetReplicateItemInfo(j.index)
        if E.Number(buyout) and buyout==0 then
            -- Bid-only listing.
        elseif E.Number(count) and count>0 and E.Number(buyout) and buyout>0 and E.Number(id) and id>0 then
            local price=math.max(1,math.floor(buyout/count+0.5))
            local old=j.prices[id]
            if not old then j.items=j.items+1 end
            if not old or price<old then j.prices[id]=price end
        else
            Finish("Incomplete scan; previous prices kept");return
        end
        j.index=j.index+1
        if debugprofilestop()>=deadline then break end
    end
    if j.index==j.total and debugprofilestop()<deadline then
        if j.items==0 then Finish("Incomplete scan; previous prices kept");return end
        if not j.work then Prepare(j) end
        while debugprofilestop()<deadline do
            local work=j.work[#j.work]
            if not work then Commit(j);return end
            for _=1,32 do
                local id,p=next(work.input,work.key)
                if not id then j.work[#j.work]=nil;break end
                Store(work,id,p)
                work.key=id
            end
        end
    end
    C_Timer.After(0,RunBatch)
end
RunBatch=function()
    if not job then return end
    local ok,err=pcall(Process,job)
    if not ok then
        if job then Finish("Scan error: "..tostring(err)) else geterrorhandler()(err) end
    end
end
function ns.scanEvent(name)
    if name=="REPLICATE_ITEM_LIST_UPDATE" and request then
        if not AtFactionHouse() or E.Market()~=request.market then Finish("Market changed; scan discarded");return end
        local count=AH.GetNumReplicateItems()
        if not E.Number(count) or count<=0 then Finish("Empty scan; previous prices kept");return end
        if request.timeout then request.timeout:Cancel() end
        job={market=request.market,at=time(),total=count,index=0,items=0,prices={}}
        request=nil
        Notify()
        RunBatch()
    elseif name=="REPLICATE_ITEM_LIST_UPDATE" then
        if job then Finish("Scan results replaced; previous prices kept") end
    elseif (name=="AUCTION_HOUSE_CLOSED" or name=="PLAYER_REGEN_DISABLED") and (job or request) then
        Finish("Scan interrupted; previous prices kept")
    elseif name=="AUCTION_HOUSE_SHOW" then
        -- Wait for the native window's visibility to settle.
        C_Timer.After(0,Notify)
    else Notify() end
end
