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
local lifetime,providerFresh=3600,5400
E.localLifetime=lifetime
local scan,available,archiveThrough
local references={}
local expiryTimer,deadline
local function Valid(at,price,now)
    return E.Number(at) and at>0 and at<=now and at%1==0
        and E.Number(price) and price>0 and price%1==0
end
local function Fresh(at,now,origin)
    return now-at<(origin=="Umbral Market" and providerFresh or lifetime)
end
local Expire
local function Schedule(at,now,ttl)
    local due=at+(ttl or lifetime)
    if due<=now or deadline and deadline<=due then return end
    if expiryTimer then expiryTimer:Cancel() end
    deadline=due
    expiryTimer=C_Timer.NewTimer(due-now,Expire)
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
    archiveThrough=0
    local saved=market and E.Table(root.localScans) and root.localScans[market]
    scans=E.Table(saved) and LocalSeries(saved.hours) and LocalSeries(saved.days) and saved or nil
    if scans then
        local today=math.floor(now/86400)
        for id,p in pairs(scans.prior or {}) do
            if p.at<now-86400 then scans.prior[id]=nil end
        end
        PruneSearch(scans,scans.daily,today-89,86400)
        PruneSearch(scans,scans.detail,math.floor((now-86400)/900),900)
        -- Older saves may have a closing search but no direct quote.
        for bucket in pairs(scans.detail or {}) do
            archiveThrough=math.max(archiveThrough,bucket*900+899)
        end
        for bucket in pairs(scans.daily or {}) do
            if bucket<today then archiveThrough=math.max(archiveThrough,bucket*86400+86399) end
        end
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
            archiveThrough=math.max(archiveThrough,data[axis][#data[axis]])
            return #data[axis].." timestamps"
        end
        local daily=Accept("days","daily",90,true)
        local hourly=Accept("hours","hourly",25,false)
        local current="missing or invalid"
        if E.Number(data.updated) and data.updated>0 and data.updated<=now and E.Table(data.current) and next(data.current) then
            online.current,online.updated=data.current,data.updated
            current=Fresh(data.updated,now,"Umbral Market") and "fresh" or "last known"
        end
        importStatus=market.." · Daily "..daily.." · Intraday "..hourly.." · Quote "..current
    end
    scan=scans and scans.hours[#scans.hours]
    if scan and scan.at>now then scan=nil end
    prices,updated,source=nil,nil,nil
    if scan then
        prices,updated,source=scan.prices,scan.at,"AH scan"
        Schedule(scan.at,now)
    end
    if online and online.updated then
        Schedule(online.updated,now,providerFresh)
        if not updated or online.updated>updated then
            prices,updated,source=online.current,online.updated,"Umbral Market"
        end
    end
    archiveThrough=math.min(now,math.max(archiveThrough,updated or 0))
    available=prices and next(prices)~=nil
        or online and (next(online.hourly or {}) or next(online.daily or {}))
        or scans and (#scans.days>0 or #scans.hours>1 or next(scans.hourEdge or {})
            or next(scans.dayEdge or {}) or next(scans.detail or {}) or next(scans.daily or {}))
    searches=scans and E.Table(scans.searches) and scans.searches or nil
    for id,q in pairs(searches or {}) do
        if E.Number(id) and id>0 and E.Table(q) and Valid(q.at,q.price,now) then
            available=true
            Schedule(q.at,now)
        end
    end
    charts,chartCount,references={},0,{}
    E.ClearQuotes()
    return true
end

-- Age changes labels, never the observed amount. Only depth is discarded.
Expire=function()
    local now=time()
    local due=deadline
    if expiryTimer then expiryTimer:Cancel() end
    expiryTimer,deadline=nil,nil
    if scan and scan.at+lifetime>=due and scan.at+lifetime<=now
        or online and online.updated and online.updated+providerFresh>=due and online.updated+providerFresh<=now
        or scans and scans.depthAt and scans.depthAt+lifetime<=now then
        E.ResolvePrices(E.Market())
        ns.pricesChanged(true)
        return
    end
    local depth=E.ExpireDepth(now)
    if depth then Schedule(depth,now) end
    if scans and scans.depthAt then Schedule(scans.depthAt,now) end
    if scan then Schedule(scan.at,now) end
    if online and online.updated then Schedule(online.updated,now,providerFresh) end
    for id,q in pairs(searches or {}) do
        if E.Table(q) and Valid(q.at,q.price,now) then
            if q.at+lifetime>=due and q.at+lifetime<=now then ns.itemPriceChanged(id) end
            Schedule(q.at,now)
        end
    end
end
function E.Latest()
    if deadline and time()>=deadline then Expire() end
    return prices,updated,source
end
function E.HasPrices()
    E.Latest()
    return not not available
end

-- Decode an item's archives once per lookup, using the same timestamps
-- and validation for historical estimates and chart observations.
local function Archive(id,hourly,Add,coverage)
    local rows=online and online[hourly and "hourly" or "daily"]
    local encoded=rows and rows[id]
    if type(encoded)=="string" then
        local stamps=online[hourly and "hours" or "days"]
        local _,commas=encoded:gsub(",","")
        if commas==#stamps-1 and not encoded:find("[^0-9,]") then
            local read=(encoded..","):gmatch("(%d*),")
            for _,at in ipairs(stamps) do Add(at,tonumber(read()),"Umbral Market",not hourly,true) end
        elseif coverage then coverage.invalid=true end
    end
    if scans then
        local block,needle=math.floor(id/64),","..(id%64)..":"
        for _,sample in ipairs(hourly and scans.hours or scans.days) do
            local price,offset=ArchivePrice(sample,id,block,needle)
            Add(sample.at+(offset or 0),price,"AH scan",not hourly and not offset)
        end
        local edges=scans[hourly and "hourEdge" or "dayEdge"]
        local edge=edges and edges[id]
        if edge then Add(edge.at,edge.price,edge.source or "Local AH",edge.daily) end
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
    end
end

-- Prefer timed observations to day aggregates, then local data on ties.
local function Better(at,origin,daily,prev)
    if not prev or at~=prev.at then return not prev or at>prev.at end
    if (daily or false)~=(prev.daily or false) then return not daily end
    return origin~="Umbral Market" or prev.source=="Umbral Market"
end

local function Lookup(id,now)
    local cached=references[id]
    if cached~=nil then return cached or nil end
    local best
    local function Consider(at,p,origin,daily)
        if Valid(at,p,now) and Better(at,origin,daily,best) then
            best=best or {}
            best.price,best.at,best.source,best.daily=p,at,origin,daily
        end
    end
    if online and online.current then Consider(online.updated,online.current[id],"Umbral Market") end
    if scan then Consider(scan.at,scan.prices[id],"AH scan") end
    local q=searches and searches[id]
    if E.Table(q) then Consider(q.at,q.price,"AH search") end
    -- Avoid decoding history if the newest snapshot priced this item.
    local direct=best and best.at
    local hourEdge=scans and scans.hourEdge and scans.hourEdge[id]
    local dayEdge=scans and scans.dayEdge and scans.dayEdge[id]
    if not direct or direct<archiveThrough
        or hourEdge and hourEdge.at>=direct or dayEdge and dayEdge.at>=direct then
        Archive(id,false,Consider)
        Archive(id,true,Consider)
    end
    if best then
        best.historical=best.daily or best.at~=direct or updated and best.at<updated
    end
    references[id]=best or false
    return best
end

function E.PriceInfo(id)
    E.Latest()
    local now=time()
    if issecretvalue(id) then return end
    if not id then return nil,updated,source,updated and not Fresh(updated,now,source) end
    if not E.Number(id) or id<=0 then return end
    local q=Lookup(id,now)
    if q then
        return q.price,q.at,q.source,q.historical or not Fresh(q.at,now,q.source),q.daily
    end
end
function E.Price(id)
    if not E.Number(id) or id<=0 then return end
    return (E.PriceInfo(id))
end
function E.PriceIssue(id)
    if id then
        if E.Price(id) then return end
        return "No recorded price"
    end
    return E.HasPrices() and "Item prices · partial coverage" or "No market prices loaded"
end
function E.DisplayPrice(id)
    local price,_,_,estimate=E.PriceInfo(id)
    return (estimate and "~" or "")..E.Money(price)
end

function E.SearchPrice(id,price,at)
    local now=time()
    E.Latest()
    if not E.Market() or not Valid(at,price,now) or not Fresh(at,now) then return end
    if not searches then
        local root=NativeEconomyCharacterDB
        if not E.Table(root.localScans) then root.localScans={} end
        scans=scans or {hours={},days={}}
        root.localScans[E.Market()]=scans
        searches={}
        scans.searches=searches
    end
    local q=searches[id]
    if not E.Table(q) or not Valid(q.at,q.price,now) then q=nil end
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
    local first=not available
    available=true
    searches[id]={price=price,at=at}
    references[id]=nil
    ns.itemPriceChanged(id,first)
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
        if not Valid(at,price,now) then return end
        if at<start then
            if Better(at,source,daily,points.edge) then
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
        if point and not Better(at,source,daily,point) then return end
        if not point then
            point={at=at}
            points[#points+1]=point
            byTime[at]=point
        end
        point.price,point.source,point.daily=price,source,daily
    end
    Archive(id,hourly,Add,coverage)
    -- A predecessor can survive only in the other resolution. A daily
    -- aggregate is never promoted to a timed intraday observation.
    local closing
    Archive(id,not hourly,function(at,p,origin,daily)
        if at<start then
            Add(at,p,origin,daily)
        elseif not hourly and origin=="AH search" and Valid(at,p,now) and (not closing or at>closing.at) then
            closing={at=at,price=p}
        end
    end)
    if closing then Add(closing.at,closing.price,"AH search") end
    if online and online.current then Add(online.updated,online.current[id],"Umbral Market") end
    if scan then Add(scan.at,scan.prices[id],"AH scan") end
    local q=searches and searches[id]
    if E.Table(q) then Add(q.at,q.price,"AH search") end
    local last=Lookup(id,now)
    if last and not (hourly and last.daily) then Add(last.at,last.price,last.source,last.daily) end
    if hourly and #points==0 and last and last.daily and last.at>=start then
        points.dayOnly=last
    end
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
