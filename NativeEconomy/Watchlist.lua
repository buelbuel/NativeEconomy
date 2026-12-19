local _, ns = ...
local E = ns.economy
local window, tab, selected, timer
local sections = {"Watchlist", "Items", "Auctions", "History"}
-- One virtualized list for all four tabs. Widths include cell padding.
local layouts = {
    {{"Price","price",132}, {"Name","name",230}, {"Available","available",106}},
    {{"Price","price",120}, {"Name","name",204}, {"Bags","bag",72}, {"Bank","bank",72}},
    {{"Item","name",176}, {"Bid","bid",110}, {"Buyout","buyout",114}, {"Time","expires",68}},
    {{"Item","name",156}, {"Qty","quantity",48}, {"Type","kind",80}, {"Value","amount",90}, {"Date","at",94}},
}
local selection, sortKey, descending = {}, {"price","name","expires","at"}, {[3]=true,[4]=true}
local dirty, stalePrices = true, false
local pending = {}

local function TimeLeft(at)
    if not at then return "—" end
    local left = at-time()
    if left<=0 then return "0m" end
    if left>=3600 then return math.floor(left/3600).."h" end
    return math.ceil(left/60).."m"
end

local function SelectItem(entry)
    selected = entry
    selection[tab] = entry.token
    if tab==1 then NativeEconomyCharacterDB.watchSelection = entry.token end
    window.scroll:ForEachFrame(function(row, item)
        row.selected:SetShown(item==entry)
    end)
    if entry.id then
        window.detail:ShowItem(entry.id,entry)
    else
        window.detail:Hide()
        window:SetTitle("NativeEconomy · History · "..entry.name)
        window:SetPortraitToAsset(E.icon)
        window.empty:SetText("The invoice contains no verified item ID.")
    end
    window.empty:SetShown(not entry.id)
end

local function HoverRow(row)
    local item = row:GetElementData()
    if not item then return end
    GameTooltip:SetOwner(row,"ANCHOR_RIGHT")
    if item.id then GameTooltip:SetItemByID(item.id) else GameTooltip:SetText(item.name) end
    if item.availableAt then
        GameTooltip:AddLine("Availability · "..date("%d.%m %H:%M",item.availableAt),0.7,0.7,0.7)
    end
    if item.sold then
        GameTooltip:AddLine("Sold · excluded from owned quantity",0.3,1,0.3)
        if item.expires then GameTooltip:AddDoubleLine("Delivery",date("%d.%m %H:%M",item.expires)) end
        GameTooltip:AddDoubleLine("Incoming",E.Money(item.amount))
    elseif item.at then
        GameTooltip:AddDoubleLine("Confirmed",date("%d.%m.%Y %H:%M",item.at))
        GameTooltip:AddDoubleLine(item.kind,E.Money(item.amount))
    elseif item.uncertain then
        GameTooltip:AddLine("Unverified listing · check owned auctions",1,0.7,0.3)
    end
    GameTooltip:Show()
end

local function SetupRow(row, item)
    if not row.cells then
        row.stripe = row:CreateTexture(nil,"BACKGROUND")
        row.stripe:SetAllPoints()
        row.selected = row:CreateTexture(nil,"ARTWORK")
        row.selected:SetAllPoints()
        row.selected:SetAtlas("auctionhouse-ui-row-select")
        row.selected:SetBlendMode("ADD")
        local highlight = row:CreateTexture(nil,"HIGHLIGHT")
        highlight:SetAllPoints()
        highlight:SetAtlas("auctionhouse-ui-row-highlight")
        highlight:SetBlendMode("ADD")
        row.icon = row:CreateTexture(nil,"OVERLAY")
        row.icon:SetSize(15,15)
        row.star = row:CreateTexture(nil,"OVERLAY")
        row.star:SetSize(15,15)
        row.star:SetPoint("RIGHT",-5,0)
        row.star:SetAtlas("auctionhouse-icon-favorite")
        row.cells = {}
        for i=1,5 do
            local cell = row:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall")
            cell:SetWordWrap(false)
            row.cells[i] = cell
        end
        row:SetScript("OnClick",function(self) SelectItem(self:GetElementData()) end)
        row:SetScript("OnEnter",HoverRow)
        row:SetScript("OnLeave",GameTooltip_Hide)
        row:SetScript("OnHide",function(self) if GameTooltip:GetOwner()==self then GameTooltip:Hide() end end)
    end
    row.stripe:SetAtlas(item.index%2==1 and "auctionhouse-rowstripe-1" or "auctionhouse-rowstripe-2")
    row.selected:SetShown(item==selected)
    row.star:SetShown(tab==1)
    if item.uncached and C_Item.IsItemDataCachedByID(item.id) then
        item.name,item.icon = E.ItemInfo(item.id)
        item.uncached = nil
    end
    if item.uncached and not pending[item.id] then
        pending[item.id] = true
        window:RegisterEvent("ITEM_DATA_LOAD_RESULT")
        C_Item.RequestLoadItemDataByID(item.id)
    end
    row.icon:SetTexture(item.icon)
    local x = 0
    for i,column in ipairs(layouts[tab]) do
        local key,width = column[2],column[3]
        local cell = row.cells[i]
        local value = item[key]
        local offset,pad = 6,6
        if key=="name" then
            row.icon:SetPoint("LEFT",x+6,0)
            offset = 26
            if tab==3 and item.quantity and item.quantity>1 then value = value.." ×"..item.quantity end
            if item.sold then value = "|cff33ff33Sold:|r "..value
            elseif item.uncertain then value = "|cffffbb44? |r"..value end
        elseif key=="kind" then
            value = item.kind
        elseif key=="amount" then
            value = E.Money(value,true)
        elseif key=="at" then
            value = date("%d.%m %H:%M",value)
        elseif key=="price" then
            value = E.Money(E.Price(item.id))
        elseif key=="buyout" or key=="bid" then
            value = item.sold and key=="bid" and ((item.expires or item.amount) and "Incoming" or "Check mail") or E.Money(value)
        elseif key=="expires" then
            value = TimeLeft(value)
        else
            if key=="available" then pad = 28 end
            value = value and BreakUpLargeNumbers(value) or "—"
        end
        cell:SetPoint("LEFT",x+offset,0)
        cell:SetWidth(width-offset-pad)
        cell:SetJustifyH(key=="name" and "LEFT" or "RIGHT")
        cell:SetText(value)
        cell:SetAlpha(item.sold and 0.75 or 1)
        cell:Show()
        x = x+width
    end
    row.cells[4]:SetShown(tab~=1)
    row.cells[5]:SetShown(tab==4)
end

local function Sort(items)
    local key,reverse = sortKey[tab],descending[tab]
    table.sort(items,function(a,b)
        if key=="expires" and a.sold~=b.sold then return a.sold end
        local l,r = a[key],b[key]
        if l~=r then
            if l==nil then return false end
            if r==nil then return true end
            if reverse then return l>r end
            return l<r
        end
        if a.name~=b.name then return a.name<b.name end
        return a.token<b.token
    end)
    for i,item in ipairs(items) do item.index=i end
    local x = 0
    for i,header in ipairs(window.headers) do
        local column = layouts[tab][i]
        header:SetShown(column~=nil)
        if column then
            header:SetPoint("TOPLEFT",20+x,-46)
            header:SetWidth(column[3])
            header:SetText(column[1])
            header.arrow:SetShown(column[2]==key)
            header.arrow:SetTexCoord(0,1,reverse and 1 or 0,reverse and 0 or 1)
            x = x+column[3]
        end
    end
end

local function Populate()
    if timer then timer:Cancel(); timer=nil end
    window:UnregisterEvent("ITEM_DATA_LOAD_RESULT")
    wipe(pending)
    local items, choice = {}, nil
    local bags,bank,auctions = E.Holdings()
    local now, earliest = time(), nil
    local function Add(id,token,source)
        local name,icon
        if id then name,icon=E.ItemInfo(id,source)
        else name,icon=source.name,E.icon end
        local entry = {id=id,token=token,name=name,icon=icon}
        if sortKey[tab]=="price" then entry.price=E.Price(id) end
        if id and not (source and source.name) and not C_Item.IsItemDataCachedByID(id) then entry.uncached=true end
        items[#items+1] = entry
        if token==selection[tab] then choice=entry end
        return entry
    end
    if tab==1 then
        for token,fav in pairs(NativeEconomyCharacterDB.favorites) do
            local item = Add(fav.key.itemID,token,fav)
            item.available,item.availableAt = fav.available,fav.availableAt
        end
        window.note:SetText("Availability from the last Favorites search at the auction house.")
        window.empty:SetText("Open Favorites at the auction house to cache your list.")
    elseif tab==2 then
        local function Holding(id)
            local item = Add(id,id)
            item.bag = bags and (bags[id] or 0)
            item.bank = E.BankQuantity(bank,id) or nil
        end
        if bags then for id in pairs(bags) do Holding(id) end end
        if bank then
            for id in pairs(bank.items) do if not bags or not bags[id] then Holding(id) end end
            if bank.bound then
                for id in pairs(bank.bound) do
                    if not bank.items[id] and not (bags and bags[id]) then Holding(id) end
                end
            end
        end
        window.note:SetText("Unbound bags · Bank (incl. bound): "..E.CacheTime(bank))
        window.empty:SetText(bags and "No items cached. Visit your bank to refresh." or "Enable wealth tracking to update items.")
    elseif tab==3 then
        local function Listings(rows,sold)
            if not rows then return end
            for index,a in ipairs(rows) do
                if not a.expires or a.expires>now then
                    local item = Add(a.id,(sold and "s" or "a")..tostring(a.auctionID or a.id)..":"..index)
                    item.quantity,item.bid,item.buyout = a.quantity,a.bid,a.buyout
                    item.expires,item.sold,item.amount = a.expires,sold,a.amount
                    if sold then item.buyout=a.amount
                    else item.uncertain=auctions.held and auctions.held[a.id] end
                    if a.expires and (not earliest or a.expires<earliest) then earliest=a.expires end
                end
            end
        end
        if auctions then
            Listings(auctions.rows,false)
        end
        Listings(E.sales,true)
        window.note:SetText(E.AuctionStatus())
        window.empty:SetText("No current listings. Open your auctions at the auction house to refresh.")
    else
        for i,a in ipairs(E.transactions) do
            if a.at>=now-90*86400 then
                local item=Add(a.id,i,a)
                item.quantity,item.kind,item.amount,item.at=a.quantity,a.kind,a.amount,a.at
            end
        end
        window.note:SetText("Last 90 days · Date first confirmed · — means unavailable")
        window.empty:SetText("No confirmed transactions in the last 90 days.")
    end
    if not E.Enabled("wealth") and tab~=1 then window.note:SetText("Wealth tracking disabled · Cached data only") end
    Sort(items)
    selected = choice or items[1]
    window.empty:SetShown(not selected)
    window.scroll:SetDataProvider(CreateDataProvider(items),true)
    if selected then
        SelectItem(selected)
        window.scroll:ScrollToElementData(selected,ScrollBoxConstants.AlignNearest,0,true)
    else
        window.detail:Hide()
        window:SetTitle("NativeEconomy · "..sections[tab])
        window:SetPortraitToAsset(E.icon)
    end
    dirty, stalePrices = false, false
    if earliest then
        local function Tick()
            local left = earliest-time()
            if left<=0 then timer=nil; Populate(); return end
            window.scroll:ForEachFrame(function(row,item) row.cells[4]:SetText(TimeLeft(item.expires)) end)
            timer=C_Timer.NewTimer(math.min(60,left),Tick)
        end
        timer=C_Timer.NewTimer(math.min(60,math.max(1,earliest-now)),Tick)
    end
end

local function CreateWindow()
    local f = E.Panel("NativeEconomyWatchlistFrame","NativeEconomy","watchlist",1080)
    f:SetHeight(480)
    f:SetScale(math.min(1,(UIParent:GetWidth()-20)/1080,(UIParent:GetHeight()-30)/520))
    f.tabs = CreateFrame("Frame",nil,f,"TabSystemTemplate")
    f.tabs:SetPoint("TOPLEFT",f,"BOTTOMLEFT",14,3)
    f.tabs.minTabWidth = 100
    for _,name in ipairs(sections) do f.tabs:AddTab(name) end
    f.tabs:SetTabSelectedCallback(function(id)
        tab, f.section = id, sections[id]
        Populate()
    end)
    f.headers = {}
    for i=1,5 do
        local h = CreateFrame("Button",nil,f,"ColumnDisplayButtonShortTemplate")
        h.arrow = h:CreateTexture(nil,"OVERLAY")
        h.arrow:SetAtlas("auctionhouse-ui-sortarrow",true)
        h.arrow:SetPoint("RIGHT",-5,0)
        h:SetScript("OnClick",function()
            local key = layouts[tab][i][2]
            descending[tab] = key==sortKey[tab] and not descending[tab]
            sortKey[tab] = key
            Populate()
        end)
        f.headers[i] = h
    end
    f.scroll = CreateFrame("Frame",nil,f,"WowScrollBoxList")
    f.scroll:SetPoint("TOPLEFT",20,-66)
    f.scroll:SetPoint("BOTTOMLEFT",20,46)
    f.scroll:SetWidth(468)
    local bg = f:CreateTexture(nil,"BACKGROUND")
    bg:SetAllPoints(f.scroll)
    bg:SetAtlas("auctionhouse-background-index")
    local bar = CreateFrame("EventFrame",nil,f,"MinimalScrollBar")
    bar:SetPoint("TOPLEFT",f.scroll,"TOPRIGHT",5,0)
    bar:SetPoint("BOTTOMLEFT",f.scroll,"BOTTOMRIGHT",5,0)
    local view = CreateScrollBoxListLinearView()
    view:SetElementExtent(21)
    view:SetElementInitializer("Button",SetupRow)
    ScrollUtil.InitScrollBoxListWithScrollBar(f.scroll,bar,view)
    f.note = E.Text(f,"GameFontDisableSmall",20,-445,480)
    f.empty = E.Text(f,"GameFontHighlight",540,-232,500)
    f.empty:SetJustifyH("CENTER")
    f.detail = E.Inspector(f,NativeEconomyCharacterDB.watchPeriod or E.DefaultDays(),function(days)
        NativeEconomyCharacterDB.watchPeriod = days
    end)
    local loaded
    f:SetScript("OnEvent",function(_,_,id,success)
        if not E.Number(id) or not pending[id] then return end
        pending[id]=nil
        loaded = loaded or success
        if next(pending) then return end
        f:UnregisterEvent("ITEM_DATA_LOAD_RESULT")
        if loaded then
            loaded = nil
            Populate()
        end
    end)
    f:SetScript("OnHide",function()
        f:UnregisterEvent("ITEM_DATA_LOAD_RESULT")
        if next(pending) then dirty=true end
        if timer then timer:Cancel(); timer=nil end
        if tab==3 or tab==4 then dirty=true end
    end)
    selection[1] = NativeEconomyCharacterDB.watchSelection
    return f
end

local function RefreshDetail()
    if not window:IsVisible() then return end
    if dirty then Populate(); return end
    if stalePrices then
        window.scroll:ForEachFrame(function(row,item)
            row.cells[1]:SetText(E.Money(E.Price(item.id)))
        end)
        stalePrices=false
    end
    if selected and selected.id then window.detail:ShowItem(selected.id,selected) end
end

function ns.toggleWatchlist(target)
    if window and window:IsShown() and (not target or target==tab) then window:Hide(); return end
    if InCombatLockdown() then return end
    if not window then window=CreateWindow() end
    window:Show()
    window:Raise()
    if target or not tab then window.tabs:SetTab(target or 1)
    else RefreshDetail() end
end

local function Invalidate()
    dirty=true
    if window:IsVisible() then Populate() end
end
function ns.favoritesChanged()
    if tab==1 then Invalidate() end
end
function ns.watchPricesChanged(changed)
    if not window then return end
    if changed and tab and tab<=2 then
        if sortKey[tab]=="price" then dirty=true else stalePrices=true end
    end
    if window:IsVisible() and selected then return RefreshDetail end
end
function ns.watchHoldingsChanged(items,auctions)
    if tab==2 and items or (tab==3 or tab==4) and auctions then Invalidate()
    elseif window and window.detail:IsVisible() then window.detail:UpdateOwned() end
end
