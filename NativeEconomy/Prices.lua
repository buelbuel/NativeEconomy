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
    if not E.cities[faction] then return end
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
    -- A missing API or a companion set to another faction must not hide
    -- this character's local scans.
    local realm=(GetRealmName() or ""):lower()
    local r,rule=realm:match("^forever%s+(%a+)%s+(%a+)$")
    if (r=="eu" or r=="us") and (rule=="normal" or rule=="pvp" or rule=="rp" or rule=="rppvp")
        and (not region or region==r:upper()) and (not rules or rules==rule) then
        marketCache=r:upper().." / "..rule.." / "..faction:lower()
        return marketCache
    end
    local function Matches(known)
        if type(known)~="string" then return end
        local r,rule,f=known:match("^(%u+) / (%a+) / (%a+)$")
        if f==faction:lower() and (r=="EU" or r=="US") and (not region or region==r)
            and (not rules or rules==rule) then return known end
    end
    marketCache=Matches(NativeEconomyCharacterDB.lastMarket) or Matches(ns.data and ns.data.market) or false
    return marketCache or nil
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
local expiryTimer
function E.LocalScans() return scans end
local charts,chartCount={},0
function E.ResolvePrices(market)
    if expiryTimer then expiryTimer:Cancel();expiryTimer=nil end
    local root=NativeEconomyCharacterDB
    scans=market and root.localScans and root.localScans[market]
    online=ns.data and ns.data.version==1 and ns.data.market==market and ns.data or nil
    local latest=scans and scans.hours[#scans.hours]
    local previous=prices
    local now=time()
    local stamp=online and online.updated
    if online and type(stamp)=="number" and stamp<=now and now-stamp<3600
        and online.current and (not latest or stamp>latest.at) then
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
    if source=="Umbral Market" then
        expiryTimer=C_Timer.NewTimer(updated+3600-now,function()
            expiryTimer=nil
            local changed=E.ResolvePrices(market)
            ns.pricesChanged(changed)
        end)
    end
    return previous~=prices
end
function E.Latest()
    -- Historical Umbral data remains available to charts, but a provider
    -- snapshot is never a current price after its first 60 minutes.
    if source=="Umbral Market" and updated and time()-updated>=3600 then return end
    return prices,updated,source
end
function E.HasPrices() return E.Latest()~=nil end
local secret=issecretvalue
function E.Price(id)
    if not E.Latest() or (secret and secret(id)) or type(id)~="number" or id<=0 then return end
    -- The index contains only validated buyouts or plain SavedVariables.
    local p=prices[id]
    if type(p)=="number" and p>0 then return p end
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
            if not price or price<=0 then price=nil end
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
