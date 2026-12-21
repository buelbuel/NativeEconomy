local _,ns=...
local E,AH=ns.economy,C_AuctionHouse
local ledger,posts,stock,cache
local names,variants,waiting={},{},{}
local pendingPost,collection={},{}
local needsName={}
local cutoff=90*86400
function E.LedgerChanged()
    cache=nil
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
    for id,q in pairs(stock) do if q.at<now-cutoff then stock[id]=nil end end
    for name,at in pairs(ledger.ambiguous) do
        if at<now-cutoff then ledger.ambiguous[name]=nil end
    end
    cache=nil
end
function E.InitLedger(data)
    ledger=data
    posts,stock=data.posts or {},data.stock or {}
    data.posts,data.stock=posts,stock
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

-- Retain the original denominator and offset through every split. A
-- returned fragment can be sold again without rounding its basis twice.
local function Slice(lot,offset,count)
    return {n=lot.n,used=lot.used+offset,count=count,amount=lot.amount,
        materials=lot.materials,recipe=lot.recipe,at=lot.at}
end
local function Take(q,n)
    local lots={}
    while n>0 do
        local lot=q[1]
        local part=math.min(n,lot.count or lot.n-lot.used)
        lots[#lots+1]=Slice(lot,0,part)
        lot.count=(lot.count or lot.n-lot.used)-part
        lot.used=lot.used+part
        q.count=q.count-part
        n=n-part
        if lot.count==0 then table.remove(q,1) end
    end
    return lots
end

local function Portion(amount,n,start,count)
    local per,rem=math.floor(amount/n),amount%n
    return per*count+math.floor(rem*(start+count)/n)-math.floor(rem*start/n)
end
local function Cost(p,offset,n,field)
    if not p or not p.lots or not n or not offset or offset+n>p.quantity then return end
    local total=0
    for _,lot in ipairs(p.lots) do
        if offset>=lot.count then offset=offset-lot.count
        else
            local amount=lot[field or "amount"]
            if not amount then return end
            local take=math.min(n,lot.count-offset)
            total=total+Portion(amount,lot.n,lot.used+offset,take)
            n,offset=n-take,0
            if n==0 then return total end
        end
    end
end

function E.Acquire(id,lot,suffix)
    local c=collection[id]
    if not c or time()-c.at>10 then c={count=0};collection[id]=c end
    suffix=suffix or 0
    if c.suffix and c.suffix~=suffix then c.mixed=true end
    c.suffix=suffix
    c.at,c.count=time(),c.count+(lot.count or lot.n)
    c[#c+1]=lot
end
function E.IngredientCost(id,n,old)
    local q=stock[id]
    if not q or q.count~=old or q.suffix~=0 then return end
    local offset,total=0,0
    for _,lot in ipairs(q) do
        if not lot.amount then return end
        local take=math.min(n-offset,lot.count or lot.n-lot.used)
        total=total+Portion(lot.amount,lot.n,lot.used,take)
        offset=offset+take
        if offset==n then return total end
    end
end
function E.BagEvidence(id,old,total,initial)
    local q=stock[id]
    if initial then
        if q and q.count~=total then stock[id]=nil end
        return
    end
    if q and (q.count~=old or time()-q.at>cutoff) then q=nil;stock[id]=nil end
    local c=collection[id]
    collection[id]=nil
    local p=pendingPost[id]
    if total>old then
        if c and (c.mixed or time()-c.at>10 or total-old~=c.count) then c=nil end
        if not q and not c then return end
        if not q then
            q={count=old,suffix=c.suffix}
            if old>0 then q[1]={n=old,used=0} end
        end
        if c and q.suffix==c.suffix then
            for _,lot in ipairs(c) do q[#q+1]=lot end
        else q[#q+1]={n=total-old,used=0} end
        q.count,q.at=total,time()
        stock[id]=q
    elseif total<old and q then
        local lots=Take(q,old-total)
        if p and time()-p.at<=15 and p.quantity==old-total and q.suffix==p.suffix and not p.lots then
            p.lots=lots
            pendingPost[id]=nil
            E.LedgerChanged()
        end
        if total==0 then stock[id]=nil end
    end
end
function E.ValidateStock(bags)
    for id,q in pairs(stock) do
        if bags[id]~=q.count then stock[id]=nil end
    end
end
function E.BreakStock()
    wipe(stock)
    wipe(collection)
    wipe(pendingPost)
end
local submitted
function E.PostCreated(id)
    local p=submitted
    submitted=nil
    if not p or time()-p.at>15 then return end
    local prior=posts[id]
    if prior then
        if prior.id~=p.id or prior.lots or prior.at<p.at-2 then return end
        p.observed,p.active,p.sold=prior.observed,prior.active,prior.sold
    end
    posts[id]=p
    E.LedgerChanged()
    E.IndexName(p.id,p.name,p.variant)
end
function E.PostFailed()
    if submitted then pendingPost[submitted.id]=nil end
    submitted=nil
end
function E.ObserveOrders()
    local function Collect(index,slot)
        if not E.Enabled("wealth") or not E.Number(index) or InCombatLockdown() then return end
        local b=E.inboxSlots and E.inboxSlots[index]
        if not b or not b.id or not b.quantity or b.taken then return end
        if issecretvalue(slot) or slot and not E.Number(slot) then return end
        local item,quantity=b.id,0
        for i=slot or 1,slot or ATTACHMENTS_MAX_RECEIVE do
            local _,id,_,n=GetInboxItem(index,i)
            if hasanysecretvalues(id,n) then return end
            if id then
                if id~=item or not E.Number(n) then return end
                quantity=quantity+n
            end
        end
        if quantity==0 then return end
        if b.attachment then
            local p=posts[b.auctionID]
            if not p or not p.lots or p.restored or p.returned~=quantity or p.id~=item then return end
            -- Returns are the tail of the posting, even if the sale
            -- invoice comes later. Do not allocate an overlapping slice.
            local skip=p.quantity-quantity
            if skip<(p.sold or 0) then return end
            for _,lot in ipairs(p.lots) do
                if skip<lot.count then
                    E.Acquire(item,Slice(lot,skip,lot.count-skip),p.suffix)
                    skip=0
                else skip=skip-lot.count end
            end
            p.restored=true
        else
            if not b.amount or not b.attached or quantity>b.attached or b.attached>b.quantity then return end
            local kind,_,_,bid=GetInboxInvoiceInfo(index)
            if hasanysecretvalues(kind,bid) or kind~="buyer" or bid~=b.amount then return end
            E.Acquire(item,{n=b.quantity,count=quantity,used=b.quantity-b.attached,amount=b.amount},b.suffix)
        end
        b.taken=true
    end
    hooksecurefunc("TakeInboxItem",Collect)
    hooksecurefunc("AutoLootMailItem",function(index) Collect(index) end)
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
        submitted,pendingPost[id]=p,p
    end
    for _,method in ipairs({"PostItem","ConfirmPostItem","PostCommodity","ConfirmPostCommodity"}) do
        hooksecurefunc(AH,method,Observe)
    end
end

-- A seller letter has no auction ID. Only estimate a link when one
-- observed posting fits the identity, price, quantity and time window.
-- A competing post, even one without a known cost, makes it ambiguous.
local function Candidate(a,offers)
    if not a.id or not a.quantity or not a.gross or not a.invoiced then return end
    local stamp=a.sent or a.at
    local match
    for _,p in ipairs(offers[a.id] or {}) do
        if p.at<=stamp+10 and p.at>=stamp-26*3600 and (not p.quantity or p.quantity>=a.quantity)
            and (not p.ask or p.ask*a.quantity==a.gross or p.ask==a.gross) then
            if match then return end
            match=p
        end
    end
    if match and match.lots and match.ask and match.ask*a.quantity==a.gross then return match end
end
local function MoneyRow(a,used,offers,returned)
    local r={at=a.settled or a.at}
    local p=posts[a.auctionID]
    if a.kind=="Sold" and not a.auctionID then
        p=Candidate(a,offers)
        if p and returned[p] and not p.returned then p=nil end
        r.inferred=p~=nil
    end
    if p and (p.id~=a.id or a.variant and p.variant and a.variant~=p.variant) then p=nil end
    if a.kind=="Sold" then
        local offset=p and (used[p] or 0)
        if p and not a.notice then used[p]=a.quantity and offset+a.quantity or math.huge end
        r.net=a.netSale
        r.status=a.collected and "Collected" or a.paid and "Settled" or a.invoiced and "Pending" or "Await invoice"
        if (not a.resolved or r.inferred) and p and p.lots and a.quantity
            and offset+a.quantity<=p.quantity-(p.returned or 0) then
            r.cost=Cost(p,offset,a.quantity)
            r.materials=Cost(p,offset,a.quantity,"materials")
            r.estimate=r.cost~=nil
            if r.materials and r.net then r.craftMargin=r.net-r.materials end
            if not a.paid and r.cost then
                local net=r.net or p.ask and E.SaleNet(p.ask*a.quantity)
                if net then r.margin=net-r.cost end
            end
        end
        if not a.paid then r.reason="Waiting for a payable seller invoice."
        elseif not r.net then r.reason="Missing gross and cut, or payout and returned deposit."
        elseif r.cost==nil then
            r.reason=not a.id and "No unique item ID. Purchase origin unknown."
                or not a.quantity and "Sale quantity unknown."
                or not p and "No verified posting linked to this sale."
                or "Missing purchase or ingredient cost for this stock."
        else r.profit=r.net-r.cost end
    elseif a.kind=="Bought" then
        r.cost=a.amount
        r.status=a.collected and "Collected" or a.invoiced and "Invoiced" or "Purchased"
        if not r.cost then r.reason="Waiting for the buyer invoice total." end
    else
        r.status=a.attachment and "Returned" or "Unverified"
        r.lost=a.attachment and a.lost or nil
        if not r.lost then r.reason="No confirmed full-lot deposit available." end
    end
    return r
end
function E.Finances()
    if cache then return cache end
    local used,offers,returned={},{},{}
    for _,p in pairs(posts) do
        local list=offers[p.id] or {}
        offers[p.id]=list
        list[#list+1]=p
    end
    cache={}
    for _,a in ipairs(E.transactions) do
        local p=posts[a.auctionID]
        if p and (a.kind=="Expired" or a.kind=="Cancelled") then returned[p]=true end
    end
    for _,a in ipairs(E.transactions) do cache[a]=MoneyRow(a,used,offers,returned) end
    return cache
end
function E.LedgerStatus()
    local stats=E.Finances()
    local noPost,noChain=0,0
    local purchases,sales,pending,net,noID,noCost,matched,loss,missing,est=0,0,0,0,0,0,0,0,0,0
    for _,a in ipairs(E.transactions) do
        local r=stats[a]
        if not a.id then noID=noID+1 end
        if a.kind=="Bought" then
            purchases=purchases+1
            if not r.cost then missing=missing+1 end
        elseif a.kind=="Sold" then
            sales=sales+1
            if not a.paid then pending=pending+1 elseif r.net then net=net+1 end
            if not r.cost then
                noCost=noCost+1
                if not a.auctionID then noPost=noPost+1 else noChain=noChain+1 end
            end
            if r.profit then
                matched=matched+1
                if r.profit<0 then loss=loss+1 end
                if r.estimate then est=est+1 end
            end
        end
    end
    print(("NativeEconomy | %d purchases (%d missing total) · %d sales · %d pending · %d settled · %d verified net"):format(purchases,missing,sales,pending,sales-pending,net))
    print(("NativeEconomy | %d unresolved IDs · %d unknown costs · %d matched (%d losses, %d estimated) · %d settled missing fee details"):format(noID,noCost,matched,loss,est,sales-pending-net))
    if noCost>0 then print(("NativeEconomy | Missing basis · %d without auction ID · %d missing stock or quantity evidence"):format(noPost,noChain)) end
end
