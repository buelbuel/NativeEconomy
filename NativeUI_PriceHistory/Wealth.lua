local _,ns=...
local E=ns.economy
local db,market,window,bankOpen,auctionOpen
local bags,dirty,queued={}, {}, false
local period=7
local periods={1,7,30,90}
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
    f.net:SetText(loaded and E.Money(t.net) or "—")
    f.netLabel:SetText("Net worth")
    local parts={t.gold,loaded and t.bag or nil,loaded and db.bank and t.bank or nil,loaded and db.auctions and t.ah or nil}
    local sum=0
    for i=1,4 do sum=sum+(parts[i] or 0) end
    local offset=0
    for i,row in ipairs(f.assets) do
        local v=parts[i]
        row.value:SetText(E.Money(v))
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
    f.coverage:SetTextColor(t.complete and 0.65 or 1,t.complete and 0.9 or 0.75,t.complete and 0.65 or 0.35)
    f.status:SetText(E.PriceStatus())
    for days,b in pairs(f.periodButtons) do b:SetEnabled(days~=period) end
    f.plot.samples=nil
    for _,r in pairs(f.markers) do r:Hide() end
    f.plot.lastSample=nil
    if GameTooltip:GetOwner()==f.plot then GameTooltip:Hide() end
    for _,r in ipairs(f.lines) do r:Hide() end
    for _,r in ipairs(f.dots) do r:Hide() end
    for _,r in ipairs(f.grid) do r:Hide() end
    for _,r in ipairs(f.ylabels) do r:Hide() end
    for _,r in ipairs(f.xlabels) do r:Hide() end
    f.empty:Hide()
    f.cross:Hide()
    local now=Now()
    local start=now-period*86400
    local step=period==1 and 900 or period==7 and 3600 or period==30 and 21600 or 86400
    local series={net={},gold={}}
    local low,high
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
        for _,p in ipairs(series[key]) do
            low=low and math.min(low,p[key]) or p[key]
            high=high and math.max(high,p[key]) or p[key]
        end
    end
    if not low then f.empty:Show();return end
    local interval=math.max(1,(high-low)/3)
    local power=10^math.floor((math.log(interval)/math.log(10)))
    local normalized=interval/power
    local tick=(normalized<=1 and 1 or normalized<=2 and 2 or normalized<=5 and 5 or 10)*power
    low=math.max(0,math.floor(low/tick)*tick)
    high=math.max(low+3*tick,math.ceil(high/tick)*tick)
    high=low+math.ceil((high-low)/3/tick)*3*tick
    local w,h=f.plot:GetWidth(),f.plot:GetHeight()
    if w<=0 or h<=0 then return end
    f.plot.samples,f.plot.start,f.plot.finish,f.plot.low,f.plot.high=series,start,now,low,high
    for i=1,4 do
        local y=h*(i-1)/3
        local grid,label=f.grid[i],f.ylabels[i]
        grid:ClearAllPoints();grid:SetPoint("BOTTOMLEFT",f.plot,"BOTTOMLEFT",0,y);grid:SetWidth(w);grid:Show()
        label:ClearAllPoints();label:SetPoint("RIGHT",f.plot,"BOTTOMLEFT",-7,y)
        label:SetText(E.AxisMoney(low+(high-low)*(i-1)/3));label:Show()
    end
    for i,label in ipairs(f.xlabels) do
        local fraction=(i-1)/2
        label:ClearAllPoints()
        label:SetPoint(i==1 and "TOPLEFT" or i==3 and "TOPRIGHT" or "TOP",f.plot,"BOTTOMLEFT",fraction*w,-8)
        label:SetText(date(period==1 and "%H:%M" or "%d.%m",start+fraction*(now-start)))
        label:Show()
    end
    local used,dots=0,0
    for _,key in ipairs({"net","gold"}) do
        local prev
        for _,p in ipairs(series[key]) do
            local x=(p.at-start)/(now-start)*w
            local y=(p[key]-low)/(high-low)*h
            local partial=key=="net" and p.partial
            local r,g,b=1,0.74,0.14
            if key=="net" then r,g,b=0.35,0.78,1 end
            dots=dots+1
            local dot=f.dots[dots] or f.plot:CreateTexture(nil,"OVERLAY")
            f.dots[dots]=dot
            dot:SetSize(3,3);dot:SetColorTexture(r,g,b,partial and 0.65 or 1)
            dot:ClearAllPoints();dot:SetPoint("CENTER",f.plot,"BOTTOMLEFT",x,y);dot:Show()
            if prev then
                used=used+1
                local line=f.lines[used] or f.plot:CreateLine(nil,"ARTWORK")
                f.lines[used]=line
                line:SetColorTexture(r,g,b,p.at-prev[3]>step*2.5 and 0.45 or (partial and 0.75 or 0.95))
                line:SetThickness(1.5)
                line:SetStartPoint("BOTTOMLEFT",prev[1],prev[2]);line:SetEndPoint("BOTTOMLEFT",x,y);line:Show()
            end
            prev={x,y,p.at}
        end
    end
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
        local f=E.Panel("NativeUIEconomyFrame","Economy",560,402)
        window=f
        E.Position(f,"dashboard")
        f.netLabel=E.Text(f,"GameFontHighlightSmall",20,-37,240)
        f.netLabel:SetTextColor(0.35,0.78,1)
        f.net=E.Text(f,"GameFontHighlightLarge",20,-53,250)
        f.net:SetTextColor(0.35,0.78,1)
        f.assets={}
        f.distribution=CreateFrame("Frame",nil,f)
        f.distribution:SetSize(520,10);f.distribution:SetPoint("TOPLEFT",20,-83)
        local bg=f.distribution:CreateTexture(nil,"BACKGROUND")
        bg:SetAllPoints();bg:SetColorTexture(0.16,0.16,0.16,1)
        local colors={{1,0.74,0.14},{0.10,0.85,0.73},{0.87,0.38,0.95},{0.50,0.90,0.25}}
        for i,name in ipairs({"Liquid gold","Inventory","Bank","Auctions"}) do
            local x=20+(i-1)*130
            local color=colors[i]
            local segment=f.distribution:CreateTexture(nil,"ARTWORK")
            segment:SetHeight(10);segment:SetColorTexture(unpack(color));segment:Hide()
            local swatch=f:CreateTexture(nil,"ARTWORK")
            swatch:SetSize(8,8);swatch:SetPoint("TOPLEFT",x,-102);swatch:SetColorTexture(unpack(color))
            E.Text(f,"GameFontHighlightSmall",x+13,-100,116):SetText(name)
            local value=E.Text(f,"GameFontHighlightSmall",x+13,-115,116)
            value:SetWordWrap(false)
            if i==1 then value:SetTextColor(1,0.74,0.14) end
            f.assets[i]={segment=segment,value=value}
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
            if not E.HasPrices() then GameTooltip:AddLine("No market snapshot available.",1,0.7,0.3,true) end
            for _,note in ipairs(ValuationReasons(t,Now())) do GameTooltip:AddLine(note,1,0.75,0.35,true) end
            local list=t.missingItems
            table.sort(list,function(a,b)
                if a.location~=b.location then return a.location<b.location end
                return a.id<b.id
            end)
            if #list>0 then
                GameTooltip:AddLine("Items without a known unit price:",1,0.82,0.35)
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
        E.Text(f,"GameFontNormal",20,-148,180):SetText("History")
        f.periodButtons={}
        for i,p in ipairs(periods) do
            local v=p
            f.periodButtons[v]=E.Button(f,p==1 and "24h" or p.."d",288+(i-1)*64,-142,60,function() period=v;Render() end)
        end
        f.plot=CreateFrame("Frame",nil,f)
        f.plot:SetPoint("TOPLEFT",78,-181);f.plot:SetPoint("BOTTOMRIGHT",-20,82)
        E.StyleChart(f.plot)
        f.lines,f.dots,f.markers,f.grid,f.ylabels={},{},{},{},{}
        for i=1,4 do
            local grid=f.plot:CreateTexture(nil,"BACKGROUND",nil,1)
            grid:SetHeight(1);grid:SetColorTexture(0.6,0.6,0.6,0.16);f.grid[i]=grid
            f.ylabels[i]=f.plot:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall")
        end
        f.plot:EnableMouse(true)
        for _,key in ipairs({"net","gold"}) do
            local marker=f.plot:CreateTexture(nil,"OVERLAY",nil,2)
            marker:SetSize(7,7);marker:SetColorTexture(key=="net" and 0.35 or 1,key=="net" and 0.78 or 0.74,key=="net" and 1 or 0.14,1);marker:Hide();f.markers[key]=marker
        end
        f.xlabels={}
        for i=1,3 do f.xlabels[i]=f.plot:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall") end
        f.empty=f.plot:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall")
        f.empty:SetPoint("CENTER");f.empty:SetText("No recorded history yet.");f.empty:Hide()
        f.cross=f.plot:CreateTexture(nil,"OVERLAY")
        f.cross:SetWidth(1);f.cross:SetColorTexture(1,1,1,0.22);f.cross:Hide()

        f.status=E.Text(f,"GameFontHighlightSmall",20,-354,340)
        f.scanHint=E.Text(f,"GameFontDisableSmall",20,-375,340)
        f.scan=E.Button(f,"Scan AH",380,-349,160,E.StartScan)
        local load=E.Button(f,"Import online history",380,-373,160,E.LoadDownloadedPrices)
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
        local function HideHover(plot)
            plot:SetScript("OnUpdate",nil)
            plot.lastSample=nil
            for _,r in pairs(f.markers) do r:Hide() end
            f.cross:Hide()
            if GameTooltip:GetOwner()==plot then GameTooltip:Hide() end
        end
        local function Hover(plot,elapsed)
            plot.elapsed=(plot.elapsed or 0)+elapsed
            if plot.elapsed<0.05 then return end
            plot.elapsed=0
            local w,h=plot:GetWidth(),plot:GetHeight()
            if not plot.samples or w<=0 or h<=0 or not plot:GetLeft() then return end
            local mouseX=GetCursorPosition()
            local x=math.max(0,math.min(w,mouseX/plot:GetEffectiveScale()-plot:GetLeft()))
            local stamp=plot.start+x/w*(plot.finish-plot.start)
            local nearest,distance
            for _,series in pairs(plot.samples) do
                for _,p in ipairs(series) do
                    local d=math.abs(p.at-stamp)
                    if not distance or d<distance then nearest,distance=p,d end
                end
            end
            if not nearest or (nearest==plot.lastSample and GameTooltip:IsShown() and GameTooltip:GetOwner()==plot) then return end
            plot.lastSample=nearest
            local sx=(nearest.at-plot.start)/(plot.finish-plot.start)*w
            f.cross:ClearAllPoints();f.cross:SetPoint("BOTTOM",plot,"BOTTOMLEFT",sx,0)
            f.cross:SetHeight(h);f.cross:Show()
            for _,key in ipairs({"net","gold"}) do
                local marker=f.markers[key]
                if E.Number(nearest[key]) then
                    local sy=(nearest[key]-plot.low)/(plot.high-plot.low)*h
                    marker:ClearAllPoints();marker:SetPoint("CENTER",plot,"BOTTOMLEFT",sx,sy);marker:Show()
                else marker:Hide() end
            end
            GameTooltip:SetOwner(plot,"ANCHOR_CURSOR")
            GameTooltip:SetText(date("%d.%m.%Y %H:%M",nearest.at))
            if E.Number(nearest.net) then GameTooltip:AddDoubleLine("Net worth",E.Money(nearest.net),0.35,0.78,1,1,1,1) end
            if E.Number(nearest.gold) then GameTooltip:AddDoubleLine("Liquid gold",E.Money(nearest.gold),1,0.74,0.14,1,1,1) end
            if nearest.partial and E.Number(nearest.net) then
                local reason=nearest.reason
                GameTooltip:AddLine(type(reason)=="string" and reason~="" and reason or "Historical estimate: reason not recorded.",1,0.75,0.35,true)
            end
            GameTooltip:Show()
        end
        f.plot:SetScript("OnEnter",function(self) self.elapsed=1;self:SetScript("OnUpdate",Hover);Hover(self,0) end)
        f.plot:SetScript("OnLeave",HideHover)
        f.plot:SetScript("OnHide",HideHover)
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

local event=CreateFrame("Frame")
for _,name in ipairs({"PLAYER_LOGIN","PLAYER_MONEY","BAG_UPDATE_DELAYED","BANKFRAME_OPENED","BANKFRAME_CLOSED",
    "PLAYERBANKSLOTS_CHANGED","PLAYERBANKBAGSLOTS_CHANGED","AUCTION_HOUSE_SHOW","AUCTION_HOUSE_CLOSED",
    "OWNED_AUCTIONS_UPDATED","PLAYER_REGEN_ENABLED"}) do pcall(event.RegisterEvent,event,name) end
event:SetScript("OnEvent",function(self,name)
    if name=="PLAYER_LOGIN" then
        if type(NativeUIPriceEconomyDB)~="table" then NativeUIPriceEconomyDB={} end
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
    elseif name=="PLAYERBANKSLOTS_CHANGED" or name=="PLAYERBANKBAGSLOTS_CHANGED" then Queue("bank")
    else Queue() end
end)
