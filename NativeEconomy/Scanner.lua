local _,ns=...
local E=ns.economy
local AH=C_AuctionHouse
local request,job,message
local cooldown=900
-- Keep neutral houses out of the faction database. Only known faction
-- capital maps are enabled.
function E.AtFactionHouse()
    local faction=UnitFactionGroup("player")
    if issecretvalue and issecretvalue(faction) then return false end
    local allowed=E.cities[faction]
    if not allowed or not C_Map then return false end
    local id=C_Map.GetBestMapForUnit("player")
    for i=1,8 do
        if not E.Number(id) or id==0 then break end
        if allowed[id] then return true end
        local info=C_Map.GetMapInfo(id)
        id=E.Table(info) and info.parentMapID
    end
    return false
end
local function Finish(reason)
    if request and request.timeout then request.timeout:Cancel() end
    request=nil;job=nil;message=reason
    ns.scanStatusChanged()
end
function E.ScanState()
    if job then return false,"Scanning…",string.format("%d / %d auctions",job.index,job.total),true end
    if request then return false,"Requesting…","Waiting for auction house" end
    if InCombatLockdown() then return false,"Scan AH","Unavailable in combat" end
    if not AH or not AH.ReplicateItems or not AH.GetReplicateItemInfo or not AH.GetNumReplicateItems then return false,"Scan AH","Full scan API unavailable" end
    if not AuctionHouseFrame or not AuctionHouseFrame:IsShown() then return false,"Scan AH","Open faction auction house" end
    if not E.AtFactionHouse() or not E.Market() then return false,"Scan AH","Faction capital / known market required" end
    local db=NativeEconomyCharacterDB
    local remaining=math.max(0,(db and db.lastScanAttempt or 0)+cooldown-time())
    if remaining>0 then return false,string.format("Scan in %d:%02d",math.floor(remaining/60),remaining%60),message,true end
    return true,"Scan AH",message
end
function E.StartScan()
    local allowed=E.ScanState()
    if not allowed then return end
    request={market=E.Market()}
    local token=request
    NativeEconomyCharacterDB.lastScanAttempt=time()
    message=nil
    ns.scanStatusChanged()
    token.timeout=C_Timer.NewTimer(45,function()
        if request==token then Finish("No scan response; previous prices kept") end
    end)
    local ok,err=pcall(AH.ReplicateItems)
    if not ok and request==token then Finish("Scan request failed: "..tostring(err)) end
end
-- Stage closed samples and today's lows without editing published data.
-- Pack the last open hour and day only when the next scan closes them.
local function Prepare(j)
    local day=math.floor(j.at/86400)*86400
    j.hours,j.days,j.work={},{},{}
    local function Keep(list,sample)
        if sample.prices then
            local archived={at=sample.at,blocks={}}
            j.work[#j.work+1]={input=sample.prices,offsets=sample.offsets,blocks=archived.blocks}
            sample=archived
        end
        list[#list+1]=sample
    end
    local function Evict(sample,hourly)
        j.work[#j.work+1]={input=sample.prices or sample.blocks,evicted=sample,hourly=hourly,db=E.LocalScans()}
    end
    local lows,offsets={},{}
    local scans=E.LocalScans()
    if scans then
        for _,sample in ipairs(scans.hours) do
            if sample.at>=j.at-86400 and sample.at<j.at then Keep(j.hours,sample)
            elseif sample.at<j.at then Evict(sample,true) end
        end
        for _,sample in ipairs(scans.days) do
            if sample.at==day then
                j.work[#j.work+1]={input=sample.prices,lows=lows,offsets=offsets,previous=sample.offsets}
            elseif sample.at>=day-89*86400 and sample.at<day then Keep(j.days,sample)
            elseif sample.at<day then Evict(sample,false) end
        end
    end
    j.hours[#j.hours+1]={at=j.at,prices=j.prices}
    j.days[#j.days+1]={at=day,prices=lows,offsets=offsets}
    j.work[#j.work+1]={input=j.prices,lows=lows,offsets=offsets,job=j}
end

local function Store(work,id,p)
    if work.evicted then
        local sample=work.evicted
        local function Save(item,price,offset)
            E.KeepEdge(work.db,work.hourly,item,sample.at+(offset or 0),price,"AH scan",not work.hourly and not offset)
        end
        if sample.prices then Save(id,p,sample.offsets and sample.offsets[id])
        else
            for index,price,seconds in p:gmatch(",(%d+):(%d+):?(%d*)") do
                Save(id*64+tonumber(index),tonumber(price),tonumber(seconds))
            end
        end
    elseif work.blocks then
        local key=math.floor(id/64)
        if work.blocks[key] then return end
        -- One reusable buffer avoids interning a growing prefix per item.
        local parts=work.parts or {","}
        work.parts=parts
        local n,base=1,key*64
        for offset=0,63 do
            local value=work.input[base+offset]
            if value then
                local seconds=work.offsets and work.offsets[base+offset]
                if seconds then value=value..":"..seconds end
                parts[n+1],parts[n+2],parts[n+3],parts[n+4]=offset,":",value,","
                n=n+4
            end
        end
        work.blocks[key]=table.concat(parts,"",1,n)
    else
        local old=work.lows[id]
        if not old or p<old then
            work.lows[id]=p
            work.offsets[id]=work.job and work.job.at%86400 or work.previous and work.previous[id]
        end
    end
end

local function Commit(j)
    local root=NativeEconomyCharacterDB
    if not E.Table(root.localScans) then root.localScans={} end
    local db=E.LocalScans() or {}
    db.hours,db.days=j.hours,j.days
    root.localScans[j.market]=db
    E.ScanDepth(j,db)
    local changed=E.ResolvePrices(j.market)
    Finish(string.format("Scanned %d auctions / %d items",j.total,j.items))
    E.Revisit()
    if E.logDirty then ns.holdingsChanged(false,false,true) end
    ns.pricesChanged(changed)
end

local RunBatch
local function Process(j)
    local deadline=debugprofilestop()+1.15
    local total=not InCombatLockdown() and AH.GetNumReplicateItems()
    if not AuctionHouseFrame or not AuctionHouseFrame:IsShown()
        or E.Market()~=j.market or not E.Number(total) or total~=j.total then
        Finish("Scan interrupted; previous prices kept");return
    end
    if j.index<j.total then
        local prices,read=j.prices,AH.GetReplicateItemInfo
        local stop=math.min(j.total,j.index+350)
        repeat
            local name,_,count,_,_,_,_,_,_,buyout,_,_,_,owner,full,status,id=read(j.index)
            if hasanysecretvalues(buyout,count,id,status) or type(buyout)~="number" or buyout<0 or type(status)~="number" then
                Finish("Incomplete scan; previous prices kept");return
            end
            -- Replication returns numeric saleStatus. Closed lots have no current ask.
            if buyout>0 and status==0 then
                if type(count)~="number" or count<=0 or type(id)~="number" or id<=0 then
                    Finish("Incomplete scan; previous prices kept");return
                end
                local price=math.floor(buyout/count+0.5)
                if price<1 then price=1 end
                local book=j.depth[id] or {}
                j.depth[id]=book
                local own
                if not hasanysecretvalues(owner,full) and j.player then
                    if full and full~="" or owner and owner~="" then
                        own=owner==j.player or full==j.player or full==j.full or owner==j.full
                    end
                end
                local link=AH.GetReplicateItemLink(j.index)
                local suffix
                if not issecretvalue(link) and type(link)=="string" then
                    local raw=link:match("item:%d+:[^:]*:[^:]*:[^:]*:[^:]*:[^:]*:([^:|]*)")
                    if raw then suffix=tonumber(raw) or 0 end
                end
                if not suffix or book.suffix and book.suffix~=suffix then book.mixed=true end
                book.suffix=suffix
                E.IndexName(id,name)
                E.AddLevel(book,price,count,buyout,own)
                local old=prices[id]
                if not old then j.items=j.items+1 end
                if not old or price<old then prices[id]=price end
            end
            j.index=j.index+1
        until j.index==stop or (j.index%8==0 and debugprofilestop()>=deadline)
    elseif not j.work then
        if j.items==0 then Finish("Incomplete scan; previous prices kept");return end
        -- Only the bounded 24-hour and 90-day lists are staged here.
        Prepare(j)
    elseif #j.work>0 then
        repeat
            local work=j.work[#j.work]
            -- One archive lookup can encode an entire 64-item block.
            for _=1,work.blocks and 4 or 32 do
                local id,p=next(work.input,work.key)
                if not id then j.work[#j.work]=nil;break end
                Store(work,id,p)
                work.key=id
            end
        until #j.work==0 or debugprofilestop()>=deadline
    else
        -- Publication gets its own frame and a final cancellation check.
        if not E.AtFactionHouse() then Finish("Market changed; scan discarded");return end
        Commit(j)
        return
    end
    C_Timer.After(0,j.run)
end
RunBatch=function(j)
    -- A callback queued for a discarded generation must never advance a new one.
    if job~=j then return end
    local ok,err=pcall(Process,j)
    if not ok then
        if job==j then Finish("Scan error: "..tostring(err)) else geterrorhandler()(err) end
    end
end
function ns.scanEvent(name)
    if name=="REPLICATE_ITEM_LIST_UPDATE" then
        if not request then return end
        local token=request
        if not E.AtFactionHouse() or E.Market()~=token.market then Finish("Market changed; scan discarded");return end
        local count=AH.GetNumReplicateItems()
        if not E.Number(count) or count<=0 or count~=math.floor(count) then Finish("Empty scan; previous prices kept");return end
        -- GetReplicateItemInfo emits this event again as individual item data
        -- is cached. Once the initial list is accepted, those notifications
        -- must not cancel or restart the scan.
        if token.timeout then token.timeout:Cancel();token.timeout=nil end
        request=nil
        local j={market=token.market,at=time(),total=count,index=0,items=0,prices={},depth={}}
        local first,last=UnitName("player")
        if not hasanysecretvalues(first,last) and first then
            j.player=last and last~="" and first.." "..last or first
            j.full=last and first.."-"..last or first
        end
        j.run=function() RunBatch(j) end
        job=j
        ns.scanStatusChanged()
        j.run()
    elseif (name=="AUCTION_HOUSE_CLOSED" or name=="PLAYER_REGEN_DISABLED") and (job or request) then
        Finish("Scan interrupted; previous prices kept")
    elseif name=="AUCTION_HOUSE_SHOW" then
        -- Wait for the native window's visibility to settle.
        C_Timer.After(0,ns.scanStatusChanged)
    else ns.scanStatusChanged() end
end

-- A browse minimum is a unit buyout for commodities. Other items can
-- have bids, so wait for the detailed buyout rows before pricing them.
local function BaseItem(key)
    if not E.Table(key) or not E.Number(key.itemID) or key.itemID<=0
        or hasanysecretvalues(key.itemLevel,key.itemSuffix,key.battlePetSpeciesID)
        or (key.itemSuffix or 0)~=0 or (key.battlePetSpeciesID or 0)~=0 then return end
    return key.itemID
end

local function Browse(rows,now)
    if not E.Table(rows) then return end
    for _,row in ipairs(rows) do
        local id=E.Table(row) and BaseItem(row.itemKey)
        if id and E.Number(row.totalQuantity) and row.totalQuantity>0 and E.Number(row.minPrice) and row.minPrice>0 then
            local info=AH.GetItemKeyInfo(row.itemKey)
            if E.Table(info) and not issecretvalue(info.isCommodity) and info.isCommodity then
                E.SearchPrice(id,row.minPrice,now)
            end
        end
    end
end

function ns.searchEvent(event,key)
    if InCombatLockdown() or not AuctionHouseFrame or not AuctionHouseFrame:IsShown()
        or not E.Market() or not E.AtFactionHouse() then return end
    local now=time()
    if event=="AUCTION_HOUSE_BROWSE_RESULTS_UPDATED" then return Browse(AH.GetBrowseResults(),now) end
    if event=="AUCTION_HOUSE_BROWSE_RESULTS_ADDED" then return Browse(key,now) end

    local commodity=event=="COMMODITY_SEARCH_RESULTS_UPDATED" or event=="COMMODITY_SEARCH_RESULTS_ADDED"
    local id,n,read
    if commodity then
        if not E.Number(key) or key<=0 or not AH.HasFullCommoditySearchResults(key) then return end
        id,n,read=key,AH.GetNumCommoditySearchResults(key),AH.GetCommoditySearchResultInfo
    else
        local clean=E.CopyKey(key)
        id=clean and clean.itemID
        if not id or not AH.HasFullItemSearchResults(key) then return end
        n,read=AH.GetNumItemSearchResults(key),AH.GetItemSearchResultInfo
    end
    if not E.Number(n) then return end
    local book={commodity=commodity}
    if not commodity then book.key,book.token=E.CopyKey(key) end
    for i=1,n do
        local row=read(key,i)
        if not E.Table(row) or not E.Number(row.quantity) or row.quantity<=0 then return end
        local price
        if commodity then
            if not E.Number(row.itemID) or row.itemID~=id or not E.Number(row.unitPrice) or row.unitPrice<=0 then return end
            price=row.unitPrice
        else
            local _,token=E.CopyKey(row.itemKey)
            if not token or token~=book.token or issecretvalue(row.buyoutAmount) then return end
            if row.buyoutAmount~=nil then
                if not E.Number(row.buyoutAmount) then return end
                price=math.floor(row.buyoutAmount/row.quantity+0.5)
            end
        end
        if price and price>0 then
            local own=row.containsOwnerItem
            if issecretvalue(own) or type(own)~="boolean" then own=nil end
            E.AddLevel(book,price,row.quantity,commodity and price*row.quantity or row.buyoutAmount,own)
        end
    end
    E.IndexName(id,nil,book.key and E.Variant(book.key))
    E.Revisit()
    if E.logDirty then ns.holdingsChanged(false,false,true) end
    if book[1] then E.SearchPrice(id,book[1],now) end
    E.SearchDepth(id,book,now)
end
