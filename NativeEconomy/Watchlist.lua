local _, ns = ...
local GameTooltip=ns.economy.Tooltip()
local E = ns.economy
local window, tab, selected, timer, pendingDockOpen
local sections = {[0]="Dashboard", "Watchlist", "Items", "Auctions", "History", "Search", "Market"}
-- One virtualized list for all item tabs. Widths include cell padding.
local layouts = {
    {{"Price","price",132}, {"Name","name",230}, {"Available","available",106}},
    {{"Price","price",120}, {"Name","name",204}, {"Bags","bag",72}, {"Bank","bank",72}},
    {{"Item","name",176}, {"Bid","bid",110}, {"Buyout","buyout",114}, {"Time","expires",68}},
    E.AccountMode(),
    {{"Price","price",124}, {"Name","name",264}, {"ID","id",80}},
}
local selection, sortKey, descending = {}, {"price","name","expires","at","name","gain"}, {[3]=true,[4]=true,[6]=true}
layouts[6]={{"Item","name",144},{"Qty","quantity",48},{"Ask","ask",90},{"Ref.","nextAsk",90},{"Est. profit","gain",96}}
local pricedItems,priceOrder = {},nil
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

local function SelectItem(entry,temporary)
    if not entry or entry.tab~=tab or entry.columns~=layouts[tab] then return end
    selected = entry
    if not temporary then
        selection[tab] = entry.token
        if tab==1 then NativeEconomyCharacterDB.watchSelection = entry.token end
    end
    window.scroll:ForEachFrame(function(row, item)
        row.selected:SetShown(item==entry)
    end)
    if tab==4 then
        window.accounts:Select(entry)
    elseif entry.id then
        window.detail:ShowItem(entry.id,entry)
        if tab==6 then window.market:Favorite(entry) end
    end
    window.empty:Hide()
end

local function HoverRow(row)
    local item = row:GetElementData()
    if not item or item.tab~=tab or item.columns~=layouts[tab] then return end
    GameTooltip:SetOwner(row,"ANCHOR_RIGHT")
    if item.id then GameTooltip:SetItemByID(item.id) else GameTooltip:SetText(item.name) end
    if item.availableAt then
        GameTooltip:AddLine("Availability · "..date("%d.%m %H:%M",item.availableAt),0.7,0.7,0.7)
    end
    if item.trade then
        E.TradeTip(GameTooltip,item.trade)
    elseif item.sold then
        GameTooltip:AddLine("Sold · excluded from owned quantity",0.3,1,0.3)
        if item.expires then GameTooltip:AddDoubleLine("Delivery",date("%d.%m %H:%M",item.expires)) end
        GameTooltip:AddDoubleLine("Incoming",E.Money(item.amount))
    elseif item.transaction then
        E.TransactionTip(GameTooltip,item.transaction)
    elseif item.uncertain then
        GameTooltip:AddLine("Unverified listing · check owned auctions",1,0.7,0.3)
    end
    GameTooltip:Show()
end

local function Listing(row,id)
    local item=row:GetElementData()
    if not item or item.id~=id then return end
    if item.tab==2 then return E.StockListing(id) end
    if item.tab==3 and not item.sold then return item.quantity end
end

local function SetupRow(row, item)
    -- ScrollBox may initialize an old provider during a tab transition.
    -- Each element owns its layout; Dashboard has no list layout.
    if not item or not item.columns then return end
    local rowTab,columns=item.tab,item.columns
    if not row.cells then
        row.stripe = row:CreateTexture(nil,"BACKGROUND")
        row.stripe:SetAllPoints()
        row.selected = row:CreateTexture(nil,"ARTWORK")
        row.selected:SetAllPoints()
        row.selected:SetAtlas("auctionhouse-ui-row-select");row.selected:SetBlendMode("ADD")
        local highlight = row:CreateTexture(nil,"HIGHLIGHT")
        row.highlight=highlight
        highlight:SetAllPoints()
        highlight:SetAtlas("auctionhouse-ui-row-highlight");highlight:SetBlendMode("ADD")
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
        row.neListing,row.neRefresh=Listing,HoverRow
        row:SetScript("OnEnter",HoverRow)
        row:SetScript("OnLeave",E.HideTip)
        row:SetScript("OnHide",function(self) if GameTooltip:GetOwner()==self then GameTooltip:Hide() end end)
    end
    E.StyleRow(row,item)
    row.selected:SetShown(item==selected)
    row.star:SetShown(rowTab==1)
    if item.uncached and C_Item.IsItemDataCachedByID(item.id) then
        item.name,item.icon = E.ItemInfo(item.id)
        item.uncached = nil
    end
    if rowTab==tab and columns==layouts[rowTab] and item.uncached and not pending[item.id] and not InCombatLockdown() then
        pending[item.id] = columns
        window:RegisterEvent("ITEM_DATA_LOAD_RESULT")
        C_Item.RequestLoadItemDataByID(item.id)
    end
    row.icon:SetTexture(item.icon)
    local x = 0
    for i,column in ipairs(columns) do
        local key,width = column[2],column[3]
        local cell = row.cells[i]
        local value = item[key] or (item.transaction and item.transaction[key])
        local offset,pad = 6,6
        if key=="name" then
            row.icon:SetPoint("LEFT",x+6,0)
            offset = 26
            if rowTab==3 and item.quantity and item.quantity>1 then value = value.." ×"..item.quantity end
            if item.sold then value = "|cff33ff33Sold:|r "..value
            elseif item.uncertain then value = "|cffffbb44? |r"..value end
        elseif key=="id" then
            value=tostring(value)
        elseif key=="kind" or key=="status" then
            value = value or "—"
        elseif key=="profit" then
            value=value and ((item.estimate and "~" or "")..E.Signed(value,true)) or "—"
        elseif key=="value" or key=="amount" or key=="net" or key=="cost" or key=="ask" or key=="nextAsk" or key=="gain" then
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
        if NativeEconomyDB.appearance=="modern" and key=="gain" and item.gain then cell:SetTextColor(.57,.78,.63)
        else cell:SetTextColor(1,1,1) end
        cell:SetAlpha(item.sold and 0.75 or 1)
        cell:Show()
        x = x+width
    end
    for i=#columns+1,#row.cells do row.cells[i]:Hide() end
end

local function Before(a,b)
    local key,reverse = sortKey[tab],descending[tab]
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
end

local function Sort(items)
    local key,reverse = sortKey[tab],descending[tab]
    table.sort(items,Before)
    for i,item in ipairs(items) do item.index=i end
    local x = 0
    for i,header in ipairs(window.headers) do
        local column = layouts[tab][i]
        header:SetShown(column~=nil)
        if column then
            header:SetPoint("TOPLEFT",20+x,tab==6 and -103 or tab==4 and -125 or -76)
            header:SetWidth(column[3])
            header:SetText(column[1])
            header.arrow:SetShown(column[2]==key)
            header.arrow:SetTexCoord(0,1,reverse and 1 or 0,reverse and 0 or 1)
            x = x+column[3]
        end
    end
end

local marketJob,marketRows,provider,accountRows
local function MarketItem(id)
    local query=(queries[6] or ""):match("^%s*(.-)%s*$")
    local filterID=E.ItemID(query)
    if filterID and id~=filterID then return end
    local a=E.Trade(id)
    if not a then return end
    local name,icon=E.ItemInfo(id)
    if not filterID and query~="" and not strlower(name):find(strlower(query),1,true) then return end
    local item={id=id,token=id,name=name,icon=icon,uncached=not C_Item.IsItemDataCachedByID(id),tab=6,columns=layouts[6]}
    E.TradeRow(item,a)
    return item
end

local function MarketSelection()
    local bar=window.market
    bar.found=provider:GetSize()
    local old=selected
    selected=marketRows[selection[6]] or old and marketRows[old.id] or provider:Find(1)
    if selected==old and old then bar:Status();return end
    window.empty:SetShown(not selected)
    if selected then
        SelectItem(selected,true)
    else
        window.detail:Hide()
        window:SetTitle("NativeEconomy · Market")
        window:SetPortraitToAsset(E.icon)
    end
    bar:Status()
end

-- A single new book changes at most one row. Use native provider
-- notifications, retaining the current scroll position and selection.
local function UpdateMarket(changes)
    if marketJob then
        for id in pairs(changes) do marketJob[id]=true end
        return
    end
    local changed=false
    for id in pairs(changes) do
        local old=marketRows[id]
        local item=MarketItem(id)
        if (old or item) and not (old and item and old.trade==item.trade and old.name==item.name and old.uncached==item.uncached) then
            changed=true
            if old then provider:Remove(old) end
            marketRows[id]=item
            if item then
                local lo,hi=1,provider:GetSize()+1
                while lo<hi do
                    local mid=math.floor((lo+hi)/2)
                    if Before(item,provider:Find(mid)) then hi=mid else lo=mid+1 end
                end
                item.index=lo
                provider:InsertAtIndex(item,lo)
            end
        end
    end
    if changed then MarketSelection() elseif next(changes) then window.market:Status() end
end

local function BuildMarket()
    local scan,details=E.DepthSources()
    local job,items,rows={},{},{}
    marketJob=job
    local bar=window.market
    bar.working=true
    bar.found=0
    selected=nil
    window.detail:Hide()
    window.empty:Show()
    Sort({})
    window.scroll:SetDataProvider(CreateDataProvider())
    bar:Status()
    local source,key=scan,nil
    local function Batch()
        if job~=marketJob or tab~=6 or not window:IsVisible() then return end
        local deadline=debugprofilestop()+1.3
        repeat
            -- A search can retire the current key between slices.
            if key and not source[key] then key=nil end
            key=next(source,key)
            if key then
                local item=MarketItem(key)
                if item and not rows[key] then items[#items+1]=item;rows[key]=item end
            elseif source==scan then source=details
            else
                marketJob,bar.working=nil,nil
                Sort(items)
                provider,marketRows=CreateDataProvider(items),rows
                window.scroll:SetDataProvider(provider,true)
                MarketSelection()
                if selected then window.scroll:ScrollToElementData(selected,ScrollBoxConstants.AlignNearest,0,true) end
                UpdateMarket(job)
                return
            end
        until debugprofilestop()>=deadline
        C_Timer.After(0,Batch)
    end
    Batch()
end

local function Populate()
    CancelFilter()
    if timer then timer:Cancel(); timer=nil end
    window:UnregisterEvent("ITEM_DATA_LOAD_RESULT")
    wipe(pending)
    wipe(pricedItems)
    if tab==6 then BuildMarket();return end
    local items, choice = {}, nil
    local query=tab~=5 and (queries[tab] or ""):match("^%s*(.-)%s*$") or ""
    local filterID=E.ItemID(query)
    local needle=query~="" and not filterID and strlower(query)
    local metadata = tab==4 and {}
    local bags,bank,auctions = E.Holdings()
    local now, earliest = time(), nil
    local function Add(id,token,source,summaryOnly)
        -- Reject before allocating a row. A long history can contain many
        -- transactions for the same item, including repeated non-matches.
        if filterID and id~=filterID then return end
        local known=metadata and metadata[id]
        if metadata and known==false then return end
        local name,icon,uncached
        if known then
            name,icon,uncached=known.name,known.icon,known.uncached
        elseif id then
            name,icon=E.ItemInfo(id,source)
            if not (source and source.name) and not C_Item.IsItemDataCachedByID(id) then uncached=true end
        else
            name,icon=source.name,"Interface\\Icons\\INV_Misc_QuestionMark"
        end
        if needle and not known and not strlower(name):find(needle,1,true) then
            if metadata and id then metadata[id]=false end
            return
        end
        if summaryOnly then return true end
        local entry={id=id,token=token,name=name,icon=icon,uncached=uncached,tab=tab,columns=layouts[tab]}
        if metadata and id and not known then metadata[id]=entry end
        if id and (tab<=2 or tab==5) then
            -- Different favorite variants can share one base item price.
            entry.sameItem=pricedItems[id]
            pricedItems[id]=entry
        end
        if sortKey[tab]=="price" then entry.price=E.Price(id) end
        items[#items+1] = entry
        if token==selection[tab] then choice=entry end
        return entry
    end
    if tab==1 then
        for token,fav in pairs(NativeEconomyCharacterDB.favorites) do
            local item = Add(fav.key.itemID,token,fav)
            if item then item.available,item.availableAt = fav.available,fav.availableAt end
        end
        window.note:SetText("Availability from the last Favorites search at the auction house.")
        window.empty:SetText("Open Favorites at the auction house to cache your list.")
    elseif tab==2 then
        local function Holding(id)
            local item = Add(id,id)
            if not item then return end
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
                    if item then
                        item.quantity,item.bid,item.buyout = a.quantity,a.bid,a.buyout
                        item.expires,item.sold,item.amount = a.expires,sold,a.amount
                        if sold then item.buyout=a.amount
                        else item.uncertain=auctions.held and auctions.held[a.id] end
                    end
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
        E.AccountRows(window,Add)
    else
        if not searching then
            for _,id in ipairs(results) do Add(id,id) end
        end
        window.note:SetText(#results>=100 and "First 100 matches · Refine your search" or "Search known items by name, ID or item link.")
        local empty=window.search.box:GetText()==""
        window.empty:SetText(searching and "Searching…" or empty and "Enter an item name or ID." or "No known matches. Try an item ID or link.")
    end
    if not E.Enabled("wealth") and tab>=2 and tab<=4 then window.note:SetText("Wealth tracking disabled · Cached data only") end
    if query~="" and #items==0 then window.empty:SetText("No matching items.") end
    Sort(items)
    accountRows=tab==4 and items or nil
    priceOrder=sortKey[tab]=="price" and items or nil
    selected = choice or items[1]
    window.empty:SetShown(not selected)
    window.scroll:SetDataProvider(CreateDataProvider(items),true)
    if selected then
        SelectItem(selected,query~="" and not choice)
        window.scroll:ScrollToElementData(selected,ScrollBoxConstants.AlignNearest,0,true)
    else
        window.detail:Hide()
        if tab==4 then window.accounts.detail:Hide();window.search.action:Disable() end
        window:SetTitle("NativeEconomy · "..sections[tab])
        window:SetPortraitToAsset(E.icon)
    end
    if earliest then
        local function Tick()
            if tab~=3 or not window:IsVisible() then return end
            local left = earliest-time()
            if left<=0 then timer=nil; Populate(); return end
            window.scroll:ForEachFrame(function(row,item) if item.tab==3 then row.cells[4]:SetText(TimeLeft(item.expires)) end end)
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
    if scans and E.Table(scans.searches) then Source(scans.searches) end
    local last=scans and scans.hours[#scans.hours]
    if last and last.prices~=current then Source(last.prices) end
    Source(E.OnlineItems())
    local index,key=1,nil
    searching=results
    local token=results
    local yielded=false
    local function Batch()
        if searching~=token or tab~=5 or not window:IsVisible() then return end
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
                if E.ItemID(item) and type(item)=="number" and not found[item] then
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
    marketJob,marketRows,provider=nil,nil,nil
    accountRows=nil
    -- Detach old elements before changing the current tab.
    window.scroll:SetDataProvider(CreateDataProvider())
    tab=id-1
    window.market:Activate(tab==6)
    window.accounts:Activate(tab==4)
    NativeEconomyCharacterDB.ui=NativeEconomyCharacterDB.ui or {}
    NativeEconomyCharacterDB.ui.lastTab=tab
    window.section=sections[tab]
    window.detail:SetDepth(tab==6)
    window.search.action:Enable()
    window.search.action:SetText(tab==4 and "Price history" or "Search")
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
    if tab==5 and submitted~=window.search.box:GetText() then Search() else Populate() end
end

local function SelectTab(id)
    PanelTemplates_SetTab(window,id)
    E.Navigation(window)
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
        E.StyleControl(b,"tab")
        if i==1 then b:SetPoint("BOTTOMLEFT",f,"BOTTOMLEFT",20,-28)
        else b:SetPoint("TOPLEFT",f.Tabs[i-1],"TOPRIGHT",3,0) end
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
            if searching then searching=nil;results={};Populate() end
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
    search.action=E.Button(search,"Search",0,0,104,function()
        if tab~=4 then return ApplyQuery() end
        if not selected or not selected.id then return end
        if window.accounts.detail:IsShown() then
            window.accounts.detail:Hide()
            window.detail:SetDepth(false)
            window.detail:ShowItem(selected.id,selected)
            window.search.action:SetText("Details")
        else window.accounts:Select(selected) end
    end,"RIGHT")
    E.StyleControl(box,"input")
    if box.clearButton then E.StyleControl(box.clearButton,"close") end
    search.box=box
    f.search=search
    f.headers = {}
    for i=1,5 do
        local h = CreateFrame("Button",nil,list,"ColumnDisplayButtonShortTemplate")
        h.arrow = h:CreateTexture(nil,"OVERLAY")
        h.arrow:SetAtlas("auctionhouse-ui-sortarrow",true)
        h.arrow:SetPoint("RIGHT",-5,0)
        h:SetScript("OnClick",function()
            if not layouts[tab] or not layouts[tab][i] then return end
            local key = layouts[tab][i][2]
            descending[tab] = key==sortKey[tab] and not descending[tab]
            sortKey[tab] = key
            if tab==4 and accountRows then
                Sort(accountRows)
                f.scroll:SetDataProvider(CreateDataProvider(accountRows),true)
                if selected then f.scroll:ScrollToElementData(selected,ScrollBoxConstants.AlignNearest,0,true) end
            else Populate() end
        end)
        E.StyleControl(h,"header")
        f.headers[i] = h
    end
    f.scroll = CreateFrame("Frame",nil,list,"WowScrollBoxList")
    f.scroll:SetPoint("TOPLEFT",20,-96)
    f.scroll:SetPoint("BOTTOMLEFT",20,46)
    f.scroll:SetWidth(468)
    local bg = list:CreateTexture(nil,"BACKGROUND")
    f.listBg=bg
    f.paintRow=SetupRow
    bg:SetAllPoints(f.scroll)
    bg:SetAtlas("auctionhouse-background-index")
    local bar = CreateFrame("EventFrame",nil,list,"MinimalScrollBar")
    bar:SetPoint("TOPLEFT",f.scroll,"TOPRIGHT",5,0)
    bar:SetPoint("BOTTOMLEFT",f.scroll,"BOTTOMRIGHT",5,0)
    E.StyleControl(bar.Track,"track")
    E.StyleControl(bar.Track.Thumb,"thumb")
    E.StyleControl(bar.Back,"step")
    E.StyleControl(bar.Forward,"step")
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
    f.accounts=E.AccountControls(f,function(index)
        if tab~=4 then return end
        local columns,key=E.AccountMode(index)
        if layouts[4]~=columns then
            f.scroll:SetDataProvider(CreateDataProvider())
            layouts[4],sortKey[4]=columns,key
        end
        if index then descending[4]=true end
        f.accounts:Activate(true)
        Populate()
    end)
    f.market=E.TradeControls(f,Populate,function() return selected end)
    f:SetScript("OnEvent",function(_,_,id,success)
        if not E.Number(id) or pending[id]~=layouts[tab] or not pending[id] then return end
        pending[id]=nil
        if not next(pending) then f:UnregisterEvent("ITEM_DATA_LOAD_RESULT") end
        if not issecretvalue(success) and success and f:IsVisible() then
            local batch=ns.queueViews()
            if tab==6 then batch.items[id]=true
            elseif sortKey[tab]=="name" or queries[tab] and queries[tab]~="" then
                batch.loadedLayout=layouts[tab]
            else
                f.scroll:ForEachFrame(function(row,item)
                    if item.id==id and item.columns==layouts[tab] then
                        SetupRow(row,item)
                        if selected==item then SelectItem(item,true) end
                    end
                end)
            end
        end
    end)
    f:HookScript("OnHide",function()
        marketJob,marketRows,provider=nil,nil,nil
        pendingDockOpen=nil
        CancelFilter()
        f:UnregisterEvent("ITEM_DATA_LOAD_RESULT")
        searching=nil
        if timer then timer:Cancel(); timer=nil end
    end)
    f.geometryChanged=function()
        f.detail:ClearAllPoints()
        f.detail:SetPoint("TOPLEFT",f,"TOPLEFT",520,0)
        f.detail:SetPoint("BOTTOMRIGHT",f,"BOTTOMRIGHT")
        f.detail:Layout(f:GetWidth()-520)
        f.disabled:SetWidth(f:GetWidth()-40)
        f.empty:SetWidth(f:GetWidth()-560)
        if ns.layoutDashboard then ns.layoutDashboard() end
        if f:IsVisible() then ns.queueViews().geometry=true end
    end
    f.geometryChanged()
    ns.applyAppearance()
    selection[1] = NativeEconomyCharacterDB.watchSelection
    return f
end

function ns.openTab(target,toggle,query)
    if InCombatLockdown() then return end
    pendingDockOpen=nil
    if toggle and window and window:IsShown() and target==tab then window:Hide();return end
    if not window then window=CreateWindow() end
    if query~=nil and target~=0 then queries[target]=tostring(query) end
    window:Show()
    window:Raise()
    SelectTab(target+1)
end
function ns.openHistory(profit)
    if InCombatLockdown() then return end
    layouts[4],sortKey[4]=E.AccountMode(profit and 4 or 1)
    descending[4]=true
    ns.openTab(4)
end
local function LastTab()
    local state=NativeEconomyCharacterDB.ui
    local last=tab or (state and state.lastTab)
    return type(last)=="number" and sections[last] and last or 0
end
function ns.closeDock(mode)
    if pendingDockOpen==mode then pendingDockOpen=nil end
    if E.DockMode()==mode and window then window:Hide() end
end
function ns.openDock(mode)
    if E.DockMode()~=mode or pendingDockOpen==mode then return end
    pendingDockOpen=mode
    C_Timer.After(0,function()
        if pendingDockOpen~=mode then return end
        if InCombatLockdown() then return end
        pendingDockOpen=nil
        local anchor=E.DockTarget()
        if E.DockMode()~=mode or not anchor or not anchor:IsVisible() then return end
        if window and window:IsShown() then ns.refreshDock();return end
        ns.openTab(LastTab())
    end)
end
function ns.resumeDockOpen()
    local mode=pendingDockOpen
    pendingDockOpen=nil
    if mode then ns.openDock(mode) end
end
function ns.dockChanged()
    pendingDockOpen=nil
    if ns.refreshDock then ns.refreshDock(true) end
    local anchor=E.DockTarget()
    if anchor and anchor:IsVisible() then ns.openDock(E.DockMode()) end
end
function E.Toggle()
    ns.openTab(LastTab(),true)
end

function ns.inspectorRefresh(days)
    NativeEconomyCharacterDB.watchPeriod=days
    if not window then return end
    window.detail.plot.days=days
    if window:IsVisible() and tab~=0 then ns.queueViews().detail=true end
end

function ns.favoritesChanged()
    if (tab==1 or tab==6) and window:IsVisible() then ns.queueViews().favorites=true end
end
function ns.holdingsChanged(items,auctions,transactions)
    if not window or not window:IsVisible() then return end
    local batch=ns.queueViews()
    batch.owned=true
    batch.inventory=batch.inventory or items
    batch.auctions=batch.auctions or auctions
    batch.transactions=batch.transactions or transactions
end
-- Keep selection and the scroll provider when prices stay in order.
local function UpdateOrder(changes)
    local moved=false
    for id,changed in pairs(changes) do
        local item=changed and pricedItems[id]
        if item then
            local price=E.Price(id)
            while item do
                local i=item.index
                item.price=price
                if i>1 and Before(item,priceOrder[i-1]) or i<#priceOrder and Before(priceOrder[i+1],item) then
                    moved=true
                end
                item=item.sameItem
            end
        end
    end
    if not moved then return false end
    -- Keep the previous provider untouched while ScrollBox releases its rows.
    local ordered={}
    for i,item in ipairs(priceOrder) do ordered[i]=item end
    priceOrder=ordered
    table.sort(priceOrder,Before)
    for i,item in ipairs(priceOrder) do item.index=i end
    window.scroll:SetDataProvider(CreateDataProvider(priceOrder),true)
    if selected then window.scroll:ScrollToElementData(selected,ScrollBoxConstants.AlignNearest,0,true) end
    return true
end
function ns.refreshWindow(batch)
    if not window or not window:IsVisible() or tab==nil then return end
    if tab==0 then
        local disabled=not E.Enabled("wealth")
        if batch.owned and window.disabled:IsShown()~=disabled then Switch(1)
        elseif batch.geometry and not batch.wealth then ns.dashboardResized() end
        return
    end
    if batch.geometry then window.detail.plot.start=nil end
    if tab==6 then
        if batch.all or E.RefilterTrades(batch) then Populate();return end
        UpdateMarket(batch.items)
        if batch.favorites or batch.owned then window.market:Favorite(selected) end
    end
    if batch.loadedLayout==layouts[tab] or tab==1 and batch.favorites or tab==2 and batch.inventory or tab==3 and batch.auctions
        or tab==4 and batch.transactions then
        Populate()
        return
    end
    if tab<=2 or tab==5 then
        local affected=batch.reprice
        if not affected then
            for id,changed in pairs(batch.items) do
                if changed and pricedItems[id] then affected=true;break end
            end
        end
        if affected then
            if priceOrder and batch.reprice then Populate();return end
            if not priceOrder or not UpdateOrder(batch.items) then
                window.scroll:ForEachFrame(function(row,item)
                    if batch.reprice or batch.items[item.id] then
                        row.cells[1]:SetText(E.Money(E.Price(item.id)))
                    end
                end)
            end
        end
    end
    if not selected or not selected.id or tab==4 and window.accounts.detail:IsShown() then return end
    if batch.geometry or batch.detail or batch.all then window.detail:ShowItem(selected.id,selected)
    elseif batch.items[selected.id]~=nil then window.detail:ShowItem(selected.id,selected)
    elseif batch.owned then window.detail:UpdateOwned() end
end
