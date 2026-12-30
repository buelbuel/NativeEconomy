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
    local p,offset
    if sample.prices then
        p=sample.prices[id]
        offset=sample.offsets and sample.offsets[id]
    else
        local block=sample.blocks[key]
        if type(block)~="string" then return end
        local _,pos=block:find(needle,1,true)
        local stop=pos and block:find(",",pos+1,true)
        if stop then
            local raw=block:sub(pos+1,stop-1)
            local amount,seconds=raw:match("^(%d+):(%d+)$")
            p,offset=tonumber(amount or raw),tonumber(seconds)
        end
    end
    if type(p)=="number" and p>0 and p<math.huge then return p,offset end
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
local importStatus="Not loaded"
function E.ImportStatus() return importStatus end
local searchCount=0
-- Keep the provider boundaries aligned with tools/companion/sync_control.go.
local lifetime,providerFresh,providerLifetime=60*60,90*60,180*60
E.localLifetime=lifetime
local scan,provider
local expiryTimer,deadline,delayed
local function Fresh(at,now,ttl)
    return E.Number(at) and at>0 and at<=now and now-at<(ttl or lifetime)
end
local Expire
local function Schedule(at,now,ttl)
    local due=at+(ttl or lifetime)
    if deadline and deadline<=due then return end
    if expiryTimer then expiryTimer:Cancel() end
    deadline=due
    expiryTimer=C_Timer.NewTimer(due-now,Expire)
end
local function ScheduleQuote(now)
    if scan then Schedule(scan.at,now) end
    if provider then Schedule(provider.updated,now,delayed and providerLifetime or providerFresh) end
end
function E.ScheduleDepth(at) Schedule(at,time()) end
function E.LocalScans() return scans end
function E.OnlineItems() return online and online.daily end
local charts,chartCount={},0
-- One predecessor per item and resolution, independent of gaps in scans.
function E.KeepEdge(db,hourly,id,at,price,source,daily)
    local key=hourly and "hourEdge" or "dayEdge"
    local edges=db[key] or {}
    db[key]=edges
    if not edges[id] or at>=edges[id].at then
        edges[id]={at=at,price=price,source=source,daily=daily}
    end
end
local function PruneSearch(db,axis,first,span)
    for bucket,items in pairs(axis or {}) do
        if bucket<first then
            for id,v in pairs(items) do
                E.KeepEdge(db,span==900,id,bucket*span+v%span,math.floor(v/span),"AH search")
            end
            axis[bucket]=nil
        end
    end
end
function E.ResolvePrices(market)
    if expiryTimer then expiryTimer:Cancel();expiryTimer,deadline=nil,nil end
    local root=NativeEconomyCharacterDB
    local now=time()
    local saved=market and E.Table(root.localScans) and root.localScans[market]
    scans=E.Table(saved) and LocalSeries(saved.hours) and LocalSeries(saved.days) and saved or nil
    if scans then
        local first=math.floor(now/86400)-89
        for id,p in pairs(scans.prior or {}) do
            if p.at<now-86400 then scans.prior[id]=nil end
        end
        PruneSearch(scans,scans.daily,first,86400)
        PruneSearch(scans,scans.detail,math.floor((now-86400)/900),900)
    end
    E.LoadDepth(scans,now)
    if scans and scans.depthAt then Schedule(scans.depthAt,now) end
    local depth=E.ExpireDepth(now)
    if depth then Schedule(depth,now) end
    local data=ns.data
    online=nil
    if not E.Table(data) then importStatus="No companion export loaded"
    elseif data.version~=1 then importStatus="Unsupported or empty companion export"
    elseif not market or data.market~=market then
        importStatus="Market mismatch: "..tostring(data.market).." / "..tostring(market)
    else
        online={}
        local function Accept(axis,field,limit,daily)
            if not Axis(data[axis],limit,now,daily) then return "invalid timestamps" end
            if not E.Table(data[field]) then return "missing prices" end
            online[axis],online[field]=data[axis],data[field]
            return #data[axis].." timestamps"
        end
        local daily=Accept("days","daily",90,true)
        local hourly=Accept("hours","hourly",25,false)
        local current="missing or invalid"
        if E.Number(data.updated) and data.updated>0 and data.updated<=now and E.Table(data.current) and next(data.current) then
            online.current,online.updated=data.current,data.updated
            current=Fresh(data.updated,now,providerFresh) and "fresh" or Fresh(data.updated,now,providerLifetime) and "delayed estimate" or "expired"
        end
        importStatus=market.." · Daily "..daily.." · Intraday "..hourly.." · Quote "..current
    end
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
                or not Fresh(q.at,now) then
                searches[id]=nil
                removed=true
            else
                searchCount=searchCount+1
                if not earliest or q.at<earliest then earliest=q.at end
            end
        end
    end
    local previousScan,previousProvider,wasDelayed=scan,provider,delayed
    scan=latest
    provider=online and Fresh(online.updated,now,providerLifetime) and online or nil
    delayed=provider and not Fresh(provider.updated,now,providerFresh) or false
    prices,updated,source=nil,nil,nil
    if scan then prices,updated,source=scan.prices,scan.at,"AH scan" end
    if provider and (not updated or provider.updated>updated) then
        prices,updated,source=provider.current,provider.updated,"Umbral Market"
    end
    charts,chartCount={},0
    E.ClearQuotes()
    ScheduleQuote(now)
    if earliest then Schedule(earliest,now) end
    return previousScan~=scan or previousProvider~=provider or wasDelayed~=delayed or removed==true
end

-- Compare only sources that actually have this item. Local observations win ties.
local function Lookup(id)
    if not id then return nil,updated,source,source=="Umbral Market" and delayed end
    local p,at,origin
    if provider then
        local v=provider.current[id]
        if E.Number(v) and v>0 and v%1==0 then p,at,origin=v,provider.updated,"Umbral Market" end
    end
    if scan and (not at or scan.at>=at) then
        local v=scan.prices[id]
        if E.Number(v) and v>0 and v%1==0 then p,at,origin=v,scan.at,"AH scan" end
    end
    local q=searches and searches[id]
    if q and (not at or q.at>=at) then return q.price,q.at,"AH search",false end
    return p,at,origin,origin=="Umbral Market" and delayed
end

Expire=function()
    local now=time()
    if scan and not Fresh(scan.at,now)
        or provider and not Fresh(provider.updated,now,delayed and providerLifetime or providerFresh)
        or scans and scans.depthAt and not Fresh(scans.depthAt,now) then
        E.ResolvePrices(E.Market())
        ns.pricesChanged(true)
        return
    end
    -- Expiring searches leave complete snapshots and chart caches intact.
    if expiryTimer then expiryTimer:Cancel() end
    expiryTimer,deadline=nil,nil
    local earliest=E.ExpireDepth(now)
    if scans and scans.depthAt then Schedule(scans.depthAt,now) end
    if searches then
        for id,q in pairs(searches) do
            if not Fresh(q.at,now) then
                local old=Lookup(id)
                searches[id]=nil
                searchCount=searchCount-1
                local new=Lookup(id)
                ns.itemPriceChanged(id,old,new,not prices and searchCount==0)
            elseif not earliest or q.at<earliest then earliest=q.at end
        end
    end
    ScheduleQuote(now)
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
function E.DelayedSnapshot()
    E.Latest()
    return delayed and provider.updated
end

function E.DelayedPrice(id)
    E.Latest()
    if not id then return delayed end
    local _,_,_,estimate=Lookup(id)
    return estimate
end

function E.PriceIssue(id)
    local last=scans and scans.hours[#scans.hours]
    if online and online.current and (not id or online.current[id]) and not provider
        or last and (not id or last.prices[id]) and not scan then
        return "Expired price · history only"
    end
    if id and scans and scans.detail then
        for _,items in pairs(scans.detail) do
            if items[id] then return "Expired search · history only" end
        end
    end
    return id and "No usable listing" or "No market prices loaded"
end
function E.DisplayPrice(id)
    local price=E.Price(id)
    return (price and E.DelayedPrice(id) and "~" or "")..E.Money(price)
end

function E.SearchPrice(id,price,at)
    local now=time()
    E.Latest()
    if not Fresh(at,now) or not E.Number(price) or price==0 then return end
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
    -- Retain one closing quote per quarter hour and the actual daily low.
    -- The bucket key supplies the coarse timestamp, the remainder is seconds.
    local function Save(field,span,low)
        local axis=scans[field] or {}
        scans[field]=axis
        local bucket=math.floor(at/span)
        if not axis[bucket] then
            local first=low and bucket-89 or bucket-96
            PruneSearch(scans,axis,first,span)
        end
        local values=axis[bucket] or {}
        axis[bucket]=values
        if not low or not values[id] or price<math.floor(values[id]/span) then
            values[id]=price*span+at%span
        end
    end
    -- Retain the preceding change inside the open bucket. Repeated
    -- refreshes of an unchanged price advance only the closing timestamp.
    if scans.prior and scans.prior[id] and now-scans.prior[id].at>=86400 then scans.prior[id]=nil end
    if q and q.price~=price and q.at<at and math.floor(q.at/900)==math.floor(at/900) then
        local prior=scans.prior or {}
        scans.prior=prior
        prior[id]={at=q.at,price=q.price}
    end
    Save("detail",900)
    Save("daily",86400,true)
    for _,days in ipairs(E.periods) do
        local key=id*100+days
        if charts[key] then charts[key]=nil;chartCount=chartCount-1 end
    end
    Schedule(at,now)
    local old=Lookup(id)
    local first=not prices and searchCount==0
    if not q then searchCount=searchCount+1 end
    q=q or {}
    q.price,q.at=price,at
    searches[id]=q
    ns.itemPriceChanged(id,old,Lookup(id),first)
end

-- Resolve ties in order of precision. Daily aggregates without a time
-- are explicitly labelled as UTC days. Never turn a bucket into a sale.
function E.History(id,hourly,days,uncached)
    local now=time()
    local day=math.floor(now/86400)*86400
    local start=hourly and now-86400 or day-(days-1)*86400
    local finish=hourly and now or day+86400
    local key=id*100+days
    local cached=charts[key]
    if cached and cached.day==day and (not hourly or start<=cached.first and start>=cached.start) then
        return cached.points,start,finish
    end
    local points,byTime={},{}
    local coverage={localData={},provider={},history={}}
    points.coverage=coverage
    local function Add(at,price,source,daily,history)
        if not at or at>now or not E.Number(price) or price<=0 then return end
        if at<start then
            if not points.edge or at>=points.edge.at then
                points.edge={at=at,price=price,source=source,daily=daily}
            end
            return
        end
        local stats=source=="Umbral Market" and coverage.provider or coverage.localData
        if not stats[at] then
            stats[at]=true
            stats.n=(stats.n or 0)+1
            stats.first=math.min(stats.first or at,at)
            stats.last=math.max(stats.last or at,at)
        end
        if history then
            local h=coverage.history
            h.n=(h.n or 0)+1
            h.first,h.last=h.first or at,at
        end
        local point=byTime[at]
        if not point then
            point={at=at}
            points[#points+1]=point
            byTime[at]=point
        end
        point.price,point.source,point.daily=price,source,daily
    end
    local rows=online and online[hourly and "hourly" or "daily"]
    local encoded=rows and rows[id]
    if type(encoded)=="string" then
        local stamps=online[hourly and "hours" or "days"]
        local _,commas=encoded:gsub(",","")
        if commas==#stamps-1 and not encoded:find("[^0-9,]") then
            local read=(encoded..","):gmatch("(%d*),")
            for _,at in ipairs(stamps) do Add(at,tonumber(read()),"Umbral Market",not hourly,true) end
        else coverage.invalid=true end
    end
    if scans then
        local block,needle=math.floor(id/64),","..(id%64)..":"
        for _,sample in ipairs(hourly and scans.hours or scans.days) do
            local price,offset=ArchivePrice(sample,id,block,needle)
            Add(sample.at+(offset or 0),price,"AH scan",not hourly and not offset)
        end
        local edges=scans[hourly and "hourEdge" or "dayEdge"]
        local edge=edges and edges[id]
        if edge then Add(edge.at,edge.price,edge.source,edge.daily) end
        local prior=hourly and scans.prior and scans.prior[id]
        if prior then Add(prior.at,prior.price,"AH search") end
        local span=hourly and 900 or 86400
        local axis=scans[hourly and "detail" or "daily"]
        if axis then
            for bucket in pairs(axis) do
                local v=axis[bucket] and axis[bucket][id]
                if v then Add(bucket*span+v%span,math.floor(v/span),"AH search") end
            end
        end
        -- Keep the most recent actual observation alongside daily lows,
        -- even when the quote has since expired.
        if not hourly then
            local last
            for bucket=math.floor(now/900),math.floor((now-86400)/900),-1 do
                local v=scans.detail and scans.detail[bucket] and scans.detail[bucket][id]
                if v then last=bucket*900+v%900;Add(last,math.floor(v/900),"AH search");break end
            end
            local scan=scans.hours[#scans.hours]
            if scan and scan.prices[id] and (not last or scan.at>last) then Add(scan.at,scan.prices[id],"AH scan") end
        end
    end
    -- A validated observation remains historical evidence after expiry.
    if online and online.current then
        Add(online.updated,online.current[id],"Umbral Market")
    end
    local value,stamp,origin=Lookup(id)
    if value and origin~="Umbral Market" then Add(stamp,value,origin) end
    table.sort(points,function(a,b) return a.at<b.at end)
    if not uncached then
        if chartCount>=16 then charts,chartCount={},0 end
        if not charts[key] then chartCount=chartCount+1 end
        charts[key]={day=day,start=start,first=points[1] and points[1].at or finish,points=points}
    end
    return points,start,finish
end


function E.HistoryStatus(id)
    local function Describe(stats)
        if not stats.n then return "0" end
        return ("%d (%s–%s)"):format(stats.n,date("!%d %b",stats.first),date("!%d %b",stats.last))
    end
    for _,days in ipairs({90,1}) do
        local points=E.History(id,days==1,days)
        local c=points.coverage
        print(("NativeEconomy | #%d %s · Local %s · Umbral history %s%s · %d chart times UTC"):format(
            id,E.PeriodLabel(days),Describe(c.localData),Describe(c.history),c.invalid and " (invalid row)" or "",#points))
    end
end
