local _,ns=...
local E=ns.economy
local db,market,window,bankOpen,auctionOpen
local bags,dirty,queued={}, {}, false
local function Now() return time() end
local function ReadBag(id,out)
    if not E.Number(id) and id~=BANK_CONTAINER then return false end
    local slots=C_Container.GetContainerNumSlots(id)
    if not E.Number(slots) then return false end
    for slot=1,slots do
        local info=C_Container.GetContainerItemInfo(id,slot)
        if E.Table(info) and E.Number(info.itemID) and E.Number(info.stackCount)
            and not (issecretvalue and issecretvalue(info.isBound)) and info.isBound==false then
            out[info.itemID]=(out[info.itemID] or 0)+info.stackCount
        end
    end
    return true
end
local function ScanBags()
    if InCombatLockdown() then return end
    local items={}
    local last=NUM_TOTAL_BAG_FRAMES or NUM_BAG_FRAMES or 4
    for id=0,last do if not ReadBag(id,items) then return end end
    bags=items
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
        local first=(NUM_TOTAL_BAG_FRAMES or NUM_BAG_FRAMES or 4)+1
        for id=first,first+n-1 do if not ReadBag(id,items) then return end end
    else return end
    db.bank={items=items,at=Now()}
end
local function ScanAuctions()
    if not auctionOpen then return end
    local rows=C_AuctionHouse.GetOwnedAuctions()
    if not E.Table(rows) then return end
    local active={}
    for _,a in ipairs(rows) do
        if E.Table(a) and not (issecretvalue and issecretvalue(a.status)) and a.status==Enum.AuctionStatus.Active and E.Table(a.itemKey)
            and E.Number(a.itemKey.itemID) and E.Number(a.quantity) then
            active[#active+1]={id=a.itemKey.itemID,quantity=a.quantity,
                expires=E.Number(a.timeLeftSeconds) and Now()+a.timeLeftSeconds or nil}
        end
    end
    db.auctions={rows=active,at=Now()}
end
local function Value(items,location,missingItems)
    local sum,unknown=0,0
    for id,n in pairs(items or {}) do
        local p=E.Price(id)
        if p then sum=sum+p*n else
            unknown=unknown+n
            missingItems[#missingItems+1]={id=id,count=n,location=location}
        end
    end
    return sum,unknown
end
local function Totals()
    local gold=GetMoney()
    if not E.Number(gold) then return end
    local missingItems={}
    local bag,missing=Value(bags,"Inventory",missingItems)
    local bank,bankMissing=Value(db.bank and db.bank.items,"Bank",missingItems)
    local auctions,expired={},0
    for _,a in ipairs(db.auctions and db.auctions.rows or {}) do
        if a.expires and a.expires<=Now() then expired=expired+1
        else auctions[a.id]=(auctions[a.id] or 0)+a.quantity end
    end
    local ah,ahMissing=Value(auctions,"Auctions",missingItems)
    local complete=E.HasPrices() and db.bank and db.auctions and missing+bankMissing+ahMissing==0 and expired==0
        and Now()-db.bank.at<3600 and Now()-db.auctions.at<3600
    return {gold=gold,bag=bag,bank=bank,ah=ah,net=gold+bag+bank+ah,
        unknown=missing+bankMissing+ahMissing,missingItems=missingItems,complete=not not complete,expired=expired}
end
local function ValuationReasons(t,now)
    local notes={}
    if not E.HasPrices() then notes[#notes+1]="No market prices" end
    if t.unknown>0 then notes[#notes+1]=t.unknown.." unpriced units" end
    if not db.bank then notes[#notes+1]="Bank not visited"
    elseif now-db.bank.at>=3600 then notes[#notes+1]="Bank cache older than 1h" end
    if not db.auctions then notes[#notes+1]="AH not visited"
    elseif now-db.auctions.at>=3600 then notes[#notes+1]="AH cache older than 1h" end
    if t.expired>0 then notes[#notes+1]=t.expired.." expired cached auctions" end
    return notes
end
local function Save()
    if not db or not E.Enabled("wealth") then return end
    local totals=Totals()
    if not totals then return end
    local now=Now()
    local history=db.history
    local key=math.floor(now/900)
    local point={at=now,gold=totals.gold,net=E.HasPrices() and totals.net or nil,
        partial=not totals.complete,market=market,
        reason=table.concat(ValuationReasons(totals,now),"; ")}
    local previous=history[#history]
    if previous and previous.market==market and math.floor(previous.at/900)==key then
        if previous.gold==point.gold and previous.net==point.net and previous.partial==point.partial and previous.reason==point.reason then return end
        -- Preserve the first observation and the latest changed value
        -- per 15-minute bucket (at most two samples per bucket).
        local first=history[#history-1]
        if first and first.market==market and math.floor(first.at/900)==key then
            history[#history]=point
        else
            history[#history+1]=point
        end
    else history[#history+1]=point end
    local first=1
    while history[first] and history[first].at<now-90*86400 do first=first+1 end
    if first>1 then
        local out={}
        for i=first,#history do out[#out+1]=history[i] end
        db.history=out
    end
end

local function Render()
    if not window or not window:IsVisible() or not db then return end
    local t=Totals()
    if not t then return end
    local f=window
    local loaded=E.HasPrices()
    E.Value(f.net, loaded and t.net, E.colors.net)
    local parts={t.gold,loaded and t.bag or nil,loaded and db.bank and t.bank or nil,loaded and db.auctions and t.ah or nil}
    local sum=0
    for i=1,4 do sum=sum+(parts[i] or 0) end
    local offset=0
    for i,row in ipairs(f.assets) do
        local v=parts[i]
        E.Value(row.value, v, row.color)
        local width=sum>0 and f.distribution:GetWidth()*(v or 0)/sum or 0
        row.segment:ClearAllPoints()
        row.segment:SetPoint("TOPLEFT",f.distribution,"TOPLEFT",offset,0)
        row.segment:SetWidth(math.max(0.01,width))
        row.segment:SetShown(width>0)
        offset=offset+width
    end
    f.distribution:SetAlpha(loaded and 1 or 0.4)
    f.valuation=t
    local notes=ValuationReasons(t,Now())
    local status=t.complete and "All tracked assets priced" or (notes[1] or "Valuation details")
    if not t.complete and #notes>1 then status=status.." +"..(#notes-1) end
    f.coverage:SetText(status.."  (?)")
    f.coverage:SetTextColor(unpack(t.complete and E.colors.auctions or E.colors.missing))
    f.status:SetText(E.PriceStatus())
    local period=f.plot.days
    local now=Now()
    local start=now-period*86400
    local step=period==1 and 900 or period==7 and 3600 or period==30 and 21600 or 86400
    local series={net={},gold={}}
    for _,key in ipairs({"net","gold"}) do
        local bucket={}
        for _,p in ipairs(db.history) do
            if p.at>=start and p.at<=now and (key=="gold" or p.market==market) and E.Number(p[key]) then
                local k=math.floor(p.at/step)
                local b=bucket[k]
                if not b then b={first=p,last=p};bucket[k]=b
                else b.last=p end
            end
        end
        local keys={}
        for k in pairs(bucket) do keys[#keys+1]=k end
        table.sort(keys)
        for _,k in ipairs(keys) do
            local b=bucket[k]
            local points=series[key]
            points[#points+1]=b.first
            if b.last~=b.first then points[#points+1]=b.last end
        end
    end
    f.plot:Draw({
        {key="net", label="Net Worth", color=E.colors.net, points=series.net},
        {key="gold", label="Gold", color=E.colors.gold, points=series.gold},
    },start,now,step)
end
local function Flush()
    queued=false
    if not db or not E.Enabled("wealth") or InCombatLockdown() then return end
    local work=dirty;dirty={}
    if work.bags then ScanBags() end
    if work.bank then ScanBank() end
    if work.auctions then ScanAuctions() end
    Save();Render()
end
local function Queue(key)
    if key then dirty[key]=true end
    if not db or not E.Enabled("wealth") or queued or InCombatLockdown() then return end
    queued=true
    C_Timer.After(0.5,Flush)
end
function ns.openWealth()
    if not E.Enabled("wealth") then print("NativeUI | Wealth tracking is disabled in Settings.");return end
    if not db or InCombatLockdown() then return end
    if not window then
        local f=E.Panel("NativeUIEconomyFrame","Economy","dashboard")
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
            f.assets[i]={segment=segment,value=value,color=color}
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
            for _,note in ipairs(ValuationReasons(t,Now())) do GameTooltip:AddLine(note,unpack(E.colors.missing)) end
            local list=t.missingItems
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
            local function seen(v) return v and date("%d.%m %H:%M",v.at) or "Not visited" end
            GameTooltip:AddDoubleLine("Bank last checked",seen(db.bank),1,1,1,0.8,0.8,0.8)
            GameTooltip:AddDoubleLine("AH last checked",seen(db.auctions),1,1,1,0.8,0.8,0.8)
            if t.expired>0 then GameTooltip:AddLine(t.expired.." expired cached auctions excluded.",1,0.7,0.3,true) end
            GameTooltip:AddLine("Bound items, equipment and mail are not included.",0.75,0.75,0.75,true)
            GameTooltip:Show()
        end)
        coverage:SetScript("OnLeave",function() GameTooltip:Hide() end)
        f.plot=E.Chart(f,7,Render)
        f.status=E.Text(f,"GameFontHighlightSmall",20,-363,340)
        f.scanHint=E.Text(f,"GameFontDisableSmall",20,-389,340)
        f.scan=E.Button(f,"Scan AH",-20,46,160,E.StartScan,"BOTTOMRIGHT")
        local load=E.Button(f,"Import online history",-20,20,160,E.LoadDownloadedPrices,"BOTTOMRIGHT")
        f.import=load
        local ticker
        f:HookScript("OnShow",function()
            ns.scanStatusChanged()
            if ticker then ticker:Cancel() end
            ticker=C_Timer.NewTicker(1,ns.scanStatusChanged)
        end)
        f:HookScript("OnHide",function()
            if ticker then ticker:Cancel();ticker=nil end
        end)
        load:SetScript("OnEnter",function(self)
            GameTooltip:SetOwner(self,"ANCHOR_TOP");GameTooltip:SetText("Import online history")
            GameTooltip:AddLine("Reloads the UI to import the companion's download.",1,1,1,true);GameTooltip:Show()
        end)
        load:SetScript("OnLeave",function() GameTooltip:Hide() end)
    end
    ScanBags();Save()
    window:Show();window:Raise();Render();ns.scanStatusChanged()
end
function ns.scanStatusChanged()
    if not window or not window:IsVisible() then return end
    local enabled,label,hint=E.ScanState()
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
function ns.wealthRefresh()
    if not E.Enabled("wealth") then if window then window:Hide() end;return end
    Queue("bags")
end

function ns.wealthEvent(name)
    if name=="PLAYER_LOGIN" then
        local root=NativeUIPriceEconomyDB
        if type(root.markets)~="table" then root.markets={} end
        -- Wealth history remains visible when the companion data file is
        -- temporarily missing after an addon update.
        local realm=(GetRealmName() or ""):lower()
        local region,ruleset=realm:match("^forever%s+(%a+)%s+(%a+)$")
        local faction=UnitFactionGroup("player")
        local fallback
        if (region=="eu" or region=="us") and
            (ruleset=="normal" or ruleset=="pvp" or ruleset=="rp" or ruleset=="rppvp") and
            (faction=="Horde" or faction=="Alliance") then
            fallback=region:upper().." / "..ruleset.." / "..faction:lower()
        end
        local known=root.lastMarket
        if not known then
            for key in pairs(root.markets) do
                if key~="unknown" then
                    if known then known=nil;break end
                    known=key
                end
            end
        end
        market=E.Market() or fallback or known or "unknown"
        if market~="unknown" then root.lastMarket=market end
        root.markets[market]=root.markets[market] or {history={}}
        db=root.markets[market]
        Queue("bags")
        -- A single low-frequency event timer records idle gold/value samples.
        C_Timer.NewTicker(900,function() if E.Enabled("wealth") then Queue() end end)
        return
    end
    if not db then return end
    if name=="BANKFRAME_OPENED" then bankOpen=true;Queue("bank")
    elseif name=="BANKFRAME_CLOSED" then bankOpen=false
    elseif name=="AUCTION_HOUSE_SHOW" then auctionOpen=true
    elseif name=="AUCTION_HOUSE_CLOSED" then auctionOpen=false
    elseif name=="OWNED_AUCTIONS_UPDATED" then Queue("auctions")
    elseif name=="BAG_UPDATE_DELAYED" then Queue("bags");if bankOpen then Queue("bank") end
    elseif name=="PLAYERBANKSLOTS_CHANGED" or name=="BANK_TABS_CHANGED" then Queue("bank")
    else Queue() end
end
