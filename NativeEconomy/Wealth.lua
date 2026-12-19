local _,ns=...
local E=ns.economy
local db,market,window,bankOpen,auctionOpen,scanTimer
local lastBag=NUM_TOTAL_BAG_FRAMES or NUM_BAG_FRAMES
local bags,contents,dirtyBags,delta={},{},{},{}
local dirty,queued={},false
local expiryTimer,expiryAt
local valuation={}
local initialGold,mailOpen,mailQueued
local function ReadBag(id,out,bound,required)
    if not E.Number(id) and id~=BANK_CONTAINER then return false end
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
    if bound and slots>0 and C_Container.GetContainerNumFreeSlots then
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
        if ReadBag(id,items) then
            if contents[id] then
                for item,n in pairs(contents[id]) do delta[item]=(delta[item] or 0)-n end
            end
            for item,n in pairs(items) do delta[item]=(delta[item] or 0)+n end
            contents[id]=items
            dirtyBags[id]=nil
        end
    end
    for item,n in pairs(delta) do
        if n~=0 then
            local total=(bags[item] or 0)+n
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
    if C_Bank and kind and C_Bank.CanViewBank and not C_Bank.CanViewBank(kind) then return end
    if C_Bank and kind and (C_Bank.FetchPurchasedBankTabData or C_Bank.FetchPurchasedBankTabIDs) then
        local tabs=(C_Bank.FetchPurchasedBankTabData or C_Bank.FetchPurchasedBankTabIDs)(kind)
        if not E.Table(tabs) or #tabs==0 then return end
        if C_Bank.FetchNumPurchasedBankTabs then
            local purchased=C_Bank.FetchNumPurchasedBankTabs(kind)
            if not E.Number(purchased) or #tabs<purchased then return end
        end
        local bagsInBank=C_Bank.ShouldUsePlayerBagsInBank and C_Bank.ShouldUsePlayerBagsInBank()
        local seen={}
        for i,tab in ipairs(tabs) do
            local id=E.Table(tab) and tab.ID or tab
            if not E.Number(id) or id<=lastBag or seen[id] then return end
            if Enum.BagIndex and Enum.BagIndex.AccountBankTab_1 and id>=Enum.BagIndex.AccountBankTab_1 then return end
            seen[id]=true
            if not ReadBag(id,items,bound,i==1 or not bagsInBank) then return end
        end
    elseif BANK_CONTAINER then
        if not ReadBag(BANK_CONTAINER,items,bound,true) then return end
        for id=lastBag+1,lastBag+(NUM_BANKBAGSLOTS or 7) do
            if not ReadBag(id,items,bound) then return end
        end
    else return end
    return true
end
local function ScanBank()
    if not bankOpen then return end
    local items,bound={},{}
    if not ReadBank(items,bound) then
        db.bankIncomplete=true
        valuation.unknown=nil
        return
    end
    if not db.bank or not Same(db.bank.items,items) then valuation.bank=nil end
    db.bank={items=items,bound=next(bound) and bound or nil,at=time()}
    db.bankIncomplete=nil
    valuation.unknown=nil
    return true
end
function E.BankQuantity(bank,id)
    if bank then return (bank.items[id] or 0)+(bank.bound and bank.bound[id] or 0) end
end
-- Posting on the Sell tab need not refresh Blizzard's owned list. Coalesce
-- confirmed posts and skip the read if the client already supplied the IDs.
local posted,postTimer
local function ClearPosts()
    if postTimer then postTimer:Cancel() end
    posted,postTimer=nil,nil
end
local function RefreshPosts()
    postTimer=nil
    if auctionOpen and E.Enabled("wealth") and not InCombatLockdown()
        and C_AuctionHouse.IsThrottledMessageSystemReady() then
        C_AuctionHouse.QueryOwnedAuctions({})
    end
end

local function ScanAuctions()
    if not auctionOpen then return end
    if C_AuctionHouse.HasFullOwnedAuctionResults and not C_AuctionHouse.HasFullOwnedAuctionResults() then return end
    local rows=C_AuctionHouse.GetOwnedAuctions()
    if not E.Table(rows) then return end
    local active,sold,now={},{},time()
    local seen={}
    for _,a in ipairs(rows) do
        if E.Table(a) and not issecretvalue(a.status) and E.Table(a.itemKey)
            and E.Number(a.itemKey.itemID) and a.itemKey.itemID>0 and E.Number(a.quantity) and a.quantity>0
            and E.Number(a.auctionID) and a.auctionID>0 and not seen[a.auctionID]
            and (a.status==Enum.AuctionStatus.Active or a.status==Enum.AuctionStatus.Sold) then
            if db.returning and db.returning[a.auctionID] then return end
            seen[a.auctionID]=true
            local list=a.status==Enum.AuctionStatus.Active and active or sold
            list[#list+1]={id=a.itemKey.itemID,quantity=a.quantity,
                auctionID=a.auctionID,
                bid=E.Number(a.bidAmount) and a.bidAmount or nil,
                buyout=E.Number(a.buyoutAmount) and a.buyoutAmount or nil,
                expires=E.Number(a.timeLeftSeconds) and now+a.timeLeftSeconds or nil}
        else return end
    end
    if posted then
        for id in pairs(posted) do
            if seen[id] then posted[id]=nil end
        end
        if not next(posted) then ClearPosts() end
    end
    -- A payment for a different listing says nothing about these sales.
    local verified={}
    if #sold>0 and db.auctions and db.auctions.sold then
        for _,a in ipairs(db.auctions.sold) do
            if a.invoiced and a.auctionID then verified[a.auctionID]=true end
        end
    end
    for _,a in ipairs(sold) do
        a.invoiced=verified[a.auctionID]
        if not a.invoiced then db.awaitingSale=true end
    end
    -- Keep the original active-only rows for valuation and older clients.
    db.auctions={rows=active,sold=sold,at=now}
    db.ahIncomplete=posted and true or nil
    valuation.unknown=nil
    valuation.expires=nil
    return true
end

function E.Holdings()
    return E.Enabled("wealth") and bags or nil,db.bank,db.auctions
end

function E.CacheTime(cache)
    return cache and date("%d.%m %H:%M",cache.at) or "Not visited"
end

function E.AuctionStatus()
    local ah,mail=db.auctions,db.mail
    local refresh=db.ahIncomplete or (ah and (ah.held or ah.uncertain))
    local status="AH snapshot · "..E.CacheTime(ah)..(refresh and " · Refresh owned auctions" or "")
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
    if not items then return 0,0 end
    for id,n in pairs(items) do
        local p=E.Price(id)
        if p then sum=sum+p*n else
            unknown=unknown+n
            if missingItems then
                missingItems[#missingItems+1]={id=id,count=n,location=location}
            end
        end
    end
    return sum,unknown
end

-- Only rebuild the auction quantities when a holding changes or expires.
local function AuctionTotals(t,now)
    local ah,mail=db.auctions,db.mail
    local items,returns={},{}
    t.expired,t.expires,t.pending,t.returned=0,math.huge,0,0
    t.uncertainReturn=nil
    t.mailExpired=mail and mail.expires and mail.expires<=now
    if ah then
        for _,a in ipairs(ah.rows) do
            if a.expires and a.expires<=now then t.expired=t.expired+1
            else
                items[a.id]=(items[a.id] or 0)+a.quantity
                if a.expires then t.expires=math.min(t.expires,a.expires) end
            end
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
            t.pending=mail.pending
            if mail.expires then t.expires=math.min(t.expires,mail.expires) end
            for id,n in pairs(mail.returns) do returns[id]=n end
        end
        if db.returning then
            for _,a in pairs(db.returning) do
                if a.uncertain then t.uncertainReturn=true
                else returns[a.id]=(returns[a.id] or 0)+a.quantity end
            end
        end
    end
    for id,n in pairs(returns) do
        items[id]=(items[id] or 0)+n
        t.returned=t.returned+n
    end
    t.returns=returns
    if not Same(t.auctions,items) then t.auctions,t.ah=items,nil end
    t.unknown=nil
end

-- Use the same reconciled listings and returns as net worth. The item
-- inspector counts all owned copies, including bound ones at market price.
function E.OwnedQuantity(id)
    local count=C_Item.GetItemCount(id,false,false,false)
    if not E.Number(count) then count=nil end
    local stored=E.BankQuantity(db.bank,id)
    local now=time()
    if not valuation.expires or now>=valuation.expires then AuctionTotals(valuation,now) end
    local returned=valuation.returns[id] or 0
    local listed=db.auctions and ((valuation.auctions[id] or 0)-returned)
    local total=(count or stored or listed or returned>0) and ((count or 0)+(stored or 0)+(listed or 0)+returned)
    return total,count,stored,listed,returned
end

function E.OwnedTooltip(owner)
    local id=owner:GetParent().itemID
    local total,count,stored,listed,returned=E.OwnedQuantity(id)
    local price=E.Price(id)
    local bank,auctions=db.bank,db.auctions
    GameTooltip:SetOwner(owner,"ANCHOR_TOP")
    GameTooltip:SetText((E.ItemInfo(id)))
    GameTooltip:AddDoubleLine("Inventory",tostring(count or "—"),1,1,1,unpack(E.colors.inventory))
    GameTooltip:AddDoubleLine("Bank · "..E.CacheTime(bank),tostring(stored or "—"),1,1,1,unpack(E.colors.bank))
    GameTooltip:AddDoubleLine("Auctions · "..E.CacheTime(auctions),tostring(listed or "—"),1,1,1,unpack(E.colors.auctions))
    if returned>0 then GameTooltip:AddDoubleLine("Auction returns",tostring(returned),1,1,1,unpack(E.colors.auctions)) end
    GameTooltip:AddDoubleLine("Known total",tostring(total or "—"))
    GameTooltip:AddDoubleLine("Price per unit",E.Money(price),1,1,1,unpack(E.colors.gold))
    GameTooltip:AddDoubleLine("Owned value",E.Money(total and price and total*price),1,1,1,unpack(E.colors.inventory))
    GameTooltip:AddLine("Market estimate includes bound items. Sold items are excluded.",0.7,0.7,0.7,true)
    if not E.Enabled("wealth") or not count or not bank or not auctions or db.bankIncomplete or db.ahIncomplete
        or db.mailIncomplete or (db.mail and db.mail.partial) or valuation.mailExpired or valuation.uncertainReturn
        or valuation.expired>0 or auctions.uncertain
        or (auctions.held and auctions.held[id]) then
        GameTooltip:AddLine("Partial holdings · check your bank, auctions and mail.",1,0.7,0.3,true)
    end
    GameTooltip:Show()
end

local function Totals(now)
    local gold=GetMoney()
    if not E.Number(gold) then return end
    local t=valuation
    if not t.bag then t.bag,t.bagMissing=Value(bags) end
    if not t.bank then t.bank,t.bankMissing=Value(db.bank and db.bank.items) end
    if not t.expires or now>=t.expires then AuctionTotals(t,now) end
    if not t.ah then t.ah,t.ahMissing=Value(t.auctions) end
    t.gold,t.net=gold,gold+t.bag+t.bank+t.ah+t.pending
    local unknown=t.bagMissing+t.bankMissing+t.ahMissing
    local bank=db.bank and now-db.bank.at<3600
    local ah=db.auctions and now-db.auctions.at<3600
    local mail=db.mail and now-db.mail.at<3600
    if t.mailFresh~=mail or t.unknown~=unknown or t.bankFresh~=bank or t.ahFresh~=ah or t.lastExpired~=t.expired then
        t.mailFresh=mail
        t.unknown,t.bankFresh,t.ahFresh,t.lastExpired=unknown,bank,ah,t.expired
        local notes={}
        if not E.HasPrices() then notes[#notes+1]="No market prices" end
        if unknown>0 then notes[#notes+1]=unknown.." unpriced units" end
        if not db.bank then notes[#notes+1]="Bank not visited"
        elseif not bank then notes[#notes+1]="Bank cache older than 1h" end
        if not db.auctions then notes[#notes+1]="AH not visited"
        elseif not ah then notes[#notes+1]="AH cache older than 1h" end
        if db.bankIncomplete then notes[#notes+1]="Incomplete bank scan" end
        if db.ahIncomplete or (db.auctions and (db.auctions.uncertain or db.auctions.held)) then
            notes[#notes+1]="Uncertain listings · refresh owned auctions"
        end
        if db.awaitingSale then notes[#notes+1]="Sale awaiting mailbox confirmation" end
        if db.mailIncomplete or t.mailExpired or t.uncertainReturn or (db.mail and db.mail.partial) then
            notes[#notes+1]="Incomplete auction mail · check inbox"
        elseif not mail and (t.pending>0 or t.returned>0) then notes[#notes+1]="Check auction mail" end
        if t.expired>0 then notes[#notes+1]=t.expired.." expired cached auctions" end
        t.notes,t.reason,t.complete=notes,table.concat(notes,"; "),#notes==0
    end
    return t
end

-- Retain the first and most recent change per quarter hour. Expire old
-- buckets in one daily pass rather than moving the whole array every tick.
local pruneDay
local function Save(t,now)
    local history=db.history
    local key=math.floor(now/900)
    local net=(E.HasPrices() or t.pending>0) and t.net or nil
    local previous=history[#history]
    local index=#history+1
    if previous and previous.market==market and math.floor(previous.at/900)==key then
        if previous.gold==t.gold and previous.net==net and previous.partial==(not t.complete) and previous.reason==t.reason then return end
        local first=history[#history-1]
        if first and first.market==market and math.floor(first.at/900)==key then index=#history end
    end
    history[index]={at=now,gold=t.gold,net=net,partial=not t.complete,market=market,reason=t.reason}
    local day=math.floor(now/86400)
    if pruneDay~=day then
        pruneDay=day
        local first=1
        while history[first] and history[first].at<now-90*86400 do first=first+1 end
        if first>1 then
            local n=#history
            for i=first,n do history[i-first+1]=history[i] end
            for i=n-first+2,n do history[i]=nil end
        end
    end
    return true
end
local function Render(t,now,redraw)
    local f=window
    local loaded=E.HasPrices()
    local sum=(loaded or t.pending>0) and t.net or t.gold
    E.Value(f.net, (loaded or t.pending>0) and t.net, E.colors.net)
    local offset=0
    for _,row in ipairs(f.assets) do
        local v=t[row.key]
        if row.key=="ah" then
            v=(loaded and (db.auctions or t.returned>0) or t.pending>0) and (v+t.pending) or nil
        elseif row.key~="gold" and (not loaded or (row.key=="bank" and not db.bank)) then v=nil end
        E.Value(row.value, v, row.color)
        local width=sum>0 and f.distribution:GetWidth()*(v or 0)/sum or 0
        if row.offset~=offset then
            row.segment:SetPoint("TOPLEFT",f.distribution,"TOPLEFT",offset,0)
            row.offset=offset
        end
        if row.width~=width then
            row.segment:SetWidth(math.max(0.01,width))
            row.segment:SetShown(width>0)
            row.width=width
        end
        offset=offset+width
    end
    f.distribution:SetAlpha(loaded and 1 or 0.4)
    f.valuation=t
    local notes=t.notes
    local status=t.complete and "All tracked assets priced" or (notes[1] or "Valuation details")
    if not t.complete and #notes>1 then status=status.." +"..(#notes-1) end
    f.coverage:SetText(status.."  (?)")
    f.coverage:SetTextColor(unpack(t.complete and E.colors.auctions or E.colors.missing))
    f.status:SetText(E.PriceStatus())
    if not redraw then return end
    local period=f.plot.days
    local start=now-period*86400
    local step=period==1 and 900 or period==7 and 3600 or period==30 and 21600 or 86400
    f.plot:Draw(f.series,start,now,step,db.history,market)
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
    if t.mailFresh and (t.returned>0 or t.pending>0) then deadline=math.min(deadline,db.mail.at+3600) end
    if deadline==expiryAt then return end
    if expiryTimer then expiryTimer:Cancel();expiryTimer=nil end
    expiryAt=deadline
    if deadline<math.huge then expiryTimer=C_Timer.NewTimer(math.max(0,deadline-now),OnExpiry) end
end
local function Flush()
    queued=false
    if not db or not E.Enabled("wealth") or InCombatLockdown() then return end
    local carried=next(dirtyBags)
    local items=(carried and ScanBags()) or dirty.items
    if dirty.bank then items=ScanBank() or items end
    local auctions=dirty.auctions
    wipe(dirty)
    if carried or items or auctions then ns.holdingsChanged(items,auctions) end
    local now=time()
    local t=Totals(now)
    if not t then return end
    ScheduleExpiry(t,now)
    local changed=Save(t,now)
    if window and window:IsVisible() then Render(t,now,changed) end
end
Queue=function(key)
    if not db or not E.Enabled("wealth") then return end
    dirty[key or "sample"]=true
    if queued or InCombatLockdown() then return end
    queued=true
    C_Timer.After(0.5,Flush)
end
local function AuctionDetails(t)
    GameTooltip:AddDoubleLine("Pending proceeds",E.Money(t.pending),1,1,1,unpack(E.colors.auctions))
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
    GameTooltip:AddDoubleLine("Mailbox checked",E.CacheTime(db.mail))
    if db.returning and not db.mailIncomplete then
        local cancelled,expired=0,0
        for _,a in pairs(db.returning) do
            if not a.uncertain then
                if a.kind=="expired" then expired=expired+a.quantity else cancelled=cancelled+a.quantity end
            end
        end
        if cancelled+expired>0 then GameTooltip:AddDoubleLine("Cancelled / expired in transit",cancelled.." / "..expired) end
    end
    if db.ahIncomplete or (db.auctions and (db.auctions.held or db.auctions.uncertain)) then
        GameTooltip:AddLine("Check owned auctions for uncertain listings",1,0.7,0.3)
    end
    if db.awaitingSale then GameTooltip:AddLine("Unverified sale proceeds excluded",1,0.7,0.3) end
    if db.mailIncomplete or t.mailExpired or t.uncertainReturn or (db.mail and db.mail.partial) then GameTooltip:AddLine("Mailbox needs verification",1,0.7,0.3) end
end
local function AssetTooltip(owner)
    local t,key=window.valuation,owner.key
    if not t then return end
    local cache=key=="bank" and db.bank or key=="ah" and db.auctions or nil
    local value=t[key]
    if key=="ah" and value then value=value+t.pending end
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
        if key=="bank" and db.bankIncomplete then GameTooltip:AddLine("Last scan incomplete",1,0.7,0.3) end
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
            local price=E.Price(id)
            if price then
                local amount=price*n
                local pos=#top+1
                while pos>1 and top[pos-1].amount<amount do pos=pos-1 end
                if pos<=5 then
                    top[5]=nil
                    table.insert(top,pos,{id=id,n=n,amount=amount})
                end
            end
        end
        GameTooltip:AddDoubleLine("Items / units",kinds.." / "..units)
        GameTooltip:AddDoubleLine("Unpriced units",tostring(t[key.."Missing"]))
        GameTooltip:AddDoubleLine(key=="ah" and "Listings and returns" or "Market value",E.Money(E.HasPrices() and t[key]))
        for _,item in ipairs(top) do
            GameTooltip:AddDoubleLine(E.ItemInfo(item.id).." ×"..item.n,E.Money(item.amount),1,1,1,unpack(E.colors.gold))
        end
        GameTooltip:AddLine(key=="ah" and "Pending gold is separate from cash." or "Unbound items only",0.7,0.7,0.7)
    end
    if value and t.net>0 and E.HasPrices() and (key~="bank" or cache) then
        GameTooltip:AddDoubleLine("Share of net worth",string.format("%.1f%%",100*value/t.net))
    end
    GameTooltip:Show()
end

function ns.openWealth()
    if not E.Enabled("wealth") then print("NativeEconomy | Wealth tracking is disabled in Settings.");return end
    if not db or InCombatLockdown() then return end
    if not window then
        local f=E.Panel("NativeEconomyFrame","NativeEconomy","dashboard")
        window=f
        local label=E.Text(f,"GameFontHighlightSmall",20,-40,250)
        label:SetText("Net Worth")
        label:SetTextColor(unpack(E.colors.net))
        f.net=E.Text(f,"GameFontHighlightLarge",20,-56,250)
        f.assets={}
        f.distribution=CreateFrame("Frame",nil,f)
        f.distribution:SetSize(520,10);f.distribution:SetPoint("TOPLEFT",20,-83)
        local bg=f.distribution:CreateTexture(nil,"BACKGROUND")
        bg:SetAllPoints();bg:SetColorTexture(0.16,0.16,0.16,1)
        local colors={E.colors.gold,E.colors.inventory,E.colors.bank,E.colors.auctions}
        local keys={"gold","bag","bank","ah"}
        for i,name in ipairs({"Gold","Inventory","Bank","Auctions"}) do
            local x=20+(i-1)*130
            local color=colors[i]
            local segment=f.distribution:CreateTexture(nil,"ARTWORK")
            segment:SetHeight(10);segment:SetColorTexture(unpack(color));segment:Hide()
            local label=E.Text(f,"GameFontHighlightSmall",x,-100,126)
            label:SetText(name)
            label:SetTextColor(unpack(color))
            local value=E.Text(f,"GameFontHighlightSmall",x,-115,126)
            value:SetWordWrap(false)
            local hover=CreateFrame("Frame",nil,f)
            hover:SetPoint("TOPLEFT",x,-96)
            hover:SetSize(128,36)
            hover.key,hover.title=keys[i],name
            hover:EnableMouse(true)
            hover:SetScript("OnEnter",AssetTooltip)
            hover:SetScript("OnLeave",GameTooltip_Hide)
            f.assets[i]={hover=hover,segment=segment,value=value,color=color,key=keys[i]}
        end
        local coverage=CreateFrame("Frame",nil,f)
        coverage:SetSize(260,24);coverage:SetPoint("TOPRIGHT",-20,-48)
        coverage:EnableMouse(true)
        f.coverage=E.Text(coverage,"GameFontHighlightSmall",0,-2,260)
        f.coverage:SetJustifyH("RIGHT")
        f.coverage:SetWordWrap(false)
        f.coverage:SetMaxLines(1)
        coverage:SetScript("OnEnter",function(self)
            local t=f.valuation
            if not t then return end
            GameTooltip:SetOwner(self,"ANCHOR_TOP")
            GameTooltip:SetText("Valuation details")
            for _,note in ipairs(t.notes) do GameTooltip:AddLine(note,unpack(E.colors.missing)) end
            local list={}
            if t.unknown>0 then
                Value(bags,"Inventory",list)
                Value(db.bank and db.bank.items,"Bank",list)
                Value(t.auctions,"Auctions",list)
            end
            table.sort(list,function(a,b)
                if a.location~=b.location then return a.location<b.location end
                return a.id<b.id
            end)
            if #list>0 then
                GameTooltip:AddLine("Items without a known unit price:",unpack(E.colors.missing))
                for i,item in ipairs(list) do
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
            {key="net",label="Net Worth",color=E.colors.net,points={}},
            {key="gold",label="Gold",color=E.colors.gold,points={}},
        }
        f.plot=E.Chart(f,7,function() if f.valuation then Render(f.valuation,time(),true) end end)
        f.status=E.Text(f,"GameFontHighlightSmall",20,-363,340)
        f.scanHint=E.Text(f,"GameFontDisableSmall",20,-389,340)
        f.scan=E.Button(f,"Scan AH",-20,46,160,E.StartScan,"BOTTOMRIGHT")
        local load=E.Button(f,"Import online history",-20,20,160,E.LoadDownloadedPrices,"BOTTOMRIGHT")
        f.import=load
        f:HookScript("OnShow",ns.scanStatusChanged)
        f:HookScript("OnHide",function()
            if scanTimer then scanTimer:Cancel();scanTimer=nil end
        end)
        load:SetScript("OnEnter",function(self)
            GameTooltip:SetOwner(self,"ANCHOR_TOP");GameTooltip:SetText("Import online history")
            GameTooltip:AddLine("Reloads the UI to import the companion's download.",1,1,1,true);GameTooltip:Show()
        end)
        load:SetScript("OnLeave",function() GameTooltip:Hide() end)
    end
    if next(dirtyBags) and ScanBags() then ns.holdingsChanged(true) end
    local now=time()
    local t=Totals(now)
    window:Show()
    window:Raise()
    if t then Save(t,now);Render(t,now,true) end
end
function ns.scanStatusChanged()
    if not window or not window:IsVisible() then return end
    if scanTimer then scanTimer:Cancel() end
    local enabled,label,hint,countdown=E.ScanState()
    scanTimer=C_Timer.NewTimer(countdown and 1 or 60,ns.scanStatusChanged)
    window.scan:SetText(label)
    window.scan:SetEnabled(enabled)
    window.scanHint:SetText(hint or E.Market() or "Market unknown")
    window.status:SetText(E.PriceStatus())
    window.import:SetEnabled(not InCombatLockdown())
end
function ns.toggleWealth()
    if window and window:IsShown() then window:Hide();return end
    ns.openWealth()
end
-- Reprice visible totals even when bag scans and saves must wait for combat.
local function Reprice()
    if not window:IsVisible() then return end
    local now=time()
    local t=Totals(now)
    if t then Render(t,now,false) end
end
function ns.wealthPricesChanged()
    -- A new market price cannot change auction quantities or expiry times.
    valuation.bag,valuation.bank,valuation.ah,valuation.unknown=nil,nil,nil,nil
    if window and window:IsVisible() then
        for _,asset in ipairs(window.assets) do
            if GameTooltip:GetOwner()==asset.hover then GameTooltip:Hide(); break end
        end
    end
    Queue()
    if window and window:IsVisible() then return Reprice end
end
function ns.wealthRefresh()
    if not E.Enabled("wealth") then
        ClearPosts()
        if db.mail or db.returning then db.mailIncomplete=true;valuation.expires=nil end
        ns.holdingsChanged(true,true)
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
    E.ReconcileInbox(db,opening)
    AuctionChanged()
end

function ns.wealthEvent(name,bag,auctionID)
    if name=="PLAYER_LOGIN" then
        initialGold=GetMoney()
        if not E.Number(initialGold) then initialGold=nil end
        local root=NativeEconomyCharacterDB
        if type(root.markets)~="table" then root.markets={} end
        -- Wealth history remains visible when the companion data file is
        -- temporarily missing after an addon update.
        local known=root.lastMarket
        if not known then
            for key in pairs(root.markets) do
                if key~="unknown" then
                    if known then known=nil;break end
                    known=key
                end
            end
        end
        market=E.Market() or known or "unknown"
        if market~="unknown" then root.lastMarket=market end
        root.markets[market]=root.markets[market] or {history={}}
        db=root.markets[market]
        ns.wealthRefresh()
        return
    end
    if not db then return end
    if name=="BANKFRAME_OPENED" then
        bankOpen=true
        if E.Enabled("wealth") then
            if ScanBank() then
                ns.holdingsChanged(true)
                Queue()
            else Queue("bank") end
        end
    elseif name=="BANKFRAME_CLOSED" then
        if dirty.bank and E.Enabled("wealth") then
            db.bankIncomplete=true
            valuation.unknown=nil
        end
        bankOpen=false
    elseif name=="AUCTION_HOUSE_SHOW" then auctionOpen=true
    elseif name=="AUCTION_HOUSE_CLOSED" then
        auctionOpen=false
        ClearPosts()
    elseif name=="MAIL_CLOSED" then
        if mailQueued then AuctionChanged() end
        mailOpen,mailQueued=nil,nil
    elseif not E.Enabled("wealth") then return
    elseif name=="AUCTION_HOUSE_AUCTION_CREATED" and auctionOpen and E.Number(bag) and bag>0 then
        posted=posted or {}
        if posted[bag] then return end
        posted[bag]=true
        db.ahIncomplete=true
        AuctionChanged()
        if postTimer then postTimer:Cancel() end
        postTimer=C_Timer.NewTimer(1,RefreshPosts)
    elseif name=="OWNED_AUCTIONS_UPDATED" then
        if auctionOpen then
            if not ScanAuctions() then db.ahIncomplete=true end
            AuctionChanged()
        end
    elseif name=="AUCTION_CANCELED" or name=="AUCTION_HOUSE_AUCTIONS_EXPIRED" then
        if E.AuctionNotice(db,name=="AUCTION_CANCELED" and "cancelled" or "expired",bag) then AuctionChanged() end
    elseif name=="AUCTION_HOUSE_SHOW_FORMATTED_NOTIFICATION" or name=="AUCTION_HOUSE_SHOW_NOTIFICATION" then
        local n=Enum.AuctionHouseNotification
        if not n or not E.Number(bag) then return end
        local kind=bag==n.AuctionSold and "sold" or bag==n.AuctionExpired and "expired" or bag==n.AuctionRemoved and "cancelled"
        if kind and E.AuctionNotice(db,kind,auctionID) then AuctionChanged() end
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
        if bankOpen and dirty.bank and ScanBank() then
            dirty.bank=nil
            dirty.items=true
        end
        if next(dirtyBags) or dirty.bank or dirty.items then Queue() end
    elseif name=="PLAYERBANKSLOTS_CHANGED" or name=="BANK_TABS_CHANGED" then Queue("bank")
    elseif name=="PLAYER_MONEY" or next(dirty) or next(dirtyBags) then Queue() end
end
