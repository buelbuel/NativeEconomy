local _,ns=...
local E=ns.economy
local AH=C_AuctionHouse
local request,job,message
local cooldown=900
-- Keep neutral houses out of the faction database. Only known faction
-- capital maps are enabled.
local function AtFactionHouse()
    local faction=UnitFactionGroup("player")
    local allowed=E.cities[faction]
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
local function Notify()
    ns.scanStatusChanged()
end
local function Finish(reason)
    if request then
        if request.timeout then request.timeout:Cancel() end
        if request.settle then request.settle:Cancel() end
    end
    request=nil;job=nil;message=reason
    Notify()
end
function E.ScanState()
    if job then return false,"Scanning…",string.format("%d / %d auctions",job.index,job.total),true end
    if request then return false,"Requesting…",request.settle and "Waiting for stable auction results" or "Waiting for auction house" end
    if InCombatLockdown() then return false,"Scan AH","Unavailable in combat" end
    if not AH or not AH.ReplicateItems or not AH.GetReplicateItemInfo or not AH.GetNumReplicateItems then return false,"Scan AH","Full scan API unavailable" end
    if not AuctionHouseFrame or not AuctionHouseFrame:IsShown() then return false,"Scan AH","Open faction auction house" end
    if not AtFactionHouse() or not E.Market() then return false,"Scan AH","Faction capital / known market required" end
    local db=NativeEconomyCharacterDB
    local remaining=math.max(0,(db and db.lastScanAttempt or 0)+cooldown-time())
    if remaining>0 then return false,string.format("Scan in %d:%02d",math.floor(remaining/60),remaining%60),message,true end
    return true,"Scan AH",message
end
function E.StartScan()
    local allowed=E.ScanState()
    if not allowed then return end
    request={market=E.Market(),started=time()}
    local token=request
    NativeEconomyCharacterDB.lastScanAttempt=token.started
    message=nil
    Notify()
    token.timeout=C_Timer.NewTimer(45,function()
        if request~=token then return end
        token.timeout=nil
        if not job then Finish("No stable scan response; previous prices kept") end
    end)
    local ok,err=pcall(AH.ReplicateItems)
    if not ok and request==token then Finish("Scan request failed: "..tostring(err)) end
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
    local scans=E.LocalScans()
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
    local root=NativeEconomyCharacterDB
    root.localScans=root.localScans or {}
    local db=E.LocalScans() or {}
    db.hours,db.days=j.hours,j.days
    root.localScans[j.market]=db
    local changed=E.ResolvePrices(j.market)
    Finish(string.format("Scanned %d auctions / %d items",j.total,j.items))
    ns.pricesChanged(changed)
end

local RunBatch
local function Process(j)
    local deadline=debugprofilestop()+1.15
    if InCombatLockdown() or not AuctionHouseFrame or not AuctionHouseFrame:IsShown()
        or E.Market()~=j.market or AH.GetNumReplicateItems()~=j.total then
        Finish("Scan interrupted; previous prices kept");return
    end
    if j.index<j.total then
        local prices,read=j.prices,AH.GetReplicateItemInfo
        local stop=math.min(j.total,j.index+350)
        repeat
            local _,_,count,_,_,_,_,_,_,buyout,_,_,_,_,_,_,id=read(j.index)
            if hasanysecretvalues(buyout,count,id) or type(buyout)~="number" or buyout<0 then
                Finish("Incomplete scan; previous prices kept");return
            end
            if buyout>0 then
                if type(count)~="number" or count<=0 or type(id)~="number" or id<=0 then
                    Finish("Incomplete scan; previous prices kept");return
                end
                local price=math.floor(buyout/count+0.5)
                if price<1 then price=1 end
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
        if not AtFactionHouse() or E.Market()~=token.market then Finish("Market changed; scan discarded");return end
        if time()-token.started>=45 then Finish("Scan results did not settle; previous prices kept");return end
        -- Coalesce repeated result updates. Discard only unpublished work.
        -- Never request another replication or relax the per-frame budget.
        local notify=job or not token.settle
        job=nil
        if token.settle then token.settle:Cancel() end
        token.settle=C_Timer.NewTimer(0.5,function()
            if request~=token then return end
            token.settle=nil
            if InCombatLockdown() or not AuctionHouseFrame or not AuctionHouseFrame:IsShown()
                or not AtFactionHouse() or E.Market()~=token.market then
                Finish("Scan interrupted; previous prices kept");return
            end
            local count=AH.GetNumReplicateItems()
            if not E.Number(count) or count<=0 then Finish("Empty scan; previous prices kept");return end
            local j={market=token.market,at=time(),total=count,index=0,items=0,prices={}}
            j.run=function() RunBatch(j) end
            job=j
            Notify()
            j.run()
        end)
        if notify then Notify() end
    elseif (name=="AUCTION_HOUSE_CLOSED" or name=="PLAYER_REGEN_DISABLED") and (job or request) then
        Finish("Scan interrupted; previous prices kept")
    elseif name=="AUCTION_HOUSE_SHOW" then
        -- Wait for the native window's visibility to settle.
        C_Timer.After(0,Notify)
    else Notify() end
end
