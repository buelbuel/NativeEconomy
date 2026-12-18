-- Lua 5.1, from the repository root. Optional argument: a checkout of f3bc143.
-- Only synthetic price data and scan inputs. No player files or game UI.
local root = arg[1] and (arg[1].."/NativeUI_PriceHistory/") or "NativeEconomy/"
local ns = {}
local now = 1800000000
time = function() return now end
local function clock() return os.clock()*1000 end
debugprofilestop = clock
local function median(list)
    table.sort(list)
    return list[math.ceil(#list/2)]
end
local function measure(n,fn)
    local times = {}
    for trial=1,5 do
        collectgarbage()
        local start = clock()
        for i=1,n do fn(i) end
        times[trial] = clock()-start
    end
    return median(times)
end

local function item(i) return 1000+i*3 end
local function price(i,t) return (i*947+t*13)%1000000+1 end
local rows,failAt,callback,announced,lastRead = 100000,nil,nil,0,-1
C_AuctionHouse = {
    GetNumReplicateItems = function() return rows end,
    GetReplicateItemInfo = function(i)
        lastRead=i
        if i==failAt then return end
        return nil,nil,2,nil,nil,nil,nil,nil,nil,i*947%1000000+1,nil,nil,nil,nil,nil,nil,item(i%6000+1)
    end,
    ReplicateItems = function() ns.scanEvent("REPLICATE_ITEM_LIST_UPDATE") end,
}
C_Timer = {After=function(_,fn) assert(not callback); callback=fn end}
AuctionHouseFrame = {IsShown=function() return true end}
UnitFactionGroup = function() return "Horde" end
C_Map = {GetBestMapForUnit=function() return 85 end}
InCombatLockdown = function() return false end
hasanysecretvalues = function() return false end
issecretvalue = function() return false end
for _,file in ipairs(arg[1] and {"Economy","Scanner"} or {"Core","Prices","Scanner"}) do
    assert(loadfile(root..file..".lua"))("NativeEconomy",ns)
end
local E, market = ns.economy, "EU / normal / horde"
ns.scanStatusChanged = function() end
ns.pricesChanged = function() announced=announced+1 end

local function snapshot(t,at,packed)
    local p = {}
    for i=1,6000 do
        local id = item(i)
        if packed then
            local key=math.floor(id/64)
            p[key]=(p[key] or ",")..(id%64)..":"..price(i,t)..","
        else p[id]=price(i,t) end
    end
    return packed and {at=at,blocks=p} or {at=at,prices=p}
end
local function setData(db)
    local rootDB={lastMarket=market,localScans={[market]=db}}
    NativeUIPriceEconomyDB, NativeEconomyCharacterDB=rootDB,rootDB
    E.ResolvePrices(market)
end
local function history()
    collectgarbage()
    local before=collectgarbage("count")
    local db={hours={},days={}}
    for i=1,24 do db.hours[i]=snapshot(i,now-(24-i)*3600,i<24) end
    for i=1,90 do db.days[i]=snapshot(i,math.floor(now/86400)*86400-(90-i)*86400,i<90) end
    collectgarbage()
    print("history MiB",(collectgarbage("count")-before)/1024)
    local parts={"return {"}
    for _,list in ipairs({db.hours,db.days}) do
        for _,s in ipairs(list) do
            parts[#parts+1]="{"
            for id,p in pairs(s.blocks or s.prices) do
                parts[#parts+1]="["..id.."]="..(type(p)=="string" and string.format("%q",p) or p)..","
            end
            parts[#parts+1]="},"
        end
    end
    parts[#parts+1]="}"
    local serialized=table.concat(parts)
    parts=nil
    print("compact serialized maps MiB", #serialized/2^20)
    print("synthetic archive compile + load ms",measure(1,function() assert(#assert(loadstring(serialized))()==114) end))
    serialized=nil
    setData(db)
    print("1000 index resolutions ms",measure(1000,function() E.ResolvePrices(market) end))
    assert(E.Price(item(6000))==price(6000,24))
    print("500k price lookups ms",measure(500000,function(i) E.Price(item(i%6000+1)) end))
    local first=E.History(item(123),false,90)
    assert(#first==90 and first[1].price==price(123,1))
    print("2000 repeated chart series ms",measure(2000,function() E.History(item(123),false,90) end))
    print("500 distinct chart series ms",measure(500,function(i) E.History(item(i),false,90) end))
end
history()

-- The companion emits comma-delimited per-item strings, indexed by item.
local function generated()
    local parts={"return {version=1,market='EU / normal / horde',updated=1800000000,"}
    for _,field in ipairs({"daily","hourly","current"}) do
        parts[#parts+1]=field.."={"
        for i=1,6000 do
            local row={}
            for t=1,field=="daily" and 90 or field=="hourly" and 25 or 1 do row[t]=price(i,t) end
            local v=field=="current" and row[1] or string.format("%q",table.concat(row,","))
            parts[#parts+1]="["..item(i).."]="..v..","
        end
        parts[#parts+1]="},"
    end
    parts[#parts+1]="}"
    local serialized=table.concat(parts)
    parts=nil
    print("synthetic Data.lua maps compile + load ms",measure(1,function()
        assert(assert(loadstring(serialized))().current[item(1)]==price(1,1))
    end))
end
generated()
local batches,totals={},{}
for trial=1,7 do
    local db={hours={snapshot(1,now-3000)},days={snapshot(2,math.floor(now/86400)*86400)}}
    setData(db)
    local previous=db.hours
    lastRead,failAt=-1,trial==6 and 800 or nil
    collectgarbage()
    local total=0
    callback=E.StartScan
    while callback do
        local fn=callback
        callback=nil
        local start=clock()
        fn()
        local elapsed=clock()-start
        total=total+elapsed
        if trial==7 and lastRead>99000 and callback then ns.scanEvent("AUCTION_HOUSE_CLOSED") end
        if trial<=5 then batches[#batches+1]=elapsed end
        if callback then assert(db.hours==previous) end
    end
    if trial>5 then
        assert(announced==5 and previous==db.hours and E.Price(item(1))==price(1,1))
    else
        assert(announced==trial and E.Price(item(1))==1 and db.days[1].prices[item(1)]==1)
        assert(E.History(item(1),true,1)[1].price==price(1,1))
        totals[trial]=total
    end
end
print("100k auctions CPU ms",median(totals))
print("batches, median, p95, p99, max ms",#batches,median(batches),batches[math.ceil(#batches*.95)],batches[math.ceil(#batches*.99)],batches[#batches])
