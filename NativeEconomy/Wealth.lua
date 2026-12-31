local _,ns=...
local GameTooltip=ns.economy.Tooltip()
local E=ns.economy
local db,history,market,window,bankOpen,auctionOpen,scanTimer
local lastBag=NUM_TOTAL_BAG_FRAMES
local bags,contents,dirtyBags,delta={},{},{},{}
local dirty,queued={},false
local expiryTimer,expiryAt
local valuation={}
local initialGold,mailOpen,mailQueued
local function ReadBag(id,out,bound,required)
    if not E.Number(id) then return false end
    local slots=C_Container.GetContainerNumSlots(id)
    if not E.Number(slots) or (required and slots==0) then return false end
    local occupied=0
    for slot=1,slots do
        local info=C_Container.GetContainerItemInfo(id,slot)
        if issecretvalue(info) then return false end
        if info then
            occupied=occupied+1
            if not E.Table(info) or not E.Number(info.itemID) or info.itemID==0
                or not E.Number(info.stackCount) or info.stackCount==0
                or issecretvalue(info.isBound) or type(info.isBound)~="boolean" then return false end
            if bound and (issecretvalue(info.isLocked) or info.isLocked) then return false end
            local dest=out
            if info.isBound then dest=bound end
            if dest then dest[info.itemID]=(dest[info.itemID] or 0)+info.stackCount end
        end
    end
    if slots>0 and C_Container.GetContainerNumFreeSlots then
        local free=C_Container.GetContainerNumFreeSlots(id)
        if not E.Number(free) or occupied+free~=slots then return false end
    end
    return true
end

-- Merge all changed bags before invalidating prices. Moving stacks between
-- bags or sorting the backpack does not change the character's holdings.
local function ScanBags()
    local changed
    for id in pairs(dirtyBags) do
        local items={}
        local complete=ReadBag(id,items)
        -- Never keep a stale source stack while counting its destination.
        -- Retry unreadable containers on the next native bag update.
        if contents[id] then
            for item,n in pairs(contents[id]) do delta[item]=(delta[item] or 0)-n end
        end
        if complete then
            for item,n in pairs(items) do delta[item]=(delta[item] or 0)+n end
            contents[id]=items
            dirtyBags[id]=nil
        else
            contents[id]=nil
        end
    end
    local incomplete=next(dirtyBags)~=nil
    if valuation.bagIncomplete~=incomplete then
        valuation.bagIncomplete=incomplete
        changed=true
    end
    for item,n in pairs(delta) do
        if n~=0 then
            local total=(bags[item] or 0)+n
            E.IndexName(item)
            bags[item]=total>0 and total or nil
            valuation.bag=nil
            changed=true
        end
    end
    wipe(delta)
    return changed
end
local function Same(a,b)
    if not a then return false end
    for id,n in pairs(a) do if b[id]~=n then return false end end
    for id in pairs(b) do if not a[id] then return false end end
    return true
end
-- Forever's bank frame uses the tab's container ID, including the base
-- tab. GetItemCount(includeBank) cannot identify bound stacks or prove
-- that a closed bank's contents are loaded.
local function ReadBank(items,bound)
    local kind=Enum.BankType and Enum.BankType.Character
    if not kind or not C_Bank or not C_Bank.CanViewBank(kind) then return end
    local tabs=C_Bank.FetchPurchasedBankTabData(kind)
    if not E.Table(tabs) or #tabs==0 then return end
    local purchased=C_Bank.FetchNumPurchasedBankTabs(kind)
    if not E.Number(purchased) or #tabs<purchased then return end
    local bagsInBank=C_Bank.ShouldUsePlayerBagsInBank()
    local seen={}
    for i,tab in ipairs(tabs) do
        local id=E.Table(tab) and tab.ID
        if not E.Number(id) or id<=lastBag or seen[id] then return end
        if Enum.BagIndex and Enum.BagIndex.AccountBankTab_1 and id>=Enum.BagIndex.AccountBankTab_1 then return end
        seen[id]=true
        if not ReadBag(id,items,bound,i==1 or not bagsInBank) then return end
    end
    return true
end
local function ScanBank()
    if not bankOpen then return end
    local items,bound={},{}
    if not ReadBank(items,bound) then
        db.bankIncomplete=true
        valuation.bank=nil
        return
    end
    if db.bankIncomplete or not db.bank or not Same(db.bank.items,items) then valuation.bank=nil end
    db.bank={items=items,bound=next(bound) and bound or nil,at=time()}
    db.bankIncomplete=nil
    return true
end
function E.BankQuantity(bank,id)
    if bank then return (bank.items[id] or 0)+(bank.bound and bank.bound[id] or 0) end
end
-- Batch changes while the AH is open. A native update cancels this read.
-- A throttled request waits for the native ready event, never a retry loop.
local postTimer,waiting,posted
local function ClearPosts()
    if postTimer then postTimer:Cancel() end
    postTimer,waiting,posted=nil,nil,nil
end
local function RefreshOwned()
    postTimer=nil
    if not auctionOpen or not E.Enabled("wealth") then return end
    local ready=not InCombatLockdown() and C_AuctionHouse.IsThrottledMessageSystemReady()
    if issecretvalue(ready) or not ready then
        waiting=true
        db.ahIncomplete="Owned refresh waiting for combat or AH throttle"
        return
    end
    waiting=nil
    C_AuctionHouse.QueryOwnedAuctions({})
end
local function RequestOwned()
    if not auctionOpen then return end
    if postTimer then postTimer:Cancel() end
    postTimer=C_Timer.NewTimer(0.5,RefreshOwned)
end

local function OwnedRow(a,now)
    if not E.Table(a) or issecretvalue(a.status) then return nil,"unreadable row" end
    local sold=a.status==Enum.AuctionStatus.Sold
    if not sold and a.status~=Enum.AuctionStatus.Active then return nil,"unknown auction status" end
    local id=E.Table(a.itemKey) and a.itemKey.itemID
    if (not E.Number(id) or id==0) and not issecretvalue(a.itemLink) and type(a.itemLink)=="string" then
        id=tonumber(a.itemLink:match("item:(%d+)"))
    end
    if not E.Number(id) or id==0 then return nil,"missing item ID" end
    local quantity=E.Number(a.quantity) and a.quantity>0 and a.quantity or nil
    if not quantity and not sold then return nil,"invalid quantity" end
    local row={id=id,quantity=quantity,variant=E.Variant(a.itemKey),
        auctionID=E.Number(a.auctionID) and a.auctionID>0 and a.auctionID or nil,
        expires=E.Number(a.timeLeftSeconds) and now+a.timeLeftSeconds or nil}
    if sold then
        -- Forever's AuctionsBuyout cell displays buyoutAmount as Incoming
        -- Amount only on a native Sold row, with timeLeftSeconds to delivery.
        row.kind,row.at="Sold",now
        if E.Number(a.buyoutAmount) and a.buyoutAmount>0 then row.amount=a.buyoutAmount end
    else
        if E.Number(a.buyoutAmount) and a.buyoutAmount>0 then row.buyout=a.buyoutAmount end
        if E.Number(a.bidAmount) and a.bidAmount>0 then row.bid=a.bidAmount end
    end
    return row
end

local function ScanAuctions()
    local AH=C_AuctionHouse
    local full=AH.HasFullOwnedAuctionResults()
    if issecretvalue(full) or type(full)~="boolean" then db.ahIncomplete="Owned results unavailable"; return end
    local count=AH.GetNumOwnedAuctions()
    if not E.Number(count) or count~=math.floor(count) then db.ahIncomplete="Owned count unavailable"; return end
    if not full then
        db.ahIncomplete=count==0 and "Empty owned list still loading" or "Partial owned results"
        return
    end
    if not auctionOpen and count==0 and not (AuctionHouseFrame and AuctionHouseFrame:IsShown()) then return end
    local now=time()
    local ah,sold={rows={},at=now},{}
    local bad,reason=0,nil
    -- The native AllAuctionsList is indexed, including duplicate IDs.
    for i=1,count do
        local row,err=OwnedRow(AH.GetOwnedAuctionInfo(i),now)
        if row then
            local list=row.kind and sold or ah.rows
            list[#list+1]=row
            local id=row.auctionID
            if posted and id and posted[id] then
                -- The owned response may arrive before the source bag event.
                -- Re-read the stack before valuing both locations.
                for bag=0,lastBag do dirtyBags[bag]=true end
                posted[id]=nil
            end
        else
            bad=bad+1
            reason=reason or ("row "..i.." "..err)
        end
    end
    if bad>0 then reason=reason.." ("..bad.." skipped)" end
    if count>0 and bad==count then db.ahIncomplete=reason;return end
    for _,row in ipairs(ah.rows) do E.RememberPost(row) end
    for _,row in ipairs(sold) do E.RememberPost(row) end
    if not posted or not next(posted) then ClearPosts()
    else reason=reason or "Posted ID absent from owned list" end
    -- Most owned refreshes change only the active listings. Compare the
    -- indexed lots before walking history or rebuilding matching buckets.
    local same=#sold==#E.sales
    if same then
        for i,a in ipairs(sold) do
            local prior=E.sales[i]
            if prior.id~=a.id or prior.auctionID~=a.auctionID or prior.quantity~=a.quantity
                or prior.amount~=a.amount or prior.expires~=a.expires or prior.notice then
                same=false
                break
            end
        end
    end
    if not same then E.AcceptSales(sold,now,db.mail) end
    if bad==0 then E.ReconcileOwned(db,ah) end
    db.auctions,db.ahIncomplete=ah,reason
end

local function AuctionProblem()
    local ah=db.auctions
    if db.ahIncomplete then return db.ahIncomplete end
    if not ah then return "Open Blizzard’s Auctions tab" end
    if ah.uncertain then return ah.uncertain end
    if ah.held then return "Possible invoice or return overlap" end
    for _,r in pairs(db.returning or {}) do
        if not r.superseded then return "Return pending · check mailbox" end
    end
    for _,a in ipairs(E.sales) do
        if not a.amount or not a.quantity then return "Incomplete sale details for item "..a.id end
    end
end

local function MailIncomplete(now)
    local mail=db.mail
    return db.mailIncomplete or not mail or mail.partial or (mail.expires and mail.expires<=now)
end

function E.OwnedStatus()
    local ah,now=db.auctions,time()
    local active,sold=0,0
    if ah then
        for _,a in ipairs(ah.rows) do if not a.expires or a.expires>now then active=active+1 end end
        for _,a in ipairs(E.sales) do if not a.expires or a.expires>now then sold=sold+1 end end
    end
    return (ah and (active.." active, "..sold.." sold · "..E.CacheTime(ah)) or "No owned results")
        .." · "..(AuctionProblem() or "Complete").." · Mail "..E.CacheTime(db.mail)..(MailIncomplete(now) and " (incomplete)" or "")
end

function E.Holdings()
    return E.Enabled("wealth") and bags or nil,db.bank,db.auctions
end

function E.CacheTime(cache)
    return cache and date("%d.%m %H:%M",cache.at) or "Not visited"
end

function E.AuctionStatus()
    local ah,mail=db.auctions,db.mail
    local refresh=AuctionProblem()
    local status="AH · "..E.CacheTime(ah)..(refresh and " · "..refresh or "")
    local proceeds
    if db.mailIncomplete or (mail and mail.expires and mail.expires<=time()) then
        proceeds="Check inbox"
    elseif mail then
        proceeds="Proceeds "..E.Money(mail.pending,true)..(mail.partial and " (partial)" or "")
    end
    return status.."\nMailbox · "..E.CacheTime(mail)..(proceeds and " · "..proceeds or "")
end

local function Value(items,location,missingItems)
    local sum,unknown=0,0
    local basis={}
    if not items then return 0,0,basis end
    for id,n in pairs(items) do
        local p,at,_,lastKnown,daily=E.PriceInfo(id)
        if p then
            sum=sum+p*n
            E.IncludePrice(basis,at,lastKnown,daily)
        else
            unknown=unknown+n
            if missingItems then
                missingItems[#missingItems+1]={id=id,count=n,location=location}
            end
        end
    end
    return sum,unknown,basis
end

-- Only rebuild the auction quantities when a holding changes or expires.
local function AuctionTotals(t,now)
    local ah,mail=db.auctions,db.mail
    local items,returns={},{}
    local matched=0
    t.expired,t.expires,t.pending,t.returned,t.purchased=0,math.huge,0,0,0
    t.bought=nil
    t.uncertainReturn,t.unverifiedSale,t.incoming=nil,nil,0
    t.mailExpired=mail and mail.expires and mail.expires<=now
    if ah then
        for _,a in ipairs(ah.rows) do
            if a.expires and a.expires<=now then t.expired=t.expired+1
            else
                items[a.id]=(items[a.id] or 0)+a.quantity
                if a.expires then t.expires=math.min(t.expires,a.expires) end
            end
        end
        for _,a in ipairs(E.sales) do
            if not a.amount or not a.quantity then t.unverifiedSale=true end
            if a.invoiced and a.amount then matched=matched+a.amount end
            local deadline=a.expires
            if not deadline and a.amount and a.at and not a.invoiced then
                -- There is no delivery countdown. Bound the cache lifetime,
                -- and stop trusting this balance after a later inbox check.
                t.unverifiedSale=true
                if not mail or mail.at<=a.at then deadline=a.at+3600 end
            end
            -- Delivery alone does not collect gold. Keep a confirmed
            -- balance until the inbox is checked or the letter ages out.
            if a.expires and now>=a.expires and not a.invoiced and not db.mailIncomplete
                and (not mail or mail.at<a.expires) then
                deadline=a.expires+30*86400
                t.unverifiedSale=true
            end
            if deadline and deadline>now then
                t.expires=math.min(t.expires,deadline)
                if a.amount and not a.invoiced then t.incoming=t.incoming+a.amount end
            elseif not a.invoiced then t.unverifiedSale=true end
        end
        if ah.held then
            for id,n in pairs(ah.held) do
                local left=(items[id] or 0)-n
                items[id]=left>0 and left or nil
            end
        end
    end
    if not db.mailIncomplete then
        if mail and not t.mailExpired then
            -- Temporary invoices can describe incoming rows without IDs.
            -- Credit only the non-overlapping balance when identity is unclear.
            t.pending=mail.pending
            local overlap=math.max(0,(mail.delayed or 0)-matched)+(mail.possibleOverlap or 0)
            if overlap>0 and t.incoming>0 then
                t.incoming=math.max(0,t.incoming-overlap)
                t.unverifiedSale=true
            end
            if mail.expires then t.expires=math.min(t.expires,mail.expires) end
            for id,n in pairs(mail.returns) do returns[id]=n end
            t.bought=mail.bought
        end
        -- Confirmed orders since the last complete inbox replace spent
        -- gold at market value. Never mutate the verified mail snapshot.
        if #E.purchases>0 then
            local bought={}
            if t.bought then for id,n in pairs(t.bought) do bought[id]=n end end
            for _,a in ipairs(E.purchases) do
                local deadline=a.at+30*86400
                if deadline>now then
                    bought[a.id]=(bought[a.id] or 0)+a.quantity
                    t.expires=math.min(t.expires,deadline)
                end
            end
            t.bought=bought
        end
        if t.bought then
            for id,n in pairs(t.bought) do
                items[id]=(items[id] or 0)+n
                t.purchased=t.purchased+n
            end
        end
        for _,r in pairs(db.returning or {}) do
            if not r.superseded then t.uncertainReturn=true;break end
        end
    end
    t.pending=t.pending+t.incoming
    for id,n in pairs(returns) do
        items[id]=(items[id] or 0)+n
        t.returned=t.returned+n
    end
    t.returns=returns
    if not Same(t.auctions,items) then t.auctions,t.ah=items,nil end
end

-- Use the same reconciled listings and returns as net worth. The item
-- inspector counts all owned copies, including bound ones at market price.
function E.OwnedQuantity(id)
    local count
    if InCombatLockdown() then
        if E.Enabled("wealth") and valuation.bag then count=bags[id] or 0 end
    else
        count=C_Item.GetItemCount(id,false,false,false)
    end
    if not E.Number(count) then count=nil end
    local stored=not db.bankIncomplete and E.BankQuantity(db.bank,id) or nil
    local now=time()
    if not valuation.expires or now>=valuation.expires then AuctionTotals(valuation,now) end
    local returned=valuation.returns[id] or 0
    local purchased=valuation.bought and valuation.bought[id] or 0
    local listed=db.auctions and ((valuation.auctions[id] or 0)-returned-purchased)
    local total=(count or stored or listed or returned+purchased>0) and ((count or 0)+(stored or 0)+(listed or 0)+returned+purchased)
    return total,count,stored,listed,returned,purchased
end

function E.OwnedTooltip(owner)
    local id=owner:GetParent().itemID
    local total,count,stored,listed,returned,purchased=E.OwnedQuantity(id)
    local price=E.Price(id)
    local bank,auctions=db.bank,db.auctions
    GameTooltip:SetOwner(owner,"ANCHOR_TOP")
    GameTooltip:SetText((E.ItemInfo(id)))
    GameTooltip:AddDoubleLine(InCombatLockdown() and "Cached unbound inventory" or "Inventory",tostring(count or "—"),1,1,1,unpack(E.colors.inventory))
    GameTooltip:AddDoubleLine("Bank · "..E.CacheTime(bank),tostring(stored or "—"),1,1,1,unpack(E.colors.bank))
    GameTooltip:AddDoubleLine("Auctions · "..E.CacheTime(auctions),tostring(listed or "—"),1,1,1,unpack(E.colors.auctions))
    if returned>0 then GameTooltip:AddDoubleLine("Auction returns",tostring(returned),1,1,1,unpack(E.colors.auctions)) end
    if purchased>0 then GameTooltip:AddDoubleLine("Uncollected purchases",tostring(purchased),1,1,1,unpack(E.colors.auctions)) end
    GameTooltip:AddDoubleLine("Known total",tostring(total or "—"))
    GameTooltip:AddDoubleLine("Price per unit",E.Money(price),1,1,1,unpack(E.colors.gold))
    if price then GameTooltip:AddLine(E.PriceStatus(id),.85,.78,.64) end
    GameTooltip:AddDoubleLine("Owned value",E.Money(total and price and total*price),1,1,1,unpack(E.colors.inventory))
    if E.Enabled("selling") and E.Enabled("wealth") and not InCombatLockdown() then
        local n,_,_,bound=E.StockListing(id)
        if bags[id] or stored and stored>0 then E.AddSelling(GameTooltip,id,n,price,nil,nil,nil,bound) end
    end
    GameTooltip:AddLine(InCombatLockdown() and "Cached holdings · bound bag items excluded" or
        "Market estimate includes bound items. Sold items are excluded.",0.7,0.7,0.7,true)
    local now=time()
    if not E.Enabled("wealth") or not count or not bank or not auctions or db.bankIncomplete or db.ahIncomplete
        or MailIncomplete(now) or valuation.uncertainReturn or valuation.unverifiedSale
        or now-bank.at>=3600 or now-auctions.at>=3600
        or (now-db.mail.at>=3600 and (returned+purchased)>0)
        or valuation.expired>0 or auctions.uncertain
        or (auctions.held and auctions.held[id]) then
        GameTooltip:AddLine("Partial holdings · check your bank, auctions and mail.",1,0.7,0.3,true)
    end
    GameTooltip:Show()
end

local function Totals(now)
    local gold=GetMoney()
    if not E.Number(gold) and InCombatLockdown() then gold=valuation.gold or initialGold end
    if not E.Number(gold) then return end
    local loaded=E.HasPrices()
    local t=valuation
    if not t.bag then t.bag,t.bagMissing,t.bagBasis=Value(bags) end
    if not t.bank then t.bank,t.bankMissing,t.bankBasis=Value(not db.bankIncomplete and db.bank and db.bank.items) end
    if not t.expires or now>=t.expires then AuctionTotals(t,now) end
    if not t.ah then t.ah,t.ahMissing,t.ahBasis=Value(t.auctions) end
    t.basis={}
    for _,info in ipairs({t.bagBasis,t.bankBasis,t.ahBasis}) do
        E.IncludePrice(t.basis,info.oldest,info.lastKnown,info.daily)
    end
    t.gold,t.net=gold,gold+t.bag+t.bank+t.ah+t.pending
    local unknown=t.bagMissing+t.bankMissing+t.ahMissing
    local bank=db.bank and now-db.bank.at<3600
    local ah=db.auctions and now-db.auctions.at<3600
    local mail=db.mail and now-db.mail.at<3600
    -- Warnings also depend on scan and reconciliation flags that can
    -- change without changing any quantities or snapshot ages.
    t.mailFresh,t.bankFresh,t.ahFresh,t.unknown=mail,bank,ah,unknown
    local notes={}
    if not loaded then notes[#notes+1]="No market prices"
    elseif t.basis.lastKnown then notes[#notes+1]="Includes last-known prices" end
    -- Keep the warning in recorded history. Live pricing has its own footer.
    t.firstDetail=#notes+1
    if t.bagIncomplete then notes[#notes+1]="Incomplete inventory scan" end
    if unknown>0 then notes[#notes+1]=unknown.." unpriced units" end
    if not db.bank then notes[#notes+1]="Bank not visited"
    elseif not bank then notes[#notes+1]="Bank cache older than 1h" end
    if not db.auctions then notes[#notes+1]="AH not visited"
    elseif not ah then notes[#notes+1]="AH cache older than 1h" end
    if db.bankIncomplete then notes[#notes+1]="Incomplete bank scan" end
    if db.ahIncomplete or (db.auctions and (db.auctions.uncertain or db.auctions.held)) then
        notes[#notes+1]="Uncertain listings · refresh owned auctions"
    end
    if not db.mail then notes[#notes+1]="Mailbox not checked" end
    if t.unverifiedSale then notes[#notes+1]="Sale awaiting mailbox confirmation" end
    if db.mailIncomplete or t.mailExpired or t.uncertainReturn or (db.mail and db.mail.partial) then
        notes[#notes+1]="Incomplete auction mail · check inbox"
    elseif not mail and (t.pending>0 or t.returned+t.purchased>0) then notes[#notes+1]="Check auction mail" end
    if t.expired>0 then notes[#notes+1]=t.expired.." expired cached auctions" end
    t.notes,t.reason,t.complete=notes,table.concat(notes,"; "),#notes==0
    return t
end

-- A genuinely empty category is worth zero. If every held unit lacks
-- a quote, show the unknown value even when other items have prices.
local function AssetValue(t,key)
    if key=="gold" then return t.gold end
    if not E.HasPrices() then return end
    local amount=t[key]
    if not amount or (amount==0 and t[key.."Missing"]>0) then return end
    if key=="bag" and t.bagIncomplete and amount==0 then return end
    if key=="bank" and (not db.bank or db.bankIncomplete) then return end
    if key=="ah" and not db.auctions and t.returned+t.purchased==0 then return end
    return amount
end
-- Mark interrupted intervals for lighter connectors. Keep the actual
-- balances on either side, including unchanged values after resuming.
local pruneDay,tracking
local function Save(t,now)
    local net=(E.HasPrices() or t.pending>0) and t.net or nil
    local previous=history[#history]
    local linked=tracking and previous and previous.at<=now and previous.market==market
    local bag,bank,ah=AssetValue(t,"bag"),AssetValue(t,"bank"),AssetValue(t,"ah")
    if linked and math.floor(previous.at/900)==math.floor(now/900)
        and previous.gold==t.gold and previous.net==net and previous.reason==t.reason
        and previous.bag==bag and previous.bank==bank and previous.ah==ah and previous.pending==t.pending then return end
    history[#history+1]={at=now,gold=t.gold,net=net,partial=not t.complete,market=market,reason=t.reason,
        bag=bag,bank=bank,ah=ah,pending=t.pending,linked=linked or false}
    tracking=true
    local day=math.floor(now/86400)
    if pruneDay~=day then
        if pruneDay then E.PruneTransactions(now) end
        pruneDay=day
        local first=1
        while history[first] and history[first].at<now-90*86400 do first=first+1 end
        if first>1 then
            local gold,net
            for i=first-1,1,-1 do
                local p=history[i]
                if not gold and p.gold then gold=i end
                if not net and p.net and p.market==market then net=i end
                if gold and net then break end
            end
            local kept=0
            for i=1,#history do
                if i>=first or i==gold or i==net then kept=kept+1;history[kept]=history[i] end
            end
            for i=#history,kept+1,-1 do history[i]=nil end
        end
    end
    return true
end
local function Render(t,now,redraw)
    local f=window
    local loaded=E.HasPrices()
    E.Value(f.net, (loaded or t.pending>0) and t.net, E.colors.net)
    for _,row in ipairs(f.assets) do
        local v=AssetValue(t,row.key)
        if row.key=="ah" and t.pending>0 then v=(v or 0)+t.pending end
        E.Value(row.value, v, row.color)
    end
    f.valuation=t
    local notes=t.notes
    local count=#notes-t.firstDetail+1
    local status=notes[t.firstDetail] or (loaded and "All tracked assets priced" or "Valuation details")
    if count>1 then status=status.." +"..(count-1) end
    f.coverage:SetText(status.."  (?)")
    f.coverage:SetTextColor(unpack(E.colors.missing))
    f.status:SetText(E.EstimateNote(t.basis))
    if not redraw then return end
    local period=f.plot.days
    local start=now-period*86400
    f.plot:Draw(f.series,start,now,history,market)
end
local Queue
-- Exact one-shot deadlines replace the old periodic wealth sampler.
local function OnExpiry()
    expiryTimer,expiryAt=nil,nil
    Queue("auctions")
end
local function ScheduleExpiry(t,now)
    local deadline=t.expires
    if t.bankFresh then deadline=math.min(deadline,db.bank.at+3600) end
    if t.ahFresh then deadline=math.min(deadline,db.auctions.at+3600) end
    if t.mailFresh and (t.returned+t.purchased>0 or t.pending>0) then deadline=math.min(deadline,db.mail.at+3600) end
    if deadline==expiryAt then return end
    if expiryTimer then expiryTimer:Cancel();expiryTimer=nil end
    expiryAt=deadline
    if deadline<math.huge then expiryTimer=C_Timer.NewTimer(math.max(0,deadline-now),OnExpiry) end
end
local function Flush()
    queued=false
    if InCombatLockdown() then tracking=nil end
    if not db or not E.Enabled("wealth") or InCombatLockdown() then return end
    local carried=next(dirtyBags)
    local items=(carried and ScanBags()) or dirty.items
    if dirty.bank then items=ScanBank() or items end
    local auctions=dirty.auctions
    wipe(dirty)
    local now=time()
    local t=Totals(now)
    if not t then tracking=nil end
    local changed=t and Save(t,now)
    E.Revisit()
    if carried or items or auctions or E.logDirty then ns.holdingsChanged(items,auctions,E.logDirty) end
    E.logDirty=nil
    if not t then return end
    ScheduleExpiry(t,now)
    if window and window:IsVisible() then Render(t,now,changed) end
end
Queue=function(key)
    if not db or not E.Enabled("wealth") then return end
    if InCombatLockdown() then tracking=nil end
    dirty[key or "sample"]=true
    if queued or InCombatLockdown() then return end
    queued=true
    C_Timer.After(0.5,Flush)
end
local function AuctionDetails(t)
    GameTooltip:AddDoubleLine("Pending proceeds",E.Money(t.pending),1,1,1,unpack(E.colors.auctions))
    if t.incoming>0 then GameTooltip:AddDoubleLine("Incoming from AH",E.Money(t.incoming)) end
    local value,missing=Value(t.returns)
    GameTooltip:AddDoubleLine("Returned units",tostring(t.returned))
    if t.returned>0 then
        GameTooltip:AddDoubleLine("Returned value",E.Money(missing==0 and value))
        local shown=0
        for id,n in pairs(t.returns) do
            shown=shown+1
            if shown>5 then GameTooltip:AddLine("…"); break end
            GameTooltip:AddDoubleLine(E.ItemInfo(id),tostring(n),0.8,0.8,0.8,unpack(E.colors.auctions))
        end
    end
    if t.purchased>0 then
        GameTooltip:AddDoubleLine("Uncollected purchases",tostring(t.purchased))
        local amount,unknown=Value(t.bought)
        GameTooltip:AddDoubleLine("Purchase market value",E.Money(unknown==0 and amount))
    end
    GameTooltip:AddDoubleLine("Mailbox checked",E.CacheTime(db.mail))
    if db.returning and not db.mailIncomplete then
        if t.uncertainReturn then GameTooltip:AddLine("Return pending · quantity unconfirmed") end
    end
    if db.ahIncomplete or (db.auctions and (db.auctions.held or db.auctions.uncertain)) then
        GameTooltip:AddLine("Check owned auctions for uncertain listings",1,0.7,0.3)
    end
    if t.unverifiedSale then GameTooltip:AddLine("Check the mailbox for sale proceeds",1,0.7,0.3) end
    if MailIncomplete(time()) or t.uncertainReturn then GameTooltip:AddLine("Mailbox needs verification",1,0.7,0.3) end
end
local function AssetTooltip(owner)
    local t,key=window.valuation,owner.key
    if not t then return end
    local cache=key=="bank" and db.bank or key=="ah" and db.auctions or nil
    local value=AssetValue(t,key)
    if key=="ah" and t.pending>0 then value=(value or 0)+t.pending end
    GameTooltip:SetOwner(owner,"ANCHOR_TOP")
    GameTooltip:SetText(owner.title)
    if key=="gold" then
        GameTooltip:AddDoubleLine("On hand",E.Money(value))
        GameTooltip:AddDoubleLine("Pending in Auctions",E.Money(t.pending))
        if initialGold then GameTooltip:AddDoubleLine("Since login",E.Signed(value-initialGold)) end
    elseif key=="bank" and not cache then
        GameTooltip:AddLine("Visit the bank to cache items.")
    else
        if key~="bag" then GameTooltip:AddDoubleLine("Last checked",E.CacheTime(cache)) end
        if key=="ah" then AuctionDetails(t) end
        if key=="bank" and db.bankIncomplete then
            GameTooltip:AddLine("Last scan incomplete. Cached items excluded until verified.",1,0.7,0.3,true)
            GameTooltip:Show()
            return
        end
        if key=="bank" and cache.bound then
            local bound=0
            for _,n in pairs(cache.bound) do bound=bound+n end
            GameTooltip:AddDoubleLine("Bound units excluded",tostring(bound))
        end
        local items=key=="bag" and bags or key=="ah" and t.auctions or cache.items
        local units,kinds=0,0
        -- Only keep the five largest contributions, and only while hovered.
        local top={}
        for id,n in pairs(items) do
            units,kinds=units+n,kinds+1
            local price,_,_,lastKnown=E.PriceInfo(id)
            if price then
                local amount=price*n
                local pos=#top+1
                while pos>1 and top[pos-1].amount<amount do pos=pos-1 end
                if pos<=5 then
                    top[5]=nil
                    table.insert(top,pos,{id=id,n=n,amount=amount,lastKnown=lastKnown})
                end
            end
        end
        GameTooltip:AddDoubleLine("Items / units",kinds.." / "..units)
        GameTooltip:AddDoubleLine("Unpriced units",tostring(t[key.."Missing"]))
        GameTooltip:AddDoubleLine(key=="ah" and "Listings and mailed items" or "Market value",E.Money(AssetValue(t,key)))
        local basis=t[key.."Basis"]
        if basis and basis.oldest then GameTooltip:AddLine(E.EstimateNote(basis),.85,.78,.64) end
        for _,item in ipairs(top) do
            GameTooltip:AddDoubleLine(E.ItemInfo(item.id).." ×"..item.n,(item.lastKnown and "~" or "")..E.Money(item.amount),1,1,1,unpack(E.colors.gold))
        end
        GameTooltip:AddLine(key=="ah" and "Pending gold is separate from cash." or "Unbound items only",0.7,0.7,0.7)
    end
    if value and t.net>0 and E.HasPrices() and (key~="bank" or cache) then
        GameTooltip:AddDoubleLine("Share of net worth",string.format("%.1f%%",100*value/t.net))
    end
    GameTooltip:Show()
end

function ns.openWealth()
    ns.openTab(0)
end

function ns.dashboard(parent,prepareOnly)
    if not parent then
        if window then window:Hide() end
        return
    end
    if not window then
        local f=CreateFrame("Frame",nil,parent)
        f:SetAllPoints()
        f:Hide()
        window=f
        local label=E.Text(f,"GameFontHighlightSmall",20,-44,170)
        label:SetText("Net Worth")
        label:SetTextColor(unpack(E.colors.net))
        f.net=E.Text(f,"GameFontHighlight",20,-61,170)
        f.net:SetWordWrap(false)
        f.assets={}
        -- Text-first asset breakdown; shares remain available on hover.
        local colors={{0.90,0.76,0.48},{0.46,0.80,0.74},{0.78,0.63,0.83},{0.67,0.82,0.51}}
        local keys={"gold","bag","bank","ah"}
        local valueColor={0.88,0.89,0.91}
        for i,name in ipairs({"Gold","Inventory","Bank","Auctions"}) do
            local hover=CreateFrame("Frame",nil,f)
            hover:SetPoint("TOPLEFT",196+(i-1)*162,-38)
            hover:SetSize(162,42)
            local label=E.Text(hover,"GameFontHighlightSmall",10,-6,142)
            label:SetText(name)
            label:SetTextColor(unpack(colors[i]))
            local value=E.Text(hover,"GameFontHighlight",10,-23,142)
            value:SetWordWrap(false)
            hover.key,hover.title=keys[i],name
            hover:EnableMouse(true)
            hover:SetScript("OnEnter",AssetTooltip)
            hover:SetScript("OnLeave",E.HideTip)
            f.assets[i]={hover=hover,label=label,value=value,color=valueColor,key=keys[i]}
        end
        local coverage=CreateFrame("Frame",nil,f)
        coverage:SetSize(324,24);coverage:SetPoint("BOTTOMRIGHT",-200,42)
        coverage:EnableMouse(true)
        f.coverage=E.Text(coverage,"GameFontHighlightSmall",0,-6,324)
        f.coverage:SetJustifyH("RIGHT")
        f.coverage:SetWordWrap(false)
        f.coverage:SetMaxLines(1)
        coverage:SetScript("OnEnter",function(self)
            local t=f.valuation
            if not t then return end
            GameTooltip:SetOwner(self,"ANCHOR_TOP")
            GameTooltip:SetText("Valuation details")
            for i=t.firstDetail,#t.notes do GameTooltip:AddLine(t.notes[i],unpack(E.colors.missing)) end
            local list={}
            if t.unknown and t.unknown>0 then
                Value(bags,"Inventory",list)
                Value(not db.bankIncomplete and db.bank and db.bank.items,"Bank",list)
                Value(t.auctions,"Auctions",list)
            end
            table.sort(list,function(a,b)
                if a.location~=b.location then return a.location<b.location end
                return a.id<b.id
            end)
            if #list>0 then
                GameTooltip:AddLine("Items without a known unit price:",unpack(E.colors.missing))
                for i,item in ipairs(list) do
                    if i>15 then
                        GameTooltip:AddLine("And "..(#list-15).." more entries",unpack(E.colors.missing))
                        break
                    end
                    local name=C_Item.GetItemNameByID and C_Item.GetItemNameByID(item.id)
                    if issecretvalue and issecretvalue(name) then name=nil end
                    GameTooltip:AddDoubleLine((name or ("Item #"..item.id)).." ×"..item.count,item.location,1,1,1,0.75,0.75,0.75)
                end
            end
            GameTooltip:AddLine(" ")
            GameTooltip:AddDoubleLine("Bank last checked",E.CacheTime(db.bank),1,1,1,0.8,0.8,0.8)
            GameTooltip:AddDoubleLine("AH last checked",E.CacheTime(db.auctions),1,1,1,0.8,0.8,0.8)
            if t.expired>0 then GameTooltip:AddLine(t.expired.." expired cached auctions excluded.",1,0.7,0.3,true) end
            AuctionDetails(t)
            GameTooltip:AddLine("Bound items, equipment and non-auction mail are excluded.",0.75,0.75,0.75,true)
            GameTooltip:Show()
        end)
        coverage:SetScript("OnLeave",function() GameTooltip:Hide() end)
        f.series={
            {key="net",label="Net Worth",color=E.colors.net},
            {key="gold",label="Gold",color=E.colors.gold},
        }
        f.plot=E.Chart(f,7,function() ns.dashboardResized() end)
        f.plot.top=134
        for i,s in ipairs(f.series) do
            local label=f:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall")
            label:SetPoint("TOPRIGHT",-302-(2-i)*78,-99)
            label:SetText(s.label)
            label:SetTextColor(unpack(s.color))
            local swatch=f:CreateTexture(nil,"ARTWORK")
            swatch:SetSize(16,2)
            swatch:SetPoint("RIGHT",label,"LEFT",-6,0)
            swatch:SetColorTexture(unpack(s.color))
        end
        local summary=E.Text(f,"GameFontHighlightSmall",20,-99,530)
        summary:SetWordWrap(false)
        f.plot.summary=summary
        local scale=E.Text(f,"GameFontDisableSmall",0,0,216)
        scale:ClearAllPoints()
        scale:SetPoint("BOTTOMRIGHT",-200,23)
        scale:SetJustifyH("RIGHT")
        f.plot.scaleNote=scale
        f.status=E.Text(f,"GameFontHighlightSmall",20,0,820)
        f.status:ClearAllPoints();f.status:SetPoint("BOTTOMLEFT",20,49)
        f.scanHint=E.Text(f,"GameFontDisableSmall",20,0,820)
        f.scanHint:ClearAllPoints();f.scanHint:SetPoint("BOTTOMLEFT",20,23)
        f.scan=E.Button(f,"Scan AH",-20,46,160,E.StartScan,"BOTTOMRIGHT",true)
        local load=E.Button(f,"Reload local data",-20,20,160,E.LoadDownloadedPrices,"BOTTOMRIGHT")
        f.import=load
        function ns.styleDashboard(modern) f.plot:Style(modern) end
        function ns.layoutDashboard()
            local width=math.floor((parent:GetWidth()-40)/5)
            f.net:SetWidth(width-18)
            for i,asset in ipairs(f.assets) do
                asset.hover:SetPoint("TOPLEFT",10+i*width,-38)
                asset.hover:SetWidth(width)
                asset.label:SetWidth(width-18)
                asset.value:SetWidth(width-18)
            end
            summary:SetWidth(parent:GetWidth()-510)
            f.status:SetWidth(parent:GetWidth()-560)
            f.scanHint:SetWidth(parent:GetWidth()-450)
        end
        ns.layoutDashboard()
        f:HookScript("OnHide",function()
            if scanTimer then scanTimer:Cancel();scanTimer=nil end
        end)
        load:SetScript("OnEnter",function(self)
            GameTooltip:SetOwner(self,"ANCHOR_TOP");GameTooltip:SetText("Reload local data")
            GameTooltip:AddLine("Reloads the UI to read local prices. Run the companion first to download updates.",1,1,1,true);GameTooltip:Show()
        end)
        load:SetScript("OnLeave",function() GameTooltip:Hide() end)
    end
    if prepareOnly then return end
    if not InCombatLockdown() and next(dirtyBags) and ScanBags() then ns.holdingsChanged(true) end
    local now=time()
    local t=Totals(now)
    window:Show()
    ns.scanStatusChanged()
    if t then Render(t,now,true) else ns.dashboardResized() end
end
function ns.dashboardResized()
    if not window or not window:IsVisible() then return end
    local now=time()
    if window.valuation then Render(window.valuation,now,true)
    else window.plot:Draw(window.series,now-window.plot.days*86400,now,history,market) end
end
function ns.scanStatusChanged()
    if not window or not window:IsVisible() then return end
    if scanTimer then scanTimer:Cancel() end
    local enabled,label,hint,countdown=E.ScanState()
    scanTimer=countdown and C_Timer.NewTimer(1,ns.scanStatusChanged) or nil
    window.scan:SetText(label)
    window.scan:SetEnabled(enabled)
    window.scanHint:SetText(InCombatLockdown() and "Combat · cached holdings · scanning and reload paused" or hint or E.Market() or "Market unknown")
    window.status:SetText(E.EstimateNote(window.valuation and window.valuation.basis))
    window.import:SetEnabled(not InCombatLockdown())
end
-- Reprice visible totals even when bag scans and saves must wait for combat.
local function Reprice(redraw)
    if not window:IsVisible() then return end
    for _,asset in ipairs(window.assets) do
        if GameTooltip:GetOwner()==asset.hover then GameTooltip:Hide(); break end
    end
    local now=time()
    local t=Totals(now)
    if t then Render(t,now,redraw) end
end
-- Rebuild each affected subtotal once per batch, including its age.
function ns.wealthPricesChanged(id,coverageChanged)
    if not db then return end
    local bag=not id or bags[id]
    local bank=not id or not db.bankIncomplete and db.bank and db.bank.items[id]
    local ah=not id or valuation.auctions and valuation.auctions[id]
    if not (bag or bank or ah or coverageChanged) then return end
    if bag then valuation.bag=nil end
    if bank then valuation.bank=nil end
    if ah then valuation.ah=nil end
    Queue()
    if window and window:IsVisible() then return Reprice end
end
function ns.wealthRefresh()
    if not E.Enabled("wealth") then
        tracking=nil
        ClearPosts()
        E.ClearPurchases()
        E.PostFailed()
        if db.mail or db.returning or #E.purchases>0 then db.mailIncomplete=true;valuation.expires=nil end
        ns.holdingsChanged(true,true,true)
        if window then window:Hide() end
        if expiryTimer then expiryTimer:Cancel() end
        expiryTimer,expiryAt=nil,nil
        return
    end
    dirty.items,dirty.auctions=true,true
    for id=0,lastBag do dirtyBags[id]=true end
    if bankOpen then dirty.bank=true end
    Queue()
end

local function AuctionChanged()
    valuation.expires=nil
    Queue("auctions")
end

local function Inbox()
    if not mailQueued then return end
    local opening=mailQueued=="open"
    mailQueued=nil
    if not mailOpen or not E.Enabled("wealth") then return end
    if not InCombatLockdown() then E.ReconcileInbox(db,opening) end
    AuctionChanged()
end

-- Only the active character/market is opened. Keep valid observations,
-- including partial gold-only records, even if an adjacent row is damaged.
local function CheckHistory()
    local kept,last,ordered=0,0,true
    -- These are plain SavedVariables, never live API values.
    local type=type
    for i=1,#history do
        local v=history[i]
        if type(v)=="table" and type(v.at)=="number" and v.at>=0 then
            if type(v.gold)~="number" or v.gold<0 then v.gold=nil end
            if type(v.net)~="number" or v.net<0 then v.net=nil end
            if v.gold or v.net then
                if v.at<last then ordered=false end
                last=v.at
                kept=kept+1
                if i~=kept then history[kept]=v end
            end
        end
    end
    for i=#history,kept+1,-1 do history[i]=nil end
    if not ordered then table.sort(history,function(a,b) return a.at<b.at end) end
end

function ns.wealthEvent(name,bag,auctionID,second)
    if name=="PLAYER_LOGIN" then
        initialGold=GetMoney()
        if not E.Number(initialGold) then initialGold=nil end
        local root=NativeEconomyCharacterDB
        root.wealthMetric=nil -- Retire the alpha.2 selector preference.
        if type(root.markets)~="table" then root.markets={} end
        market=E.Market() or "unknown"
        local data=E.Table(root.markets[market]) and root.markets[market] or {}
        root.markets[market]=data
        if not E.Table(data.history) then data.history={} end
        if not E.Table(data.transactions) then data.transactions={} end
        if not E.Table(data.holdings) then data.holdings={} end
        db,history,E.transactions=data.holdings,data.history,data.transactions
        CheckHistory()
        if db.bank and not (E.Table(db.bank) and E.Number(db.bank.at) and E.Table(db.bank.items)
            and (not db.bank.bound or E.Table(db.bank.bound))) then db.bank=nil end
        if db.auctions and not (E.Table(db.auctions) and E.Number(db.auctions.at) and E.Table(db.auctions.rows)) then db.auctions=nil end
        if db.auctions then
            for _,a in ipairs(db.auctions.rows) do
                if not E.Table(a) or not E.Number(a.id) or not E.Number(a.quantity)
                    or (a.expires and not E.Number(a.expires)) then
                    db.auctions=nil
                    db.ahIncomplete="Unreadable auction cache"
                    break
                end
            end
        end
        if db.mail and not (E.Table(db.mail) and E.Number(db.mail.at) and E.Number(db.mail.pending)
            and E.Table(db.mail.returns)) then db.mail=nil;db.mailIncomplete=true end
        if not E.Table(db.returning) then db.returning=nil end
        E.InitLedger(data)
        E.PruneTransactions(time())
        if db.bank then for id in pairs(db.bank.items) do E.IndexName(id) end end
        E.Revisit()
        E.IndexHistory()
        ns.wealthRefresh()
        return
    end
    if not db then return end
    if name=="BANKFRAME_OPENED" then
        bankOpen=true
        if E.Enabled("wealth") then
            if not InCombatLockdown() and ScanBank() then
                ns.holdingsChanged(true)
                Queue()
            else Queue("bank") end
        end
    elseif name=="BANKFRAME_CLOSED" then
        if dirty.bank and E.Enabled("wealth") then
            db.bankIncomplete=true
            valuation.bank=nil
        end
        bankOpen=false
        if db.bankIncomplete then Queue("items") end
    elseif name=="AUCTION_HOUSE_SHOW" then
        auctionOpen=true
        if E.Enabled("wealth") and (db.ahIncomplete or (db.auctions and AuctionProblem())) then RequestOwned() end
    elseif name=="AUCTION_HOUSE_CLOSED" then
        auctionOpen=false
        ClearPosts()
        E.ClearPurchases()
        E.PostFailed()
    elseif name=="MAIL_CLOSED" then
        if mailQueued then AuctionChanged() end
        mailOpen,mailQueued=nil,nil
    elseif not E.Enabled("wealth") then return
    elseif name=="AUCTION_HOUSE_AUCTION_CREATED" and auctionOpen then
        if E.Number(bag) and bag>0 then
            E.PostCreated(bag)
            posted=posted or {}
            if posted[bag] then return end
            posted[bag]=true
        end
        db.ahIncomplete="Waiting for posted auctions"
        AuctionChanged()
        RequestOwned()
    elseif name=="OWNED_AUCTIONS_UPDATED" then
        ScanAuctions()
        AuctionChanged()
    elseif name=="AUCTION_HOUSE_THROTTLED_SYSTEM_READY" or name=="PLAYER_REGEN_ENABLED" then
        if name=="PLAYER_REGEN_ENABLED" and mailOpen and db.mailIncomplete then
            mailQueued="update"
            Inbox()
        end
        if waiting and not postTimer and not InCombatLockdown() then RefreshOwned() end
        if next(dirty) or next(dirtyBags) then Queue() end
    elseif name=="AUCTION_CANCELED" or name=="AUCTION_HOUSE_AUCTIONS_EXPIRED" then
        if E.AuctionNotice(db,name=="AUCTION_CANCELED" and "cancelled" or "expired",bag) then
            AuctionChanged()
            RequestOwned()
        end
    elseif name=="AUCTION_HOUSE_SHOW_FORMATTED_NOTIFICATION" or name=="AUCTION_HOUSE_SHOW_NOTIFICATION" then
        local n=Enum.AuctionHouseNotification
        if not n or not E.Number(bag) then return end
        if bag==n.AuctionWon then
            if E.PurchaseEvent("AUCTION_HOUSE_PURCHASE_COMPLETED",auctionID) then AuctionChanged() end
            return
        end
        local kind=bag==n.AuctionSold and "sold" or bag==n.AuctionExpired and "expired" or bag==n.AuctionRemoved and "cancelled"
        if kind and E.AuctionNotice(db,kind,auctionID) then
            AuctionChanged()
            RequestOwned()
        end
    elseif name=="MAIL_SHOW" or name=="MAIL_INBOX_UPDATE" or name=="MAIL_SUCCESS" then
        if name=="MAIL_SHOW" then mailOpen=true end
        if mailOpen then
            if name=="MAIL_SUCCESS" and db.returning then
                -- Collection can race the first attachment scan.
                for _,a in pairs(db.returning) do
                    if E.Number(bag) and bag==a.id then a.uncertain=true end
                end
            end
            -- One read after this frame's batch of inbox and collection events.
            db.mailIncomplete=true
            valuation.expires=nil
            if not mailQueued then C_Timer.After(0,Inbox) end
            mailQueued=name=="MAIL_SHOW" and "open" or "update"
        end
    elseif name=="PLAYER_LOGOUT" then Inbox()
    elseif name=="BAG_UPDATE" then
        if E.Number(bag) and bag<=lastBag then dirtyBags[bag]=true
        elseif bankOpen then dirty.bank=true end
    elseif name=="BAG_UPDATE_DELAYED" then
        if bankOpen and dirty.bank and not InCombatLockdown() and ScanBank() then
            dirty.bank=nil
            dirty.items=true
        end
        if next(dirtyBags) or dirty.bank or dirty.items then Queue() end
    elseif name=="PLAYERBANKSLOTS_CHANGED" or name=="BANK_TABS_CHANGED" then Queue("bank")
    elseif E.PurchaseEvent(name,bag,second) then AuctionChanged()
    elseif name=="PLAYER_MONEY" or next(dirty) or next(dirtyBags) then Queue() end
end
