local _, ns = ...
local E = ns.economy
local window, tab, selected, timer
local sections = {[0]="Dashboard", "Watchlist", "Items", "Auctions", "History", "Search"}
-- One virtualized list for all item tabs. Widths include cell padding.
local layouts = {
    {{"Price","price",132}, {"Name","name",230}, {"Available","available",106}},
    {{"Price","price",120}, {"Name","name",204}, {"Bags","bag",72}, {"Bank","bank",72}},
    {{"Item","name",176}, {"Bid","bid",110}, {"Buyout","buyout",114}, {"Time","expires",68}},
    {{"Item","name",156}, {"Qty","quantity",48}, {"Type","kind",80}, {"Value","amount",90}, {"Date","at",94}},
    {{"Price","price",124}, {"Name","name",264}, {"ID","id",80}},
}
local selection, sortKey, descending = {}, {"price","name","expires","at","name"}, {[3]=true,[4]=true}
local dirty, stalePrices = true, false
local pending = {}
local results,searching,submitted={}
local queries,restoring,filterTimer={},false,nil
local function CancelFilter()
    if filterTimer then filterTimer:Cancel();filterTimer=nil end
end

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
        if E.Modern() then row.selected:SetColorTexture(0.30,0.42,0.45,0.42)
        else row.selected:SetAtlas("auctionhouse-ui-row-select");row.selected:SetBlendMode("ADD") end
        local highlight = row:CreateTexture(nil,"HIGHLIGHT")
        highlight:SetAllPoints()
        if E.Modern() then highlight:SetColorTexture(1,1,1,0.06)
        else highlight:SetAtlas("auctionhouse-ui-row-highlight");highlight:SetBlendMode("ADD") end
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
    if E.Modern() then
        local shade=item.index%2==1 and 0.085 or 0.105
        row.stripe:SetColorTexture(shade,shade+0.008,shade+0.014,1)
    else row.stripe:SetAtlas(item.index%2==1 and "auctionhouse-rowstripe-1" or "auctionhouse-rowstripe-2") end
    row.selected:SetShown(item==selected)
    row.star:SetShown(tab==1)
    if item.uncached and C_Item.IsItemDataCachedByID(item.id) then
        item.name,item.icon = E.ItemInfo(item.id)
        item.uncached = nil
    end
    if item.uncached and not pending[item.id] and not InCombatLockdown() then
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
        elseif key=="id" then
            value=tostring(value)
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
    row.cells[4]:SetShown(tab~=1 and tab~=5)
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
            header:SetPoint("TOPLEFT",20+x,-76)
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
    local metadata = tab==4 and {}
    local bags,bank,auctions = E.Holdings()
    local now, earliest = time(), nil
    local function Add(id,token,source)
        local entry = {id=id,token=token}
        local known=metadata and metadata[id]
        if known then
            entry.name,entry.icon,entry.uncached=known.name,known.icon,known.uncached
        elseif id then
            entry.name,entry.icon=E.ItemInfo(id,source)
            if not (source and source.name) and not C_Item.IsItemDataCachedByID(id) then entry.uncached=true end
            if metadata then metadata[id]=entry end
        else
            entry.name,entry.icon=source.name,E.icon
        end
        if sortKey[tab]=="price" then entry.price=E.Price(id) end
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
    elseif tab==4 then
        for i,a in ipairs(E.transactions) do
            if a.at>=now-90*86400 then
                local item=Add(a.id,i,a)
                item.quantity,item.kind,item.amount,item.at=a.quantity,a.kind,a.amount,a.at
            end
        end
        window.note:SetText("Last 90 days · Date first confirmed · — means unavailable")
        window.empty:SetText("No confirmed transactions in the last 90 days.")
    else
        if not searching then
            for _,id in ipairs(results) do Add(id,id) end
        end
        window.note:SetText(#results>=100 and "First 100 matches · Refine your search" or "Search known items by name, ID or item link.")
        local empty=window.search.box:GetText()==""
        window.empty:SetText(searching and "Searching…" or empty and "Enter an item name or ID." or "No known matches. Try an item ID or link.")
    end
    if not E.Enabled("wealth") and tab>=2 and tab<=4 then window.note:SetText("Wealth tracking disabled · Cached data only") end
    -- Local filters never touch the market index or request auction data.
    if tab>=1 and tab<=4 then
        local query=(queries[tab] or ""):match("^%s*(.-)%s*$")
        if query~="" then
            local needle=strlower(query)
            local id=E.ItemID(query)
            local n=0
            choice=nil
            for _,item in ipairs(items) do
                if (id and item.id==id) or (not id and strlower(item.name):find(needle,1,true)) then
                    n=n+1
                    items[n]=item
                    if item.token==selection[tab] then choice=item end
                end
            end
            for i=#items,n+1,-1 do items[i]=nil end
            if n==0 then window.empty:SetText("No matching items.") end
        end
    end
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

-- Only a submitted search touches the market index. Never request every
-- item from the server to resolve a name. Stop work on a new search/hide.
local function Search()
    local box=window.search.box
    box:ClearFocus()
    local query=box:GetText():match("^%s*(.-)%s*$")
    selection[5],searching,submitted=nil,nil,nil
    results={}
    local id=E.ItemID(query)
    if id then
        if C_Item.DoesItemExistByID(id) then results[1]=id end
        submitted=tostring(id)
        box:SetText(submitted)
        Populate()
        return
    end
    if query=="" or query:match("^%d+$") then Populate();return end
    local needle=strlower(query)
    local found={}
    local function Include(item)
        if not found[item] then
            found[item]=true
            results[#results+1]=item
        end
    end
    local exact=C_Item.GetItemInfoInstant(query)
    if E.Number(exact) and exact>0 then Include(exact);selection[5]=exact end
    local bags,bank,auctions=E.Holdings()
    local sources={}
    local function Source(t,kind)
        if t and next(t) then sources[#sources+1]={t,kind} end
    end
    Source(NativeEconomyCharacterDB.favorites,"favorite")
    Source(bags)
    if bank then Source(bank.items);Source(bank.bound) end
    if auctions then Source(auctions.rows,"entry") end
    Source(E.transactions,"entry")
    local current=E.Latest()
    Source(current)
    local scans=E.LocalScans()
    local last=scans and scans.hours[#scans.hours]
    if last and last.prices~=current then Source(last.prices) end
    if ns.data and ns.data.market and ns.data.market==E.Market() then Source(ns.data.daily) end
    local index,key=1,nil
    searching=results
    local token=results
    local yielded=false
    local function Batch()
        if searching~=token then return end
        local stop=debugprofilestop()+1
        local steps=0
        while index<=#sources and #results<100 do
            local source=sources[index]
            local entry
            -- A bag move or favorite removal can invalidate a cursor between frames.
            if key and source[1][key]==nil then key=nil end
            key,entry=next(source[1],key)
            if not key then
                index=index+1
            else
                local item,name
                if source[2]=="favorite" then item,name=entry.key.itemID,entry.name
                elseif source[2]=="entry" then item=entry.id
                else item=key end
                if item and not found[item] then
                    if not name and C_Item.IsItemDataCachedByID(item) then name=C_Item.GetItemNameByID(item) end
                    if not issecretvalue(name) and name then
                        name=strlower(name)
                        if name:find(needle,1,true) then Include(item) end
                        if name==needle then selection[5]=item end
                    end
                end
            end
            steps=steps+1
            if steps%32==0 and debugprofilestop()>=stop then
                if not yielded then yielded=true;Populate() end
                C_Timer.After(0,Batch)
                return
            end
        end
        searching=nil
        submitted=query
        Populate()
    end
    Batch()
end

local function ApplyQuery()
    if not tab or tab==0 then return end
    CancelFilter()
    if tab==5 then Search()
    else
        window.search.box:ClearFocus()
        Populate()
    end
end

local function Switch(id)
    CancelFilter()
    if timer then timer:Cancel();timer=nil end
    searching=nil
    window:UnregisterEvent("ITEM_DATA_LOAD_RESULT")
    wipe(pending)
    tab=id-1
    NativeEconomyCharacterDB.ui=NativeEconomyCharacterDB.ui or {}
    NativeEconomyCharacterDB.ui.lastTab=tab
    window.section=sections[tab]
    window.disabled:SetShown(tab==0 and not E.Enabled("wealth"))
    window.list:SetShown(tab~=0)
    window.search:SetShown(tab~=0)
    window.search.box:ClearFocus()
    if tab~=0 then
        restoring=true
        window.search.box:SetText(queries[tab] or "")
        restoring=false
    end
    if tab==0 then
        selected=nil
        window.detail:Hide()
        window:SetPortraitToAsset(E.icon)
        window:SetTitle("NativeEconomy · Dashboard")
        ns.dashboard(E.Enabled("wealth") and window or nil)
        return
    end
    ns.dashboard(nil)
    window.scroll:SetPoint("TOPLEFT",20,-96)
    if tab==5 and submitted~=window.search.box:GetText() then Search() else Populate() end
end

local function SelectTab(id)
    PanelTemplates_SetTab(window,id)
    if E.Modern() then
        for i,b in ipairs(window.Tabs) do
            b.flatBackground:SetColorTexture(i==id and 0.17 or 0.10,i==id and 0.20 or 0.11,i==id and 0.22 or 0.12,1)
            b.Text:SetPoint("CENTER",b,"CENTER",0,0)
            b.activeLine:SetShown(i==id)
        end
    end
    Switch(id)
end
local function CreateWindow()
    local f = E.Panel()
    -- Use the native AH's base tab template and bottom alignment.
    f.Tabs={}
    f.minTabWidth=100
    f.numTabs=#sections+1
    for i=1,f.numTabs do
        local b=CreateFrame("Button",f:GetName().."Tab"..i,f,"PanelTabButtonTemplate")
        f.Tabs[i]=b
        b:SetID(i)
        b:SetText(sections[i-1])
        PanelTemplates_TabResize(b,0,nil,f.minTabWidth)
        if i==1 then b:SetPoint("BOTTOMLEFT",f,"BOTTOMLEFT",20,-28)
        else b:SetPoint("TOPLEFT",f.Tabs[i-1],"TOPRIGHT",E.Modern() and 2 or 3,0) end
        if E.Modern() then
            E.SkinButton(b)
            b.activeLine=b:CreateTexture(nil,"ARTWORK")
            b.activeLine:SetPoint("BOTTOMLEFT");b.activeLine:SetPoint("BOTTOMRIGHT")
            b.activeLine:SetHeight(2)
            b.activeLine:SetColorTexture(0.48,0.68,0.70,1)
            b.activeLine:Hide()
        end
        b:SetScript("OnClick",function(self)
            SelectTab(self:GetID())
            PlaySound(SOUNDKIT.IG_CHARACTER_INFO_TAB)
        end)
    end
    f.disabled=E.Text(f,"GameFontHighlight",20,0,1040)
    f.disabled:ClearAllPoints();f.disabled:SetPoint("CENTER")
    f.disabled:SetJustifyH("CENTER")
    f.disabled:SetText("Enable wealth tracking in Settings to use the dashboard.")
    local list=CreateFrame("Frame",nil,f)
    list:SetAllPoints()
    f.list=list
    local search=CreateFrame("Frame",nil,list)
    search:SetPoint("TOPLEFT",20,-42)
    search:SetSize(468,26)
    local box=CreateFrame("EditBox",nil,search,"SearchBoxTemplate")
    box:SetPoint("LEFT",6,0)
    box:SetSize(346,22)
    box:SetAutoFocus(false)
    box:SetScript("OnEnterPressed",ApplyQuery)
    box:HookScript("OnTextChanged",function(self)
        if restoring or not tab or tab==0 then return end
        local query=self:GetText()
        queries[tab]=query
        if tab==5 then
            if query=="" then
                selection[5],searching,submitted=nil,nil,""
                results={}
                Populate()
            end
            return
        end
        CancelFilter()
        if query=="" then Populate();return end
        local current=tab
        -- Coalesce keystrokes, especially for a long transaction history.
        filterTimer=C_Timer.NewTimer(0.15,function()
            filterTimer=nil
            if tab==current and window:IsVisible() then Populate() end
        end)
    end)
    box:SetScript("OnEscapePressed",function(self) self:ClearFocus() end)
    E.Button(search,"Search",0,0,104,ApplyQuery,"RIGHT")
    search.box=box
    f.search=search
    f.headers = {}
    for i=1,5 do
        local h = CreateFrame("Button",nil,list,"ColumnDisplayButtonShortTemplate")
        E.SkinButton(h)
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
    f.scroll = CreateFrame("Frame",nil,list,"WowScrollBoxList")
    f.scroll:SetPoint("TOPLEFT",20,-96)
    f.scroll:SetPoint("BOTTOMLEFT",20,46)
    f.scroll:SetWidth(468)
    local bg = list:CreateTexture(nil,"BACKGROUND")
    bg:SetAllPoints(f.scroll)
    if E.Modern() then bg:SetColorTexture(0.075,0.08,0.09,1)
    else bg:SetAtlas("auctionhouse-background-index") end
    local bar = CreateFrame("EventFrame",nil,list,"MinimalScrollBar")
    bar:SetPoint("TOPLEFT",f.scroll,"TOPRIGHT",5,0)
    bar:SetPoint("BOTTOMLEFT",f.scroll,"BOTTOMRIGHT",5,0)
    local view = CreateScrollBoxListLinearView()
    view:SetElementExtent(21)
    view:SetElementInitializer("Button",SetupRow)
    ScrollUtil.InitScrollBoxListWithScrollBar(f.scroll,bar,view)
    f.note = E.Text(list,"GameFontDisableSmall",20,0,480)
    f.note:ClearAllPoints();f.note:SetPoint("BOTTOMLEFT",20,18)
    f.empty = E.Text(list,"GameFontHighlight",540,0,500)
    f.empty:ClearAllPoints();f.empty:SetPoint("RIGHT",-20,0)
    f.empty:SetJustifyH("CENTER")
    f.detail = E.Inspector(f,NativeEconomyCharacterDB.watchPeriod or E.DefaultDays(),function(days)
        NativeEconomyCharacterDB.watchPeriod = days
    end)
    local loaded
    f:SetScript("OnEvent",function(_,_,id,success)
        if not E.Number(id) or not pending[id] then return end
        pending[id]=nil
        loaded = loaded or (not issecretvalue(success) and success)
        if next(pending) then return end
        f:UnregisterEvent("ITEM_DATA_LOAD_RESULT")
        if loaded then
            loaded = nil
            Populate()
        end
    end)
    f:SetScript("OnHide",function()
        CancelFilter()
        f:UnregisterEvent("ITEM_DATA_LOAD_RESULT")
        searching=nil
        if timer then timer:Cancel(); timer=nil end
    end)
    local geometryQueued
    f.geometryChanged=function()
        if geometryQueued then return end
        geometryQueued=true
        C_Timer.After(0,function()
            geometryQueued=nil
            if not f:IsVisible() then return end
            if tab==0 then ns.dashboardResized()
            else f.detail:RefreshGeometry() end
        end)
    end
    selection[1] = NativeEconomyCharacterDB.watchSelection
    return f
end

local function RefreshDetail()
    if not window:IsVisible() or tab==0 then return end
    if dirty then Populate(); return end
    if stalePrices then
        window.scroll:ForEachFrame(function(row,item)
            row.cells[1]:SetText(E.Money(E.Price(item.id)))
        end)
        stalePrices=false
    end
    if selected and selected.id then window.detail:ShowItem(selected.id,selected) end
end

function ns.openTab(target,toggle,query)
    if InCombatLockdown() then return end
    if toggle and window and window:IsShown() and target==tab then window:Hide();return end
    local anchor=E.DockTarget()
    if E.DockMode()~=1 and (not anchor or not anchor:IsVisible()) then
        print("NativeEconomy | Open "..(E.DockMode()==2 and "the Auction House" or "the Combined Backpack").." or select Floating in Settings.")
        return
    end
    if not window then window=CreateWindow() end
    if query~=nil and target~=0 then queries[target]=tostring(query) end
    window:Show()
    window:Raise()
    SelectTab(target+1)
end
local pendingDockOpen
function ns.openDock(mode)
    if E.DockMode()~=mode then return end
    pendingDockOpen=mode
    C_Timer.After(0,function()
        if pendingDockOpen~=mode then return end
        if InCombatLockdown() then return end
        pendingDockOpen=nil
        local anchor=E.DockTarget()
        if E.DockMode()~=mode or not anchor or not anchor:IsVisible() then return end
        if window and window:IsShown() then ns.refreshDock();return end
        local state=NativeEconomyCharacterDB.ui
        local last=tab or (state and state.lastTab)
        ns.openTab(type(last)=="number" and sections[last] and last or 0)
    end)
end
function ns.resumeDockOpen()
    if pendingDockOpen then ns.openDock(pendingDockOpen) end
end
function ns.toggleBagEconomy()
    local state=NativeEconomyCharacterDB.ui
    local last=tab or (state and state.lastTab)
    ns.openTab(type(last)=="number" and sections[last] and last or 0,true)
end

function ns.inspectorRefresh(days)
    NativeEconomyCharacterDB.watchPeriod=days
    if not window then return end
    window.detail.plot.days=days
    RefreshDetail()
end

function ns.favoritesChanged()
    if tab==1 and window:IsVisible() then Populate() end
end
function ns.watchPricesChanged(changed)
    if not window or tab==0 or not window:IsVisible() then return end
    if changed and (tab<=2 or tab==5) then
        if sortKey[tab]=="price" then dirty=true else stalePrices=true end
    end
    if selected then return RefreshDetail end
end
function ns.holdingsChanged(items,auctions,transactions)
    if not window or not window:IsVisible() then return end
    if tab==0 then
        local disabled=not E.Enabled("wealth")
        if window.disabled:IsShown()~=disabled then Switch(1) end
    elseif tab==2 and items or tab==3 and auctions or tab==4 and transactions then Populate()
    elseif selected and selected.id then window.detail:UpdateOwned() end
end
