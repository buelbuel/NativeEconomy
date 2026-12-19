local _,ns=...
local E=ns.economy
local db,market,window,bankOpen,auctionOpen,scanTimer
local lastBag=NUM_TOTAL_BAG_FRAMES or NUM_BAG_FRAMES
local bags,contents,dirtyBags,delta={},{},{},{}
local dirty,queued,ticker={},false
local valuation={}
local initialGold
local function ReadBag(id,out)
    if not E.Number(id) and id~=BANK_CONTAINER then return false end
    local slots=C_Container.GetContainerNumSlots(id)
    if not E.Number(slots) then return false end
    for slot=1,slots do
        local info=C_Container.GetContainerItemInfo(id,slot)
        if E.Table(info) and E.Number(info.itemID) and E.Number(info.stackCount)
            and not issecretvalue(info.isBound) and info.isBound==false then
            out[info.itemID]=(out[info.itemID] or 0)+info.stackCount
        end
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
local function ScanBank()
    if not bankOpen then return end
    local items={}
    local tabs=C_Bank and C_Bank.FetchPurchasedBankTabIDs and Enum.BankType and C_Bank.FetchPurchasedBankTabIDs(Enum.BankType.Character)
    if E.Table(tabs) and #tabs>0 then
        for _,id in ipairs(tabs) do if not ReadBag(id,items) then return end end
    elseif BANK_CONTAINER then
        if not ReadBag(BANK_CONTAINER,items) then return end
        local n=NUM_BANKBAGSLOTS or 7
        local first=lastBag+1
        for id=first,first+n-1 do if not ReadBag(id,items) then return end end
    else return end
    if not db.bank or not Same(db.bank.items,items) then valuation.bank=nil end
    db.bank={items=items,at=time()}
    return true
end
local function ScanAuctions()
    if not auctionOpen then return end
    local rows=C_AuctionHouse.GetOwnedAuctions()
    if not E.Table(rows) then return end
    local active,sold,now={},{},time()
    for _,a in ipairs(rows) do
        if E.Table(a) and not issecretvalue(a.status) and E.Table(a.itemKey)
            and E.Number(a.itemKey.itemID) and E.Number(a.quantity)
            and (a.status==Enum.AuctionStatus.Active or a.status==Enum.AuctionStatus.Sold) then
            local list=a.status==Enum.AuctionStatus.Active and active or sold
            list[#list+1]={id=a.itemKey.itemID,quantity=a.quantity,
                auctionID=E.Number(a.auctionID) and a.auctionID or nil,
                bid=E.Number(a.bidAmount) and a.bidAmount or nil,
                buyout=E.Number(a.buyoutAmount) and a.buyoutAmount or nil,
                expires=E.Number(a.timeLeftSeconds) and now+a.timeLeftSeconds or nil}
        end
    end
    -- Keep the original active-only rows for valuation and older clients.
    db.auctions={rows=active,sold=sold,at=now}
    valuation.expires=nil
    return true
end

function E.Holdings()
    return E.Enabled("wealth") and bags or nil,db.bank,db.auctions
end

function E.CacheTime(cache)
    return cache and date("%d.%m %H:%M",cache.at) or "Not visited"
end

function E.OwnedTooltip(owner,id,count)
    local _,bank,auctions=E.Holdings()
    local stored=bank and (bank.items[id] or 0)
    local listed=auctions and 0
    if auctions then
        local now=time()
        for _,a in ipairs(auctions.rows) do
            if a.id==id and (not a.expires or a.expires>now) then listed=listed+a.quantity end
        end
    end
    GameTooltip:SetOwner(owner,"ANCHOR_TOP")
    GameTooltip:SetText((E.ItemInfo(id)))
    GameTooltip:AddDoubleLine("Inventory",tostring(count or "—"),1,1,1,unpack(E.colors.inventory))
    GameTooltip:AddDoubleLine("Bank · "..E.CacheTime(bank),tostring(stored or "—"),1,1,1,unpack(E.colors.bank))
    GameTooltip:AddDoubleLine("Auctions · "..E.CacheTime(auctions),tostring(listed or "—"),1,1,1,unpack(E.colors.auctions))
    local total=(count or stored or listed) and ((count or 0)+(stored or 0)+(listed or 0))
    GameTooltip:AddDoubleLine("Known total",tostring(total or "—"))
    GameTooltip:AddLine("Bank counts exclude bound items. Sold auctions are excluded.",0.7,0.7,0.7,true)
    GameTooltip:Show()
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

local function Totals(now)
    local gold=GetMoney()
    if not E.Number(gold) then return end
    local t=valuation
    if not t.bag then t.bag,t.bagMissing=Value(bags) end
    if not t.bank then t.bank,t.bankMissing=Value(db.bank and db.bank.items) end
    if not t.expires or now>=t.expires then
        local items={}
        t.expired,t.expires=0,math.huge
        if db.auctions then
            for _,a in ipairs(db.auctions.rows) do
                if a.expires and a.expires<=now then t.expired=t.expired+1
                else
                    items[a.id]=(items[a.id] or 0)+a.quantity
                    if a.expires then t.expires=math.min(t.expires,a.expires) end
                end
            end
        end
        if not Same(t.auctions,items) then t.auctions,t.ah=items,nil end
    end
    if not t.ah then t.ah,t.ahMissing=Value(t.auctions) end
    t.gold,t.net=gold,gold+t.bag+t.bank+t.ah
    local unknown=t.bagMissing+t.bankMissing+t.ahMissing
    local bank=db.bank and now-db.bank.at<3600
    local ah=db.auctions and now-db.auctions.at<3600
    if t.unknown~=unknown or t.bankFresh~=bank or t.ahFresh~=ah or t.lastExpired~=t.expired then
        t.unknown,t.bankFresh,t.ahFresh,t.lastExpired=unknown,bank,ah,t.expired
        local notes={}
        if not E.HasPrices() then notes[#notes+1]="No market prices" end
        if unknown>0 then notes[#notes+1]=unknown.." unpriced units" end
        if not db.bank then notes[#notes+1]="Bank not visited"
        elseif not bank then notes[#notes+1]="Bank cache older than 1h" end
        if not db.auctions then notes[#notes+1]="AH not visited"
        elseif not ah then notes[#notes+1]="AH cache older than 1h" end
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
    local net=E.HasPrices() and t.net or nil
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
    E.Value(f.net, loaded and t.net, E.colors.net)
    local sum=loaded and t.net or t.gold
    local offset=0
    for _,row in ipairs(f.assets) do
        local v=t[row.key]
        if row.key~="gold" and (not loaded or (row.key=="bank" and not db.bank)
            or (row.key=="ah" and not db.auctions)) then v=nil end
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
local function Flush()
    queued=false
    if not db or not E.Enabled("wealth") or InCombatLockdown() then return end
    local items=next(dirtyBags) and ScanBags()
    if dirty.bank then items=ScanBank() or items end
    local auctions=dirty.auctions and ScanAuctions()
    wipe(dirty)
    if items or auctions then ns.holdingsChanged(items,auctions) end
    local now=time()
    local t=Totals(now)
    if not t then return end
    local changed=Save(t,now)
    if window and window:IsVisible() then Render(t,now,changed) end
end
local function Queue(key)
    if not db or not E.Enabled("wealth") then return end
    dirty[key or "sample"]=true
    if queued or InCombatLockdown() then return end
    queued=true
    C_Timer.After(0.5,Flush)
end
local function AssetTooltip(owner)
    local t,key=window.valuation,owner.key
    if not t then return end
    local cache=key=="bank" and db.bank or key=="ah" and db.auctions or nil
    local value=t[key]
    GameTooltip:SetOwner(owner,"ANCHOR_TOP")
    GameTooltip:SetText(owner.title)
    if key=="gold" then
        GameTooltip:AddDoubleLine("On hand",E.Money(value))
        if initialGold then GameTooltip:AddDoubleLine("Since login",E.Signed(value-initialGold)) end
    elseif key~="bag" and not cache then
        GameTooltip:AddLine(key=="bank" and "Visit the bank to cache items." or "Open your auctions at the AH.")
    else
        if cache then GameTooltip:AddDoubleLine("Last checked",E.CacheTime(cache)) end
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
        GameTooltip:AddDoubleLine("Market value",E.Money(E.HasPrices() and value))
        for _,item in ipairs(top) do
            GameTooltip:AddDoubleLine(E.ItemInfo(item.id).." ×"..item.n,E.Money(item.amount),1,1,1,unpack(E.colors.gold))
        end
        GameTooltip:AddLine(key=="ah" and "Active listings at market prices" or "Unbound items only",0.7,0.7,0.7)
    end
    if value and t.net>0 and E.HasPrices() and (key=="gold" or key=="bag" or cache) then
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
            GameTooltip:AddLine("Bound items, equipment and mail are not included.",0.75,0.75,0.75,true)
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
    ns.holdingsChanged(true,true)
    if not E.Enabled("wealth") then
        if window then window:Hide() end
        if ticker then ticker:Cancel();ticker=nil end
        return
    end
    for id=0,lastBag do dirtyBags[id]=true end
    if bankOpen then dirty.bank=true end
    if auctionOpen then dirty.auctions=true end
    Queue()
    if not ticker then ticker=C_Timer.NewTicker(900,function() Queue() end) end
end

function ns.wealthEvent(name,bag)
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
    if name=="BANKFRAME_OPENED" then bankOpen=true;Queue("bank")
    elseif name=="BANKFRAME_CLOSED" then bankOpen=false
    elseif name=="AUCTION_HOUSE_SHOW" then auctionOpen=true
    elseif name=="AUCTION_HOUSE_CLOSED" then auctionOpen=false
    elseif not E.Enabled("wealth") then return
    elseif name=="OWNED_AUCTIONS_UPDATED" then Queue("auctions")
    elseif name=="BAG_UPDATE" then
        if E.Number(bag) and bag<=lastBag then dirtyBags[bag]=true
        elseif bankOpen then dirty.bank=true end
    elseif name=="BAG_UPDATE_DELAYED" then
        if next(dirtyBags) or dirty.bank then Queue() end
    elseif name=="PLAYERBANKSLOTS_CHANGED" or name=="BANK_TABS_CHANGED" then Queue("bank")
    elseif name=="PLAYER_MONEY" or next(dirty) or next(dirtyBags) then Queue() end
end
