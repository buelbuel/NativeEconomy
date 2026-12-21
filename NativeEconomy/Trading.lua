local _,ns=...
local E=ns.economy
local modes={"All opportunities","Resale","Below median","Low supply","Price increases","Price decreases"}
local hints={"Resale gaps, discounts, low supply and price moves","Best positive total after the 5% cut",
    "Below the prior 7-day asking median","Five or fewer units in the observed results",
    "Above the previous recorded ask","Below the previous recorded ask"}
local mode,filters=1,{}
local function Favorite(id,b)
    local _,token=E.CopyKey(E.BookKey(id,b))
    return NativeEconomyCharacterDB.favorites[token]~=nil
end
function E.RefilterTrades(batch)
    return filters.watch and batch.favorites or filters.owned and (batch.inventory or batch.auctions)
end
function E.Trade(id)
    local a=E.Analysis(id)
    if not a then return end
    local match=mode==1 and (a.gain or a.below or a.low or a.up or a.down)
        or mode==2 and a.gain or mode==3 and a.below or mode==4 and a.low
        or mode==5 and a.up or mode==6 and a.down
    if not match or filters.watch and not Favorite(id,a.book)
        or filters.owned and (E.OwnedQuantity(id) or 0)<=0 then return end
    if (filters.profit or filters.roi or filters.cap) and not a.gain then return end
    if filters.profit and a.gain<filters.profit*100 or filters.roi and a.roi<filters.roi
        or filters.cap and a.cost>filters.cap*100 then return end
    return a
end
function E.TradeRow(item,a)
    item.trade,item.ask,item.gain=a,a.ask,a.gain
    item.quantity=mode==4 and a.book.total or a.quantity
    item.nextAsk=(mode==3 and a.median) or (mode>=5 and a.previous) or a.target or a.median or a.previous
end
function E.TradeTip(tip,a)
    tip:AddLine(hints[mode],.8,.82,.84,true)
    tip:AddLine(a.source.." · "..date("%d.%m %H:%M:%S",a.at).." · "..math.floor((time()-a.at)/60).."m old")
    tip:AddDoubleLine(a.book.commodity and "Supply / result rows" or "Supply / buyout listings",a.book.total.." / "..a.book.rows)
    if a.book.key then
        local key=a.book.key
        tip:AddLine(("Level %d · suffix %d · species %d"):format(key.itemLevel,key.itemSuffix,key.battlePetSpeciesID))
    elseif a.book.suffix and a.book.suffix~=0 then tip:AddLine("Item suffix "..a.book.suffix) end
    tip:AddDoubleLine("Prior asks · 7d median ("..a.samples..")",E.Money(a.median))
    tip:AddDoubleLine("Previous ask",E.Money(a.previous))
    if a.book.at and not a.book.commodity then tip:AddLine("History groups variants by base item ID.",.8,.8,.8) end
    if a.gain then
        tip:AddDoubleLine("Investment · "..a.quantity.." units",E.Money(a.cost))
        tip:AddDoubleLine("Resale target / unit",E.Money(a.target))
        tip:AddDoubleLine("Net after 5% commission",E.Money(a.net))
        tip:AddDoubleLine("Estimated total · "..string.format("%.1f%% ROI",a.roi),E.Signed(a.gain))
        tip:AddDoubleLine("Estimated per unit",E.Money(a.unit))
        local deposit,hours=E.ResaleDeposit(a)
        if deposit then
            tip:AddDoubleLine("Est. refundable deposit · "..hours.."h",E.Money(deposit))
            tip:AddDoubleLine("Loss on expiry",E.Money(deposit))
        else tip:AddLine("Deposit unknown. Expiry can cost the deposit.",.85,.78,.62,true) end
    end
    if a.book.own then tip:AddLine(a.book.own.." own or shared units excluded from acquisition.") end
    if a.book.uncertain then tip:AddLine("Seller unknown on some lots. Check for your own auctions.",1,.78,.5,true) end
    if a.book.mixed then tip:AddLine("Mixed or unverified variants. Search one variant for resale estimates.",1,.78,.5,true) end
    tip:AddLine("Asking prices only. Verify variants, stacks and demand before trading.",.75,.76,.78,true)
end

function E.TradeControls(f,refresh,selected)
    local bar=CreateFrame("Frame",nil,f.list)
    bar:SetPoint("TOPLEFT",20,-72)
    bar:SetSize(468,24)
    local popup=CreateFrame("Frame",nil,bar)
    popup:SetPoint("TOPLEFT",0,-25)
    popup:SetSize(280,211)
    popup:SetFrameStrata("FULLSCREEN_DIALOG")
    popup:SetFrameLevel(f:GetFrameLevel()+550)
    popup:EnableMouse(true)
    local bg=popup:CreateTexture(nil,"BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(.09,.095,.105,1)
    popup:Hide()
    local function Toggle(button,key,title)
        button:SetText((filters[key] and "✓ " or "")..title)
    end
    local fields={}
    for i,pair in ipairs({{"watch","Watchlist only"},{"owned","Owned only"}}) do
        local key,title=unpack(pair)
        local button=E.Button(popup,title,10+(i-1)*131,-10,128,function(self)
            filters[key]=not filters[key] or nil
            Toggle(self,key,title)
            refresh()
        end)
        fields[key]=button
    end
    for i,pair in ipairs({{"profit","Min total profit (silver)"},{"roi","Min ROI (%)"},{"cap","Max investment (silver)"}}) do
        local key,title=unpack(pair)
        local y=-47-(i-1)*33
        E.Text(popup,"GameFontHighlightSmall",12,y-4,164):SetText(title)
        local box=CreateFrame("EditBox",nil,popup,"InputBoxTemplate")
        box:SetSize(80,22)
        box:SetPoint("TOPRIGHT",-15,y)
        box:SetAutoFocus(false)
        box:SetNumeric(true)
        box:SetMaxLetters(9)
        box:SetScript("OnEscapePressed",box.ClearFocus)
        E.StyleControl(box,"input")
        fields[key]=box
    end
    E.Text(popup,"GameFontDisableSmall",12,-148,255):SetText("Zero or blank removes a limit.")
    local function Apply()
        for _,k in ipairs({"profit","roi","cap"}) do
            local n=fields[k]:GetNumber()
            filters[k]=n>0 and n or nil
        end
        popup:Hide()
        refresh()
    end
    E.Button(popup,"Apply",12,-176,120,Apply)
    local function Reset()
        wipe(filters)
        mode=1
        bar.mode:SetText(modes[1])
        fields.watch:SetText("Watchlist only")
        fields.owned:SetText("Owned only")
        for _,k in ipairs({"profit","roi","cap"}) do fields[k]:SetText("") end
        Apply()
    end
    E.Button(popup,"Reset",143,-176,124,Reset)
    local menu=CreateFrame("Frame",nil,bar)
    menu:SetPoint("TOPLEFT",0,-25)
    menu:SetSize(166,154)
    menu:SetFrameLevel(popup:GetFrameLevel())
    menu:EnableMouse(true)
    local background=menu:CreateTexture(nil,"BACKGROUND")
    background:SetAllPoints()
    background:SetColorTexture(.09,.095,.105,1)
    menu:Hide()
    bar.mode=E.Button(bar,modes[1],0,0,166,function()
        popup:Hide()
        menu:SetShown(not menu:IsShown())
    end)
    for i,title in ipairs(modes) do
        local button=E.Button(menu,title,4,-4-(i-1)*24,158,function()
            mode=i
            bar.mode:SetText(title)
            menu:Hide()
            E.HideTip()
            refresh()
        end)
        button:SetScript("OnEnter",function(self)
            local tip=E.Tooltip()
            tip:SetOwner(self,"ANCHOR_RIGHT")
            tip:SetText(title)
            tip:AddLine(hints[i],1,1,1,true)
            tip:Show()
        end)
        button:SetScript("OnLeave",E.HideTip)
    end
    E.Button(bar,"Filters",170,0,81,function()
        menu:Hide()
        popup:SetShown(not popup:IsShown())
    end)
    bar.scan=E.Button(bar,"Scan AH",255,0,121,E.StartScan)
    E.Button(bar,"Reset",380,0,88,function()
        menu:Hide()
        f.search.box:SetText("")
        Reset()
    end)
    local function Action(action)
        local item=selected()
        if not item then return end
        local ok,reason=pcall(E.MarketAction,item.id,action)
        if not ok then reason="Auction House action unavailable. Check the native window." end
        if reason then bar.notice,bar.noticeUntil=reason,time()+5;f.note:SetText(reason)
        elseif action=="favorite" then bar:Favorite(item)
        elseif not f.docked then f:Hide() end
    end
    local actions=CreateFrame("Frame",nil,f.detail)
    actions:SetSize(510,23)
    actions:SetPoint("BOTTOMLEFT",20,53)
    E.Button(actions,"Search in AH",0,0,130,function() Action("search") end)
    local favorite=E.Button(actions,"Add to Watchlist",135,0,185,function() Action("favorite") end)
    E.Button(actions,"Sell owned item",325,0,150,function() Action("sell") end)
    function bar:Favorite(item)
        if not item or not item.trade then return end
        local b=item.trade.book
        local known=Favorite(item.id,b)
        if not InCombatLockdown() and AuctionHouseFrame and AuctionHouseFrame:IsShown() and C_AuctionHouse.FavoritesAreAvailable() then
            local state=C_AuctionHouse.IsFavoriteItem(E.BookKey(item.id,b))
            if not issecretvalue(state) then known=state end
        end
        favorite:SetText(known and "Remove from Watchlist" or "Add to Watchlist")
    end
    function bar:Activate(active)
        self:SetShown(active)
        actions:SetShown(active)
        menu:Hide()
        popup:Hide()
        f.scroll:SetPoint("TOPLEFT",20,active and -123 or -96)
        f.scroll:SetPoint("BOTTOMLEFT",20,active and 62 or 46)
        f.detail.plot:SetPoint("BOTTOMRIGHT",-20,active and 112 or 98)
        f.detail.plot.start=nil
        self.coverage:SetShown(active)
    end
    bar.coverage=E.Text(f.list,"GameFontDisableSmall",20,0,468)
    bar.coverage:ClearAllPoints()
    bar.coverage:SetPoint("BOTTOMLEFT",20,36)
    function bar:Status()
        if not self:IsVisible() then return end
        if self.timer then self.timer:Cancel() end
        local enabled,label,hint,tick=E.ScanState()
        self.timer=tick and C_Timer.NewTimer(1,function() self:Status() end) or nil
        self.scan:SetEnabled(enabled)
        self.scan:SetText(label)
        local _,_,count=E.DepthSources()
        local db=E.LocalScans()
        local scan=db and db.hours[#db.hours]
        local found=self.found or 0
        local busy=label=="Scanning…" or label=="Requesting…"
        self.coverage:SetText(("%d matches  ·  %d books  ·  Last scan %s"):format(found,count,scan and date("%d.%m %H:%M",scan.at) or "—"))
        local notice=self.notice and time()<self.noticeUntil and self.notice
        f.note:SetText(busy and hint or notice or self.working and "Analyzing market…" or hints[mode])
        if found==0 then
            local msg
            if busy then msg="Scan in progress · "..hint
            elseif self.working then msg="Analyzing market…"
            elseif count==0 then
                local at=math.max(scan and scan.at or 0,db and db.lastDetail or 0)
                msg=at>0 and time()-at>=3600 and "Market data expired" or at==0 and not E.HasPrices() and "Auction House not scanned" or "Market depth unavailable"
            elseif mode~=1 or next(filters) or f.search.box:GetText()~="" then msg="No opportunities match these filters. Choose Reset."
            else msg="No qualifying opportunities in the available data." end
            if not busy and not self.working then msg=msg.."\n"..(enabled and "Choose Scan AH or search an item in the Auction House." or hint or label) end
            f.empty:SetText(msg)
        end
    end
    bar:SetScript("OnHide",function(self)
        menu:Hide()
        popup:Hide()
        if self.timer then self.timer:Cancel();self.timer=nil end
    end)
    function ns.marketStatus() bar:Status() end
    return bar
end
