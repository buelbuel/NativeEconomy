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
    local db=NativeEconomyCharacterDB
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
function E.LocalScans() return scans end
local charts,chartCount={},0
function E.ResolvePrices(market)
    local root=NativeEconomyCharacterDB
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
