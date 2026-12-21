local _,ns=...
local E=ns.economy
E.cities={
    Horde={[85]=true,[88]=true,[90]=true,[1454]=true,[1456]=true,[1458]=true},
    Alliance={[84]=true,[87]=true,[89]=true,[1453]=true,[1455]=true,[1457]=true}
}
local marketCache
function E.Market()
    if marketCache~=nil then return marketCache or nil end
    marketCache=false
    local faction=UnitFactionGroup("player")
    if (issecretvalue and issecretvalue(faction)) or not E.cities[faction] then return end
    local regionID=GetCurrentRegion and GetCurrentRegion()
    if E.Number(regionID) and regionID~=1 and regionID~=3 then return end
    local region=E.Number(regionID) and (regionID==3 and "EU" or regionID==1 and "US") or nil
    local rules
    local gr=Enum and Enum.GameRule
    if gr and gr.PvPRuleset and gr.RPRuleset and C_GameRules and C_GameRules.IsGameRuleActive then
        local ok,pvp,rp,hc=pcall(function()
            return C_GameRules.IsGameRuleActive(gr.PvPRuleset),C_GameRules.IsGameRuleActive(gr.RPRuleset),
                gr.HardcoreRuleset and C_GameRules.IsGameRuleActive(gr.HardcoreRuleset)
        end)
        if ok and (hasanysecretvalues(pvp,rp,hc) or type(pvp)~="boolean" or type(rp)~="boolean") then return end
        if ok and not hc then rules=rp and (pvp and "rppvp" or "rp") or (pvp and "pvp" or "normal") end
        if ok and hc then return end
    end
    if region and rules then
        marketCache=region.." / "..rules.." / "..faction:lower()
        return marketCache
    end
    -- Only a recognized realm can supply missing client information.
    local realm=(GetRealmName() or ""):lower()
    local r,rule=realm:match("^forever%s+(%a+)%s+(%a+)$")
    if (r=="eu" or r=="us") and (rule=="normal" or rule=="pvp" or rule=="rp" or rule=="rppvp")
        and (not region or region==r:upper()) and (not rules or rules==rule) then
        marketCache=r:upper().." / "..rule.." / "..faction:lower()
        return marketCache
    end
end
-- Only the newest scan and the open UTC day need mutable, direct lookups.
-- Older observations use small sparse blocks of ",offset:copper,..." so
-- reading one item never decodes the rest of the market.
local function ArchivePrice(sample,id,key,needle)
    local p
    if sample.prices then
        p=sample.prices[id]
    else
        local block=sample.blocks[key]
        if type(block)~="string" then return end
        local _,pos=block:find(needle,1,true)
        local stop=pos and block:find(",",pos+1,true)
        if stop then p=tonumber(block:sub(pos+1,stop-1)) end
    end
    if type(p)=="number" and p>0 and p<math.huge then return p end
end

-- Check the small timestamp axes once per snapshot. Price rows stay lazy.
local function Axis(t,limit,now,daily)
    if not E.Table(t) or #t==0 or #t>limit then return end
    local prev=0
    for i=1,#t do
        local stamp=t[i]
        if not E.Number(stamp) or stamp<=prev or stamp>now or stamp%(daily and 86400 or 1)~=0 then return end
        prev=stamp
    end
    return prev
end
local function LocalSeries(t)
    if not E.Table(t) then return false end
    local prev=0
    for i=1,#t do
        local v=t[i]
        if not E.Table(v) or not E.Number(v.at) or v.at<=prev
            or not (E.Table(v.prices) or (i<#t and v.prices==nil and E.Table(v.blocks))) then return false end
        prev=v.at
    end
    return true
end

local prices,updated,source,online,scans,searches
local searchCount=0
local lifetime=3600
local expiryTimer,deadline
local function Fresh(at,now)
    return E.Number(at) and at>0 and at<=now and now-at<lifetime
end
local Expire
local function Schedule(at,now)
    local due=at+lifetime
    if deadline and deadline<=due then return end
    if expiryTimer then expiryTimer:Cancel() end
    deadline=due
    expiryTimer=C_Timer.NewTimer(due-now,Expire)
end
function E.LocalScans() return scans end
function E.OnlineItems() return online and online.daily end
local charts,chartCount={},0
function E.ResolvePrices(market)
    if expiryTimer then expiryTimer:Cancel();expiryTimer,deadline=nil,nil end
    local root=NativeEconomyCharacterDB
    local now=time()
    local saved=market and E.Table(root.localScans) and root.localScans[market]
    scans=E.Table(saved) and LocalSeries(saved.hours) and LocalSeries(saved.days) and saved or nil
    local data=ns.data
    online=market and E.Table(data) and data.version==1 and data.market==market
        and E.Table(data.daily) and E.Table(data.hourly) and E.Number(data.updated)
        and Axis(data.days,90,now,true) and Axis(data.hours,25,now)==data.updated and data or nil
    local latest=scans and scans.hours[#scans.hours]
    if latest and not Fresh(latest.at,now) then latest=nil end
    -- Keep just one observation per item, separate from complete scans.
    -- A new scan may finish processing after a more recent search.
    searches=scans and E.Table(scans.searches) and scans.searches or nil
    searchCount=0
    local removed,earliest
    if searches then
        for id,q in pairs(searches) do
            if not E.Number(id) or id==0 or not E.Table(q) or not E.Number(q.price) or q.price==0
                or not Fresh(q.at,now) or latest and q.at<latest.at then
                searches[id]=nil
                removed=true
            else
                searchCount=searchCount+1
                if not earliest or q.at<earliest then earliest=q.at end
            end
        end
    end
    local previous=prices
    local stamp=online and online.updated
    if online and Fresh(stamp,now)
        and E.Table(online.current) and next(online.current) and (not latest or stamp>latest.at) then
        prices,updated,source=online.current,stamp,"Umbral Market"
    else
        -- Data.lua can only change on reload. Keep its encoded history.
        if online then online.current=nil end
        if latest then
            prices,updated,source=latest.prices,latest.at,"AH scan"
        else
            prices,updated,source=nil,nil,nil
        end
    end
    charts,chartCount={},0
    E.ClearQuotes()
    if updated then Schedule(updated,now) end
    if earliest then Schedule(earliest,now) end
    return previous~=prices or removed==true
end
local function Lookup(id)
    local q=id and searches and searches[id]
    if q and (not updated or q.at>=updated) then return q.price,q.at,"AH search" end
    local p=prices and prices[id]
    if type(p)~="number" or p<=0 or p>=math.huge then p=nil end
    return p,updated,source
end

Expire=function()
    local now=time()
    if updated and not Fresh(updated,now) then
        ns.pricesChanged(E.ResolvePrices(E.Market()))
        return
    end
    -- Expiring searches leave complete snapshots and chart caches intact.
    if expiryTimer then expiryTimer:Cancel() end
    expiryTimer,deadline=nil,nil
    local earliest
    if searches then
        for id,q in pairs(searches) do
            if not Fresh(q.at,now) then
                local old=Lookup(id)
                searches[id]=nil
                searchCount=searchCount-1
                ns.itemPriceChanged(id,old,Lookup(id),not prices and searchCount==0)
            elseif not earliest or q.at<earliest then earliest=q.at end
        end
    end
    if updated then Schedule(updated,now) end
    if earliest then Schedule(earliest,now) end
end
function E.Latest()
    -- A stalled frame can delay expiry, even with only per-item searches.
    if deadline and time()>=deadline then Expire() end
    return prices,updated,source
end
function E.HasPrices()
    return E.Latest()~=nil or searchCount>0
end

function E.PriceInfo(id)
    E.Latest()
    return Lookup(id)
end

local secret=issecretvalue
function E.Price(id)
    if (secret and secret(id)) or type(id)~="number" or id<=0 then return end
    return (E.PriceInfo(id))
end

function E.SearchPrice(id,price,at)
    local now=time()
    E.Latest()
    if not Fresh(at,now) or (updated and at<updated) or not E.Number(price) or price==0 then return end
    if not searches then
        local root=NativeEconomyCharacterDB
        if not E.Table(root.localScans) then root.localScans={} end
        scans=scans or {hours={},days={}}
        root.localScans[E.Market()]=scans
        searches={}
        scans.searches=searches
    end
    local q=searches[id]
    if q and (q.at>at or q.at==at and q.price==price) then return end
    Schedule(at,now)
    local old=Lookup(id)
    local first=not prices and searchCount==0
    if not q then searchCount=searchCount+1 end
    q=q or {}
    q.price,q.at=price,at
    searches[id]=q
    ns.itemPriceChanged(id,old,price,first)
end

-- Both writers store timestamps in ascending order. Merge once, retaining
-- explicit gaps and the lower daily observation on an equal timestamp.
local empty={}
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

    local samples=scans and (hourly and scans.hours or scans.days) or empty
    local encoded=online and (hourly and online.hourly or online.daily)[id]
    if type(encoded)~="string" or encoded:find(",,",1,true) or encoded:sub(1,1)=="," then encoded=nil end
    local stamps=encoded and (hourly and online.hours or online.days) or empty
    local read=encoded and encoded:gmatch("[^,]+")
    local block,needle=math.floor(id/64),","..(id%64)..":"
    local i,j=1,1
    while samples[i] and samples[i].at<start do i=i+1 end
    while stamps[j] and stamps[j]<start do read(); j=j+1 end
    local points={}
    local offset=hourly and 0 or 43200
    local last=hourly and finish or finish-1
    local nextStamp=math.huge
    while samples[i] or stamps[j] do
        local sample=samples[i]
        local a=sample and sample.at or math.huge
        local b=stamps[j] or math.huge
        local stamp=a<b and a or b
        if stamp>last then nextStamp=stamp;break end
        local price
        if stamp==b then
            local raw=read()
            price=tonumber(raw)
            if not price or price<=0 or price>=math.huge then price=nil end
            j=j+1
        end
        if stamp==a then
            local p=ArchivePrice(sample,id,block,needle)
            if hourly or not price or (p and p>0 and p<price) then price=p end
            i=i+1
        end
        points[#points+1]={at=stamp+offset,price=price and price>0 and price or false}
    end
    if chartCount>=16 then charts,chartCount={},0 end
    if not charts[key] then chartCount=chartCount+1 end
    charts[key]={day=day,start=start,nextStamp=nextStamp,first=points[1] and points[1].at or finish,points=points}
    return points,start,finish
end
