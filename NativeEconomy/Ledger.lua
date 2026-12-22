local _,ns=...
local E,AH=ns.economy,C_AuctionHouse
local ledger,posts
local names,variants,waiting={},{},{}
local needsName={}
local cutoff=90*86400
function E.LedgerChanged()
    E.logDirty=true
end
function E.Identify(a)
    if not a.uid then
        ledger.sequence=(ledger.sequence or 0)+1
        a.uid=ledger.sequence
    end
    if a.name and (a.resolved or not a.id) then needsName[a.name]=true end
    if a.resolved then E.IndexName(a.id,a.name) end
    if a.id and not a.resolved then
        local name=C_Item.GetItemNameByID(a.id)
        if not issecretvalue(name) and name and name~="" then a.name=a.name or name end
        E.IndexName(a.id,a.name,a.variant)
    end
end

-- Unknown and ambiguous names have distinct states. A later collision
-- revokes a name-only inference, never an ID from a key or attachment.
local recheck
function E.IndexName(id,name,variant)
    if not ledger or not E.Number(id) or id==0 then return end
    if issecretvalue(name) then return end
    if not name then name=C_Item.GetItemNameByID(id) end
    if issecretvalue(name) or not name or name=="" then waiting[id]=true;return end
    waiting[id]=nil
    local old=names[name]
    if old==false then return end
    if old and (old~=id or variant and variants[name] and variants[name]~=variant) then
        names[name]=false
        ledger.ambiguous[name]=time()
    else
        names[name]=id
        if variant then variants[name]=variant end
    end
    if old~=names[name] and needsName[name] then recheck=true end
end
function E.KnownID(name) return names[name] or nil end
function E.Revisit()
    if not recheck then return end
    recheck=nil
    for _,a in ipairs(E.transactions) do
        if a.name and (not a.id or a.resolved) then
            local id=E.KnownID(a.name)
            if a.id~=id then
                a.id,a.resolved=id,id and true or nil
                E.LedgerChanged()
            end
        end
    end
end
local queued
function E.NameLoaded(id)
    if not E.Number(id) or not waiting[id] then return end
    E.IndexName(id)
    if not queued then
        queued=true
        C_Timer.After(0,function()
            queued=nil
            E.Revisit()
            if E.logDirty then ns.holdingsChanged(false,false,true) end
        end)
    end
end
function E.PruneLedger(now)
    for k,p in pairs(posts) do if p.at<now-cutoff then posts[k]=nil end end
    for name,at in pairs(ledger.ambiguous) do
        if at<now-cutoff then ledger.ambiguous[name]=nil end
    end
end
function E.InitLedger(data)
    ledger=data
    posts=data.posts or {}
    data.posts=posts
    data.ambiguous=data.ambiguous or {}
    E.PruneLedger(time())
    for name in pairs(data.ambiguous) do names[name]=false end
    for _,p in pairs(posts) do E.IndexName(p.id,p.name,p.variant) end
    for _,p in ipairs(data.holdings.auctions and data.holdings.auctions.rows or {}) do E.RememberPost(p) end
    recheck=true
end

-- Look only at already-known IDs. No name queries or bulk item loads.
local indexing
function E.IndexHistory()
    if indexing or not next(needsName) then return end
    indexing=true
    local scans=E.LocalScans()
    local latest=scans and scans.hours[#scans.hours]
    for _,fav in pairs(NativeEconomyCharacterDB.favorites or {}) do
        if E.Table(fav) and E.Table(fav.key) then E.IndexName(fav.key.itemID,fav.name,E.Variant(fav.key)) end
    end
    local sources={latest and latest.prices or {},E.OnlineItems() or {},scans and scans.searches or {}}
    local i,key=1
    local function Batch()
        local deadline=debugprofilestop()+1
        repeat
            local source=sources[i]
            if key and not source[key] then key=nil end
            key=next(source,key)
            if key then E.IndexName(key) else i=i+1 end
        until not sources[i] or debugprofilestop()>=deadline
        if sources[i] then C_Timer.After(0,Batch)
        else
            E.Revisit()
            if E.logDirty then ns.holdingsChanged(false,false,true) end
        end
    end
    Batch()
end

local function Variant(k)
    local key,token=E.CopyKey(k)
    if key and (key.itemSuffix~=0 or key.battlePetSpeciesID~=0 or key.itemLevel~=0) then return token end
    return key and "base" or nil
end
function E.RememberPost(row)
    if not row.id then return end
    local k=row.auctionID
    local p=k and posts[k]
    if p and p.id~=row.id then posts[k]=nil;p=nil;E.LedgerChanged() end
    if k and not p then
        p={id=row.id,at=time(),ask=row.buyout or row.bid}
        posts[k]=p
        E.LedgerChanged()
    end
    local name=C_Item.GetItemNameByID(row.id)
    if not issecretvalue(name) and name then row.name=name end
    if p then
        if row.kind and row.quantity and p.quantity and row.quantity<p.quantity then p.partial=true end
        p.variant=row.variant or p.variant
        p.name=row.name or p.name
        if not row.kind then
            p.observed=true
            p.active=row.quantity
            p.expires=row.expires or p.expires
            if row.quantity~=p.quantity then p.partial=true end
        end
        row.variant=row.variant or p.variant
    end
    E.IndexName(row.id,row.name,row.variant)
end
function E.Posts() return posts end
function E.Post(id) return posts[id] end
function E.Variant(key) return Variant(key) end

local submitted
function E.PostCreated(id)
    local p=submitted
    submitted=nil
    if not p or time()-p.at>15 then return end
    local prior=posts[id]
    if prior then
        if prior.id~=p.id or prior.at<p.at-2 then return end
        p.observed,p.active,p.sold=prior.observed,prior.active,prior.sold
    end
    posts[id]=p
    E.LedgerChanged()
    E.IndexName(p.id,p.name,p.variant)
end
function E.PostFailed()
    submitted=nil
end
function E.ObserveOrders()
    -- Observe Blizzard's post calls. Only the creation event binds the
    -- submitted item and native deposit calculation to an auction ID.
    local function Observe(loc,duration,n,bid,buyout)
        submitted=nil
        if not E.Enabled("wealth") or InCombatLockdown() or hasanysecretvalues(loc,duration,n,bid,buyout)
            or not E.Table(loc) or not loc:IsValid() or not E.Number(n) or n<1 then return end
        local key=AH.GetItemKeyFromItem(loc)
        local clean=E.CopyKey(key)
        if not clean then return end
        local id=clean.itemID
        local p={id=id,at=time(),ask=buyout or bid,quantity=n,variant=Variant(key),suffix=clean.itemSuffix}
        local name=C_Item.GetItemNameByID(id)
        if not issecretvalue(name) then p.name=name end
        local ok,deposit=pcall(E.NativeDeposit,id,n,loc,duration)
        if ok and E.Number(deposit) then p.deposit=deposit end
        submitted=p
    end
    for _,method in ipairs({"PostItem","ConfirmPostItem","PostCommodity","ConfirmPostCommodity"}) do
        hooksecurefunc(AH,method,Observe)
    end
end

function E.LedgerStatus()
    local buys,sales,pending,returns,unresolved=0,0,0,0,0
    for _,a in ipairs(E.transactions) do
        if not a.id then unresolved=unresolved+1 end
        if a.kind=="Bought" then buys=buys+1
        elseif a.kind=="Sold" then
            sales=sales+1
            if not a.paid then pending=pending+1 end
        elseif a.attachment then returns=returns+1 end
    end
    print(("NativeEconomy | %d purchases · %d sales (%d pending) · %d confirmed returns · %d unresolved item IDs"):format(buys,sales,pending,returns,unresolved))
end
