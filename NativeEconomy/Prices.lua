local _,ns=...
local E=ns.economy
E.cities={
    Horde={[85]=true,[88]=true,[90]=true,[1454]=true,[1456]=true,[1458]=true},
    Alliance={[84]=true,[87]=true,[89]=true,[1453]=true,[1455]=true,[1457]=true}
}
-- Forever has one realm group per region/ruleset with distinct faction houses.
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

-- Validate the two provider axes independently.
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
local marketDB,scans,searches
local valuations={}
local function Invalidate(id,at,p)
    local v=valuations[id]
    if v and (at<v.last or at>=v.last+86400 or p<v.low) then valuations[id]=nil end
end
local charts,chartCount={},0
local importStatus="Not loaded"
function E.ImportStatus() return importStatus end
function E.LocalScans() return scans end
function E.KnownItems() return marketDB.items end
function E.HasPrices() return next(marketDB.items)~=nil end

local function Timestamp(at,now)
    return E.Number(at) and at>0 and at<=now and at%1==0
end
-- Keep copper exactly representable through SavedVariables and row encoding.
local function Copper(price)
    return E.Number(price) and price>0 and price<=99999999999999 and price%1==0
end
local function Valid(at,price,now)
    return Timestamp(at,now) and Copper(price)
end
local function Item(id)
    return E.Number(id) and id>0 and id<=2147483647 and id%1==0
end
local provider="Umbral Market"
local function Better(at,origin,daily,prev)
    if not prev or at~=prev.at then return not prev or at>prev.at end
    if (daily or false)~=(prev.daily or false) then return not daily end
    return origin~=provider and prev.source==provider
end

-- The market and item keys supply identity. Only the winning observation
-- is permanent. Neither history pruning nor a missing listing edits it.
local function Observe(index,id,at,price,source,daily,now)
    if not Valid(at,price,now) then return end
    local q=index[id]
    -- A still-open UTC day can acquire a lower minimum at the same date.
    if not Better(at,source,daily,q) and not (daily and q.daily and at==q.at
        and source==q.source and price<q.price) then return end
    q=q or {}
    q.price,q.at,q.source,q.daily=price,at,source,daily or nil
    index[id]=q
    return true
end
local function Database(market)
    local markets=NativeEconomyDB.prices
    local db=markets[market]
    if not db then
        db={items={},variants={},history={}}
        markets[market]=db
    end
    return db
end
local function VariantKey(id,token)
    return type(token)=="string" and token~=id..":0:0:0"
        and token:match("^(%d+):%d+:%-?%d+:%d+$")==tostring(id)
end
function E.PriceInfo(id,token)
    if not Item(id) or not marketDB then return end
    local exact=VariantKey(id,token) and marketDB.variants[token]
    local q=exact or marketDB.items[id]
    if q then return q.price,q.at,q.source,q.daily,exact and true or false end
end
function E.Price(id,token)
    return (E.PriceInfo(id,token))
end
function E.PriceIssue(id)
    if id then return "No recorded price" end
    return E.HasPrices() and "Market prices saved" or "No recorded prices"
end
function E.DisplayPrice(id,token)
    return E.Money(E.MarketValue(id,token))
end

-- One predecessor per item and resolution, independent of gaps in scans.
function E.KeepEdge(db,hourly,id,at,price,source,daily)
    local key=hourly and "hourEdge" or "dayEdge"
    local edges=db[key] or {}
    db[key]=edges
    if Better(at,source,daily,edges[id]) then
        edges[id]={at=at,price=price,source=source,daily=daily}
    end
end
local function PruneSearch(db,axis,first,span)
    for bucket,items in pairs(axis or {}) do
        if E.Number(bucket) and E.Table(items) and bucket<first then
            for id,v in pairs(items) do
                if Item(id) and E.Number(v) and v>=span then
                    E.KeepEdge(db,span==900,id,bucket*span+v%span,math.floor(v/span),"AH search")
                end
            end
            axis[bucket]=nil
        end
    end
end

-- Read each character's pre-index history once, before pruning anything.
-- Include the packed scan blocks, UTC lows, boundary samples and searches.
local function ImportLocal(db,saved,now)
    if saved.indexed then return end
    for _,field in ipairs({"hours","days","detail","daily","searches","prior","hourEdge","dayEdge","details","depth"}) do
        if saved[field]~=nil and not E.Table(saved[field]) then saved[field]=nil end
    end
    local function Add(id,at,p,origin,daily)
        if Item(id) then Observe(db.items,id,at,p,origin,daily,now) end
    end
    for _,field in ipairs({"searches","prior","hourEdge","dayEdge"}) do
        for id,q in pairs(saved[field] or {}) do
            if E.Table(q) then
                local source=(field=="searches" or field=="prior") and "AH search" or "Local AH"
                Add(id,q.at,q.price,q.source or source,q.daily)
            end
        end
    end
    for field,span in pairs({detail=900,daily=86400}) do
        for bucket,row in pairs(saved[field] or {}) do
            if E.Number(bucket) and E.Table(row) then
                for id,v in pairs(row) do
                    if E.Number(v) then Add(id,bucket*span+v%span,math.floor(v/span),"AH search") end
                end
            end
        end
    end
    for _,field in ipairs({"hours","days"}) do
        for _,sample in ipairs(saved[field] or {}) do
            if E.Table(sample) and E.Number(sample.at) then
                local function Scan(id,p,offset)
                    if offset==nil or E.Number(offset) and offset<86400 then
                        Add(id,sample.at+(offset or 0),p,"AH scan",field=="days" and offset==nil)
                    end
                end
                for id,p in pairs(sample.prices or {}) do Scan(id,p,sample.offsets and sample.offsets[id]) end
                for block,encoded in pairs(sample.blocks or {}) do
                    if E.Number(block) and type(encoded)=="string" then
                        for i,p,s in encoded:gmatch(",(%d+):(%d+):?(%d*)%f[,]") do
                            Scan(block*64+tonumber(i),tonumber(p),tonumber(s))
                        end
                    end
                end
            end
        end
    end
    for id,b in pairs(saved.details or {}) do
        if Item(id) and E.Table(b) and b[1] then
            if not b.token or b.token==id..":0:0:0" then
                Add(id,b.at,b[1],"AH search")
            elseif VariantKey(id,b.token) then
                Add(id,b.at,b[1],"AH search")
                Observe(db.variants,b.token,b.at,b[1],"AH search",false,now)
            end
        end
    end
    for id,b in pairs(saved.depth or {}) do
        if Item(id) and E.Table(b) then
            Add(id,saved.depthAt,b[1],"AH scan")
            if b.suffix and b.suffix~=0 and not b.mixed then
                Observe(db.variants,id..":0:"..b.suffix..":0",saved.depthAt,b[1],"AH scan",false,now)
            end
        end
    end
    saved.indexed=true
end

-- Provider rows share one timestamp axis per resolution. Reuse unchanged
-- rows, merge sparse updates by observation time, and retain one predecessor.
local function ImportSeries(db,data,hourly,now)
    local axis=hourly and "hours" or "days"
    local field=hourly and "hourly" or "daily"
    local history=db.history
    local old,rows=history[axis] or {},history[field] or {}
    local stamps,incoming={},{}
    if data and Axis(data[axis],hourly and 25 or 90,now,not hourly) and E.Table(data[field]) then
        stamps,incoming=data[axis],data[field]
    end
    local current=hourly and data and Timestamp(data.updated,now) and E.Table(data.current) and data.current or {}
    local first=hourly and now-86400 or (math.floor(now/86400)-89)*86400
    local times,seen={},{}
    local function Include(at)
        if at>=first and not seen[at] then
            times[#times+1]=at
            seen[at]=true
        end
    end
    for _,at in ipairs(old) do Include(at) end
    for _,at in ipairs(stamps) do Include(at) end
    local currentCount=0
    for id,p in pairs(current) do
        if Item(id) and Copper(p) then Include(data.updated);break end
    end
    table.sort(times)
    local function Same(list)
        if #times~=#list then return false end
        for i,at in ipairs(times) do if list[i]~=at then return false end end
        return true
    end
    local stable=Same(old)
    local aligned=stable and Same(stamps)
    local values,parts={},{}
    local function Read(encoded,list)
        if type(encoded)~="string" then return end
        local _,commas=encoded:gsub(",",",")
        if commas~=#list-1 then return end
        local i=0
        for raw in (encoded..","):gmatch("([^,]*),") do
            i=i+1
            local p=raw:match("^%d+$") and tonumber(raw)
            local at=list[i]
            if p and Copper(p) and (not values[at] or not hourly and p<values[at]) then
                values[at]=p
            end
        end
    end
    local function Merge(id)
        if not Item(id) then return end
        local row=rows[id]
        local price=current[id]
        if stable and (not incoming[id] or aligned and row==incoming[id]) then
            if not price or row and times[#times]==data.updated and tonumber(row:match("(%d+)$"))==price then return end
        end
        Read(row,old)
        if not aligned or row~=incoming[id] then Read(incoming[id],stamps) end
        if price and not values[data.updated] and Valid(data.updated,price,now) then values[data.updated]=price end
        local latest,edge
        for at in pairs(values) do
            if not latest or at>latest then latest=at end
            if at<first and (not edge or at>edge) then edge=at end
        end
        if latest then Observe(db.items,id,latest,values[latest],provider,not hourly,now) end
        if edge then E.KeepEdge(history,hourly,id,edge,values[edge],provider,not hourly) end
        if latest and latest>=first then
            for i,at in ipairs(times) do parts[i]=values[at] or 0 end
            rows[id]=table.concat(parts,",")
        else rows[id]=nil end
        for at in pairs(values) do values[at]=nil end
    end
    for id in pairs(rows) do Merge(id) end
    for id in pairs(incoming) do if not rows[id] then Merge(id) end end
    for id,p in pairs(current) do
        if Item(id) and Copper(p) then
            currentCount=currentCount+1
            if not rows[id] and not incoming[id] then Merge(id) end
        end
    end
    history[axis],history[field]=times,rows
    return #stamps,currentCount
end

function E.ResolvePrices(market)
    valuations={}
    local root=NativeEconomyCharacterDB
    local now=time()
    NativeEconomyDB.prices=NativeEconomyDB.prices or {}
    if not E.Table(root.localScans) then root.localScans={} end
    for key,saved in pairs(root.localScans) do
        if type(key)=="string" and E.Table(saved) then ImportLocal(Database(key),saved,now) end
    end
    if not market then
        marketDB={items={},variants={},history={}}
        importStatus="Unknown market"
        return
    end
    marketDB=Database(market)
    scans=E.Table(root.localScans[market]) and root.localScans[market] or {indexed=true}
    root.localScans[market]=scans
    scans.hours,scans.days=scans.hours or {},scans.days or {}
    searches=scans.searches or {}
    scans.searches=searches
    for id,p in pairs(scans.prior or {}) do
        if not E.Table(p) or not E.Number(p.at) or p.at<now-86400 then scans.prior[id]=nil end
    end
    PruneSearch(scans,scans.daily,math.floor(now/86400)-89,86400)
    PruneSearch(scans,scans.detail,math.floor((now-86400)/900),900)
    E.LoadDepth(scans,now)
    local data=ns.data
    if not E.Table(data) then importStatus="No companion export loaded";data=nil
    elseif data.version~=1 then importStatus="Unsupported companion export";data=nil
    elseif data.market~=market then
        importStatus="Market mismatch: "..tostring(data.market).." / "..market
        data=nil
    end
    local hourly,currentCount=ImportSeries(marketDB,data,true,now)
    local daily=ImportSeries(marketDB,data,false,now)
    if data then
        importStatus="Valid current items "..currentCount.." · Daily dates "..daily.." · Intraday times "..hourly
        -- Only diagnostics still need the header after import.
        ns.data={market=market,updated=Timestamp(data.updated,now) and data.updated or nil}
    end
end

function E.RecordScan(j)
    local now=time()
    for id,p in pairs(j.prices) do
        if Item(id) then
            Observe(marketDB.items,id,j.at,p,"AH scan",false,now)
            Invalidate(id,j.at,p)
        end
    end
    for token,p in pairs(j.variants) do
        Observe(marketDB.variants,token,j.at,p,"AH scan",false,now)
    end
    charts,chartCount={},0
    E.LoadDepth(scans,now)
end

local function Archive(id,hourly,Add,coverage)
    local history=marketDB.history
    local rows=history[hourly and "hourly" or "daily"]
    local encoded=rows and rows[id]
    if type(encoded)=="string" then
        local stamps=history[hourly and "hours" or "days"]
        local _,commas=encoded:gsub(",","")
        if commas==#stamps-1 and not encoded:find("[^0-9,]") then
            local read=(encoded..","):gmatch("(%d*),")
            for _,at in ipairs(stamps) do Add(at,tonumber(read()),"Umbral Market",not hourly,true) end
        elseif coverage then coverage.invalid=true end
    end
    local edges=history[hourly and "hourEdge" or "dayEdge"]
    local edge=edges and edges[id]
    if edge then Add(edge.at,edge.price,provider,edge.daily) end
    if scans then
        local block,needle=math.floor(id/64),","..(id%64)..":"
        for _,sample in ipairs(hourly and scans.hours or scans.days) do
            local price,offset=ArchivePrice(sample,id,block,needle)
            Add(sample.at+(offset or 0),price,"AH scan",not hourly and not offset)
        end
        local edges=scans[hourly and "hourEdge" or "dayEdge"]
        local edge=edges and edges[id]
        if E.Table(edge) then Add(edge.at,edge.price,edge.source or "Local AH",edge.daily) end
        local prior=hourly and scans.prior and scans.prior[id]
        if prior then Add(prior.at,prior.price,"AH search") end
        local span=hourly and 900 or 86400
        local axis=scans[hourly and "detail" or "daily"]
        if axis then
            for bucket in pairs(axis) do
                local v=axis[bucket] and axis[bucket][id]
                if E.Number(bucket) and E.Number(v) then Add(bucket*span+v%span,math.floor(v/span),"AH search") end
            end
        end
    end
end

-- One minimum per observed UTC day, irrespective of how many sources
-- or archive resolutions represent it. Retain just the last seven inputs
-- for valued items so pruning a chart cannot reprice idle holdings.
local function Valuation(id,q)
    local cached=valuations[id]
    if cached then return cached end
    local lows,days={},{}
    local now=time()
    local function Add(at,p)
        if not p or not Valid(at,p,now) then return end
        local day=math.floor(at/86400)
        if not lows[day] then days[#days+1]=day end
        if not lows[day] or p<lows[day] then lows[day]=p end
    end
    for day,p in (q.lows or ""):gmatch("(%d+):(%d+)") do
        Add(tonumber(day)*86400,tonumber(p))
    end
    Archive(id,false,Add)
    Archive(id,true,Add)
    local search=searches and searches[id]
    if search then Add(search.at,search.price) end
    Add(q.at,q.price)
    if #days==0 then return end
    table.sort(days)
    local first=math.max(1,#days-6)
    local points,packed={},{}
    for i=first,#days do
        local day=days[i]
        points[#points+1]={price=lows[day]}
        packed[#packed+1]=day..":"..lows[day]
    end
    q.lows=table.concat(packed,",")
    cached={price=math.floor(E.Median(points)+0.5),count=#points,
        first=days[first]*86400,last=days[#days]*86400,low=lows[days[#days]]}
    valuations[id]=cached
    return cached
end

-- Amount, oldest input, date-only precision, sample size, last input, exact key.
function E.MarketValueInfo(id,token)
    local price,at,_,daily,exact=E.PriceInfo(id,token)
    if not price then return end
    if exact then return price,at,daily,1,at,true end
    local v=Valuation(id,marketDB.items[id])
    if not v then return price,at,daily,1,at,false end
    return v.price,v.first,true,v.count,v.last,false
end
function E.MarketValue(id,token)
    return (E.MarketValueInfo(id,token))
end

function E.SearchPrice(id,price,at,token)
    local now=time()
    if not scans or not Item(id) or not Valid(at,price,now) then return end
    local first=not E.HasPrices()
    local variantChanged=VariantKey(id,token) and
        Observe(marketDB.variants,token,at,price,"AH search",false,now)
    Observe(marketDB.items,id,at,price,"AH search",false,now)
    local q=searches[id]
    if not E.Table(q) or not Valid(q.at,q.price,now) then q=nil end
    if q and q.at>=at then
        if variantChanged then ns.itemPriceChanged(id,first) end
        return
    end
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
    Invalidate(id,at,price)
    Save("detail",900)
    Save("daily",86400,true)
    for _,days in ipairs(E.periods) do
        local key=id*100+days
        if charts[key] then charts[key]=nil;chartCount=chartCount-1 end
    end
    searches[id]={price=price,at=at}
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
    local scan=scans and scans.hours[#scans.hours]
    if scan and scan.prices then Add(scan.at,scan.prices[id],"AH scan") end
    local q=searches and searches[id]
    if E.Table(q) then Add(q.at,q.price,"AH search") end
    local last=marketDB.items[id]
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

local function Stamp(at,daily)
    if not at then return "unavailable" end
    return date(daily and "!%Y-%m-%d UTC daily low" or "!%Y-%m-%d %H:%M:%S UTC",at)
end

function E.DatabaseStatus()
    local oldest,newest
    local function Count(index)
        local n=0
        for _,q in pairs(index) do
            n=n+1
            if not oldest or q.at<oldest.at then oldest=q end
            if not newest or q.at>newest.at then newest=q end
        end
        return n
    end
    local items,variants=Count(marketDB.items),Count(marketDB.variants)
    print("NativeEconomy | DB · "..(E.Market() or "unavailable").." · "..items.." items · "..variants..
        " variants · "..E.DepthCount().." items with listing depth")
    if oldest then
        print("Retained estimates · "..Stamp(oldest.at,oldest.daily).." – "..Stamp(newest.at,newest.daily))
    end
    local data=ns.data
    local snapshot=E.Table(data) and Timestamp(data.updated,time()) and data.updated
    print("Companion · "..(E.Table(data) and "loaded · "..Stamp(snapshot) or "not loaded"))
end

-- Inspect both archives before chart tie-breaking discards competing points.
function E.PriceDetails(id,token)
    local price,at,_,daily,exact=E.PriceInfo(id,token)
    local base=marketDB.items[id]
    local latest,now={},time()
    local function Add(t,p,origin,day)
        if not Valid(t,p,now) then return end
        local kind=origin==provider and "provider" or "localAH"
        local prev=latest[kind]
        if Better(t,origin,day,prev) or (prev.daily and day and t==prev.at and p<prev.price) then
            latest[kind]={at=t,price=p,source=origin,daily=day}
        end
    end
    if base then Add(base.at,base.price,base.source,base.daily) end
    local search=searches and searches[id]
    if E.Table(search) then Add(search.at,search.price,"AH search") end
    Archive(id,true,Add)
    Archive(id,false,Add)
    local function Describe(q)
        if not q then return "unavailable" end
        return q.price.."c · "..q.source.." · "..Stamp(q.at,q.daily)
    end
    print("NativeEconomy | #"..id.." · "..(E.Market() or "unknown market")..(token and " · "..token or ""))
    if price then
        local reason=exact and "exact variant" or token and "base fallback" or "base item"
        if not exact and latest.localAH and latest.provider then
            local a,b=latest.localAH,latest.provider
            if a.at~=b.at then reason=reason.." · newer date/time"
            elseif (a.daily or false)~=(b.daily or false) then reason=reason.." · direct over daily"
            else reason=reason.." · local tie" end
        end
        local value,first,dateOnly,count,last=E.MarketValueInfo(id,token)
        local method=exact and "exact last ask" or not dateOnly and "last ask" or count==1 and "single day low" or "median of daily lows"
        local period=date("!%Y-%m-%d",first)
        if last~=first then period=period.." – "..date("!%Y-%m-%d",last) end
        print("Market Value · "..value.."c · "..E.Money(value).." · "..method)
        print(count.." input(s) · "..period.." UTC · "..(count==1 and "single fallback" or "no fallback"))
        print("Latest · "..price.."c · "..E.Money(price).." · "..reason)
        print(E.PriceStatus(id,token).." · "..Stamp(at,daily))
    else print("Market Value and latest unknown · 0 inputs") end
    if token and not exact then print("Variant · unavailable") end
    print("Base · "..Describe(base))
    print("Local base · "..Describe(latest.localAH))
    print("Umbral base · "..Describe(latest.provider))
end
