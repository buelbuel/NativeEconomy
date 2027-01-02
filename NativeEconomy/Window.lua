local _, ns = ...
local GameTooltip=ns.economy.Tooltip()
local E = ns.economy
local window, view, selected, timer, pendingDockOpen
-- Only Blizzard's bottom tabs use ordinal IDs. Each list owns its
-- query, selection and sort independently of its parent area.
local areas={"Overview","Market","Inventory","Activity"}
local area={overview=1,favorites=2,allItems=2,inventory=3,listings=4,transactions=4,sales=4}
local lastView={"overview","favorites","inventory","listings"}
local oldTabs={[0]="overview","favorites","inventory","listings","transactions","allItems"}
local function Financial(view) return view=="transactions" or view=="sales" end
local function Split(view) return area[view]==2 or view=="inventory" end
local layouts = {
    favorites={{"Market Value","price",132},{"Item","name",224},{"Last Qty","available",112}},
    inventory={{"Market Value","price",120},{"Item","name",204},{"Bags","bag",72},{"Bank","bank",72}},
    listings={{"Item","name",0},{"Quantity","quantity",85},{"Status","status",147},
        {"Bid","bid",118},{"Buyout","buyout",118},{"Incoming","amount",130},{"Time left","expires",96}},
    transactions=E.transactionColumns,
    sales=E.salesColumns,
    allItems={{"Market Value","price",120},{"Item","name",264},{"ID","id",80}},
}
local selection={}
local sortKey={favorites="price",inventory="name",listings="expires",transactions="at",sales="net",allItems="name"}
local descending={listings=true,transactions=true,sales=true}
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

local function Inspectable(entry)
    return entry and E.ItemID(entry.id) and not entry.inferred and C_Item.DoesItemExistByID(entry.id)
end

local function SelectItem(entry,temporary)
    if not entry or entry.view~=view or entry.columns~=layouts[view] then return end
    selected = entry
    if not temporary then
        selection[view] = entry.token
        if view=="favorites" then NativeEconomyCharacterDB.watchSelection = entry.token end
    end
    window.scroll:ForEachFrame(function(row, item)
        row.selected:SetShown(item==entry)
    end)
    if area[view]==4 then
        local eligible=Inspectable(entry)
        window.inspect:SetEnabled(not not eligible)
        window.inspectHint:SetText(eligible and "" or "Market inspection requires a confirmed item ID")
        window.empty:Hide()
        return
    end
    if entry.id then
        window.detail:ShowItem(entry.id,entry)
        window.empty:Hide()
    else
        window.detail:Hide()
        window:SetTitle("NativeEconomy · "..areas[area[view]].." · "..entry.name)
        window:SetPortraitToAsset(entry.icon)
        window.empty:SetText("Price history unavailable · item ID unknown.")
        window.empty:Show()
    end
end

local function HoverRow(row)
    local item = row:GetElementData()
    if not item or item.view~=view or item.columns~=layouts[view] then return end
    GameTooltip:SetOwner(row,"ANCHOR_RIGHT")
    if item.id and not item.inferred and (not InCombatLockdown() or C_Item.IsItemDataCachedByID(item.id)) then
        GameTooltip:SetItemByID(item.id)
    else GameTooltip:SetText(item.name) end
    if item.availableAt then
        GameTooltip:AddLine("AH Favorites · "..date("%d.%m %H:%M",item.availableAt).." · "..math.max(0,math.floor((time()-item.availableAt)/60)).."m old",0.7,0.7,0.7)
    end
    if item.sold then
        GameTooltip:AddLine("Sold · excluded from owned quantity",0.3,1,0.3)
        if item.expires then GameTooltip:AddDoubleLine("Delivery",date("%d.%m %H:%M",item.expires)) end
        GameTooltip:AddDoubleLine("Incoming",E.Money(item.amount))
    elseif item.group then
        E.SalesTip(GameTooltip,item.group)
    elseif item.transaction then
        E.TransactionTip(GameTooltip,item.transaction,item.held)
    elseif item.uncertain then
        GameTooltip:AddLine("Unverified listing · check owned auctions",1,0.7,0.3)
    end
    if item.view=="listings" and not item.sold then
        GameTooltip:AddDoubleLine("Bid",E.Money(item.bid))
        GameTooltip:AddDoubleLine("Buyout",E.Money(item.buyout))
    end
    if area[view]==4 and not Inspectable(item) then
        GameTooltip:AddLine("Market inspection unavailable · item ID unconfirmed or unknown",.8,.8,.8,true)
    end
    GameTooltip:Show()
end

local function Listing(row,id)
    local item=row:GetElementData()
    if not item or item.id~=id then return end
    if item.view=="inventory" then return E.StockListing(id) end
    if item.view=="listings" and not item.sold then return item.quantity end
end

local function SetupRow(row, item)
    -- ScrollBox may initialize an old provider during a view transition.
    -- Each element owns its layout; Overview has no list layout.
    if not item or not item.columns then return end
    local rowView,columns=item.view,item.columns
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
        row.icon:SetSize(17,17)
        row.star = row:CreateTexture(nil,"OVERLAY")
        row.star:SetSize(15,15)
        row.star:SetPoint("RIGHT",-5,0)
        row.star:SetAtlas("auctionhouse-icon-favorite")
        row.cells = {}
        for i=1,7 do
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
    row.star:SetShown(rowView=="favorites")
    if item.uncached and C_Item.IsItemDataCachedByID(item.id) then
        item.name,item.icon = E.ItemInfo(item.id)
        item.uncached = nil
    end
    if rowView==view and columns==layouts[rowView] and item.uncached and not pending[item.id] and not InCombatLockdown() then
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
            offset = 28
        elseif key=="id" then
            value=tostring(value)
        elseif key=="kind" or key=="status" then
            value = value or "—"
        elseif key=="value" or key=="amount" or key=="average" or key=="net" then
            value = E.Money(value,true)
        elseif key=="at" then
            value = date("%d %b %Y %H:%M",value)
        elseif key=="price" then
            value = E.DisplayPrice(item.id,item.variant)
        elseif key=="buyout" or key=="bid" then
            value = E.Money(value,true)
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
        cell:SetTextColor(1,1,1)
        if key=="name" and item.id and not item.uncached then
            if not item.quality and C_Item.IsItemDataCachedByID(item.id) then
                local quality=select(3,C_Item.GetItemInfo(item.id))
                if E.Number(quality) then item.quality=quality end
            end
            local color=ITEM_QUALITY_COLORS[item.quality]
            if color then cell:SetTextColor(color.r,color.g,color.b) end
        end
        cell:SetAlpha(item.sold and 0.75 or 1)
        cell:Show()
        x = x+width
    end
    for i=#columns+1,#row.cells do row.cells[i]:Hide() end
end

local function Before(a,b)
    local key,reverse = sortKey[view],descending[view]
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
    local key,reverse = sortKey[view],descending[view]
    table.sort(items,Before)
    for i,item in ipairs(items) do item.index=i end
    local x = 0
    for i,header in ipairs(window.headers) do
        local column = layouts[view][i]
        header:SetShown(column~=nil)
        if column then
            header:SetPoint("TOPLEFT",20+x,window.headerY)
            header:SetWidth(column[3])
            header:SetText(column[1])
            header.arrow:SetShown(column[2]==key)
            header.arrow:SetTexCoord(0,1,reverse and 1 or 0,reverse and 0 or 1)
            x = x+column[3]
        end
    end
end

local accountRows

local function Populate()
    CancelFilter()
    if timer then timer:Cancel(); timer=nil end
    window:UnregisterEvent("ITEM_DATA_LOAD_RESULT")
    wipe(pending)
    wipe(pricedItems)
    local items, choice = {}, nil
    local query=view~="allItems" and (queries[view] or ""):match("^%s*(.-)%s*$") or ""
    local filterID=E.ItemID(query)
    local needle=query~="" and not filterID and strlower(query)
    local metadata = Financial(view) and {}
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
        local entry={id=id,token=token,name=name,icon=icon,uncached=uncached,view=view,columns=layouts[view]}
        if metadata and id and not known then metadata[id]=entry end
        if id and Split(view) then
            if view=="favorites" then entry.variant=token
            elseif view=="allItems" then entry.variant=results.variant end
            entry.sameItem=pricedItems[id]
            pricedItems[id]=entry
        end
        if sortKey[view]=="price" then entry.price=E.MarketValue(id,entry.variant) end
        items[#items+1] = entry
        if token==selection[view] then choice=entry end
        return entry
    end
    if view=="favorites" then
        for token,fav in pairs(NativeEconomyCharacterDB.favorites) do
            local item = Add(fav.key.itemID,token,fav)
            if item then item.available,item.availableAt = fav.available,fav.availableAt end
        end
        window.note:SetText("Last Qty · Cached AH Favorites search. Hover for observation time.")
        window.empty:SetText("Open Favorites at the auction house to cache your list.")
    elseif view=="inventory" then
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
        window.note:SetText("Unbound bags · Bank snapshot (incl. bound) · "..E.CacheTime(bank))
        window.empty:SetText(bags and "No items cached. Visit your bank to refresh." or "Enable wealth tracking to update items.")
    elseif view=="listings" then
        local function Listings(rows,sold)
            if not rows then return end
            for index,a in ipairs(rows) do
                if not a.expires or a.expires>now then
                    local item = Add(a.id,(sold and "s" or "a")..tostring(a.auctionID or a.id)..":"..index)
                    if item then
                        item.quantity=a.quantity
                        item.expires,item.sold,item.amount = a.expires,sold,a.amount
                        item.variant=a.variant
                        item.inferred=a.resolved
                        if sold then
                            item.status=a.notice and "Awaiting details" or "Sold · pending"
                        else
                            item.bid,item.buyout=a.bid,a.buyout
                            item.uncertain=auctions.held and auctions.held[a.id]
                            item.status=item.uncertain and "Unverified" or "Active"
                        end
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
    elseif Financial(view) then
        E.AccountRows(window,Add,view=="sales")
    else
        if not searching then
            for _,id in ipairs(results) do Add(id,id) end
        end
        window.note:SetText(#results>=100 and "First 100 matches · Refine your search" or "Search known items by name, ID or item link.")
        local empty=window.search.box:GetText()==""
        window.empty:SetText(searching and "Searching…" or empty and "Enter an item name or ID."
            or not submitted and "Press Enter or Search to find known items." or "No known matches. Try an item ID or link.")
    end
    if not E.Enabled("wealth") and (view=="inventory" or area[view]==4) then window.note:SetText("Wealth tracking disabled · Cached data only") end
    if query~="" and #items==0 then window.empty:SetText("No matching items.") end
    Sort(items)
    accountRows=Financial(view) and items or nil
    priceOrder=sortKey[view]=="price" and items or nil
    selected = choice or items[1]
    window.inspect:Disable()
    window.inspectHint:SetText("")
    window.empty:SetShown(not selected)
    window.scroll:SetDataProvider(CreateDataProvider(items),true)
    if selected then
        SelectItem(selected,query~="" and not choice)
        window.scroll:ScrollToElementData(selected,ScrollBoxConstants.AlignNearest,0,true)
    else
        window.detail:Hide()
        window:SetTitle("NativeEconomy · "..areas[area[view]])
        window:SetPortraitToAsset(E.icon)
    end
    if earliest then
        local function Tick()
            if view~="listings" or not window:IsVisible() then return end
            local left = earliest-time()
            if left<=0 then timer=nil; Populate(); return end
            window.scroll:ForEachFrame(function(row,item) if item.view=="listings" then row.cells[7]:SetText(TimeLeft(item.expires)) end end)
            timer=C_Timer.NewTimer(math.min(60,left),Tick)
        end
        timer=C_Timer.NewTimer(math.min(60,math.max(1,earliest-now)),Tick)
    end
end

-- Only a submitted search touches the market index. Never request every
-- item from the server to resolve a name. Stop work on a new search/hide.
local function Search(variant)
    local box=window.search.box
    box:ClearFocus()
    local query=box:GetText():match("^%s*(.-)%s*$")
    selection.allItems,searching,submitted=nil,nil,nil
    results={}
    local id=E.ItemID(query)
    if id then
        if C_Item.DoesItemExistByID(id) then results[1]=id end
        results.variant=variant or select(2,E.LinkVariant(query,id))
        submitted=query
        Populate()
        return
    end
    if query=="" or query:match("^%d+$") then submitted=query;Populate();return end
    local needle=strlower(query)
    local found={}
    local function Include(item)
        if not found[item] then
            found[item]=true
            results[#results+1]=item
        end
    end
    local exact=C_Item.GetItemInfoInstant(query)
    if E.Number(exact) and exact>0 then Include(exact);selection.allItems=exact end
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
    Source(E.KnownItems())
    local index,key=1,nil
    searching=results
    local token=results
    local yielded=false
    local function Batch()
        if searching~=token or view~="allItems" or not window:IsVisible() then return end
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
                        if name==needle then selection.allItems=item end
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
    if not view or view=="overview" then return end
    CancelFilter()
    if view=="allItems" then Search(results.variant)
    else
        window.search.box:ClearFocus()
        Populate()
    end
end

-- Market and Inventory keep a fixed list. Activity gives the item
-- column the remaining width after reserving amounts and statuses.
local function Layout(f)
    local wide=area[view]==4
    local width=wide and f:GetWidth()-60 or 468
    f.headerY=Financial(view) and -166 or (wide or area[view]==2) and -104 or -76
    f.scroll:SetWidth(width)
    f.scroll:SetPoint("TOPLEFT",20,f.headerY-20)
    f.note:SetWidth(wide and width or 480)
    f.empty:ClearAllPoints()
    if wide then
        local columns=layouts[view]
        local remaining=width
        for i=2,#columns do remaining=remaining-columns[i][3] end
        columns[1][3]=remaining
        f.empty:SetPoint("CENTER",f.scroll,"CENTER")
        f.empty:SetWidth(width-32)
        f.accounts:Layout(width)
    else
        f.empty:SetPoint("RIGHT",-20,0)
        f.empty:SetWidth(f:GetWidth()-560)
    end
end

local function Switch(targetView,direct,variant)
    CancelFilter()
    if timer then timer:Cancel();timer=nil end
    if searching then searching=nil;results={} end
    window:UnregisterEvent("ITEM_DATA_LOAD_RESULT")
    wipe(pending)
    accountRows=nil
    -- Detach old elements before changing the current view.
    window.scroll:SetDataProvider(CreateDataProvider())
    view=targetView
    lastView[area[view]]=view
    for target,button in pairs(window.views) do
        button:SetShown(area[target]==area[view])
        button:SetEnabled(target~=view)
    end
    Layout(window)
    local wide=area[view]==4
    window.inspect:SetShown(wide)
    window.inspectHint:SetShown(wide)
    if wide then
        window.detail:Hide()
        window:SetPortraitToAsset(E.icon)
        window:SetTitle("NativeEconomy · Activity")
    end
    window.detail.plot:SetPoint("BOTTOMRIGHT",-20,98)
    window.detail.plot.start=nil
    if not Financial(view) then window.accounts:Reset() end
    window.accounts:Activate(Financial(view),view=="sales")
    NativeEconomyCharacterDB.ui=NativeEconomyCharacterDB.ui or {}
    NativeEconomyCharacterDB.ui.lastTab=view
    window.section=areas[area[view]]
    window.detail:SetDepth(false)
    local nested=area[view]==2 or area[view]==4
    window.search:SetPoint("TOPLEFT",20,nested and -70 or -42)
    window.search.action:SetShown(view=="allItems")
    window.search.action:Enable()
    window.search.box:SetWidth(wide and 315 or view=="allItems" and 346 or 456)
    window.disabled:SetShown(view=="overview" and not E.Enabled("wealth"))
    window.list:SetShown(view~="overview")
    window.search:SetShown(view~="overview")
    window.search.box:ClearFocus()
    if view~="overview" then
        restoring=true
        window.search.box:SetText(queries[view] or "")
        restoring=false
    end
    if view=="overview" then
        selected=nil
        window.detail:Hide()
        window:SetPortraitToAsset(E.icon)
        window:SetTitle("NativeEconomy · Overview")
        ns.dashboard(E.Enabled("wealth") and window or nil)
        return
    end
    ns.dashboard(nil)
    if view=="allItems" and direct then Search(variant) else Populate() end
end

local function SelectView(view,direct,variant)
    PanelTemplates_SetTab(window,area[view])
    E.Navigation(window)
    Switch(view,direct,variant)
end
local function CreateWindow()
    local f = E.Panel()
    -- Use the native AH's base tab template and bottom alignment.
    f.Tabs={}
    f.minTabWidth=100
    f.numTabs=#areas
    for i=1,f.numTabs do
        local b=CreateFrame("Button",f:GetName().."Tab"..i,f,"PanelTabButtonTemplate")
        f.Tabs[i]=b
        b:SetID(i)
        b:SetText(areas[i])
        PanelTemplates_TabResize(b,0,nil,f.minTabWidth)
        E.StyleControl(b,"tab")
        if i==1 then b:SetPoint("BOTTOMLEFT",f,"BOTTOMLEFT",20,-28)
        else b:SetPoint("TOPLEFT",f.Tabs[i-1],"TOPRIGHT",3,0) end
        b:SetScript("OnClick",function(self)
            SelectView(lastView[self:GetID()])
            PlaySound(SOUNDKIT.IG_CHARACTER_INFO_TAB)
        end)
    end
    f.disabled=E.Text(f,"GameFontHighlight",20,0,1040)
    f.disabled:ClearAllPoints();f.disabled:SetPoint("CENTER")
    f.disabled:SetJustifyH("CENTER")
    f.disabled:SetText("Enable wealth tracking in Settings to use Overview.")
    local list=CreateFrame("Frame",nil,f)
    list:SetAllPoints()
    f.list=list
    f.views={}
    local function ViewButton(target,title,index)
        f.views[target]=E.Button(list,title,20+index*143,-42,141,function()
            SelectView(target)
        end,nil,false,true)
    end
    ViewButton("favorites","Favorites",0)
    ViewButton("allItems","All Items",1)
    ViewButton("listings","Listings",0)
    ViewButton("transactions","Transactions",1)
    ViewButton("sales","Sales by Item",2)
    f.inspect=E.Button(list,"Inspect Item",-40,-42,136,function()
        if area[view]~=4 or not Inspectable(selected) then return end
        ns.openView("allItems",false,selected.id,selected.variant)
    end,"TOPRIGHT",true)
    f.inspectHint=E.Text(list,"GameFontDisableSmall",460,-47,340)
    f.inspectHint:ClearAllPoints()
    f.inspectHint:SetPoint("RIGHT",f.inspect,"LEFT",-12,0)
    f.inspectHint:SetJustifyH("RIGHT")
    local search=CreateFrame("Frame",nil,list)
    search:SetPoint("TOPLEFT",20,-42)
    search:SetSize(468,26)
    local box=CreateFrame("EditBox",nil,search,"SearchBoxTemplate")
    box:SetPoint("LEFT",6,0)
    box:SetSize(346,22)
    box:SetAutoFocus(false)
    box:SetScript("OnEnterPressed",ApplyQuery)
    box:HookScript("OnTextChanged",function(self)
        if restoring or not view or view=="overview" then return end
        local query=self:GetText()
        queries[view]=query
        if view=="allItems" then
            -- An edit invalidates the displayed result without starting
            -- an index scan. Search and Enter are explicit submissions.
            if searching or submitted or query=="" then
                selection.allItems,searching,submitted=nil,nil,nil
                results={}
                Populate()
            end
            return
        end
        CancelFilter()
        if query=="" then Populate();return end
        local current=view
        -- Coalesce keystrokes, especially for a long transaction history.
        filterTimer=C_Timer.NewTimer(0.15,function()
            filterTimer=nil
            if view==current and window:IsVisible() then Populate() end
        end)
    end)
    box:SetScript("OnEscapePressed",function(self) self:ClearFocus() end)
    search.action=E.Button(search,"Search",0,0,104,ApplyQuery,"RIGHT",true)
    E.StyleControl(box,"input")
    -- Keep Blizzard’s magnifier, placeholder and clear button.
    search.box=box
    f.search=search
    f.headers = {}
    for i=1,7 do
        local h = CreateFrame("Button",nil,list,"ColumnDisplayButtonShortTemplate")
        h.arrow = h:CreateTexture(nil,"OVERLAY")
        h.arrow:SetAtlas("auctionhouse-ui-sortarrow",true)
        h.arrow:SetPoint("RIGHT",-5,0)
        h:SetScript("OnClick",function()
            if not layouts[view] or not layouts[view][i] then return end
            local key = layouts[view][i][2]
            descending[view] = key==sortKey[view] and not descending[view]
            sortKey[view] = key
            if Financial(view) and accountRows then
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
    f.scrollBar=bar
    local scrollView = CreateScrollBoxListLinearView()
    scrollView:SetElementExtent(23)
    scrollView:SetElementInitializer("Button",SetupRow)
    ScrollUtil.InitScrollBoxListWithScrollBar(f.scroll,bar,scrollView)
    f.note = E.Text(list,"GameFontDisableSmall",20,0,480)
    f.note:ClearAllPoints();f.note:SetPoint("BOTTOMLEFT",20,18)
    f.empty = E.Text(list,"GameFontHighlight",540,0,500)
    f.empty:ClearAllPoints();f.empty:SetPoint("RIGHT",-20,0)
    f.empty:SetJustifyH("CENTER")
    f.detail = E.Inspector(f,NativeEconomyCharacterDB.watchPeriod or E.DefaultDays(),function(days)
        NativeEconomyCharacterDB.watchPeriod = days
    end)
    f.accounts=E.AccountControls(f,function()
        if not Financial(view) then return end
        f.accounts:Activate(true,view=="sales")
        Populate()
    end)
    f:SetScript("OnEvent",function(_,_,id,success)
        if not E.Number(id) or pending[id]~=layouts[view] or not pending[id] then return end
        pending[id]=nil
        if not next(pending) then f:UnregisterEvent("ITEM_DATA_LOAD_RESULT") end
        if not issecretvalue(success) and success and f:IsVisible() then
            local batch=ns.queueViews()
            if sortKey[view]=="name" or queries[view] and queries[view]~="" then
                batch.loadedLayout=layouts[view]
            else
                f.scroll:ForEachFrame(function(row,item)
                    if item.id==id and item.columns==layouts[view] then
                        SetupRow(row,item)
                        if selected==item then SelectItem(item,true) end
                    end
                end)
            end
        end
    end)
    f:HookScript("OnHide",function()
        pendingDockOpen=nil
        f.accounts:Reset()
        CancelFilter()
        f:UnregisterEvent("ITEM_DATA_LOAD_RESULT")
        if searching then searching=nil;results={} end
        if timer then timer:Cancel(); timer=nil end
    end)
    f.geometryChanged=function()
        f.detail:ClearAllPoints()
        f.detail:SetPoint("TOPLEFT",f,"TOPLEFT",520,0)
        f.detail:SetPoint("BOTTOMRIGHT",f,"BOTTOMRIGHT")
        f.detail:Layout(f:GetWidth()-520)
        f.disabled:SetWidth(f:GetWidth()-40)
        Layout(f)
        if ns.layoutDashboard then ns.layoutDashboard() end
        if f:IsVisible() then ns.queueViews().geometry=true end
    end
    f.geometryChanged()
    E.StylePanel(f)
    selection.favorites = NativeEconomyCharacterDB.watchSelection
    return f
end

-- Construct templates, controls and docking hooks outside lockdown. Opening
-- an existing panel only selects a view of local data.
function ns.prepareWindow()
    if window or InCombatLockdown() then return end
    window=CreateWindow()
    ns.dashboard(window,true)
end

function ns.openView(target,toggle,query,variant)
    if not area[target] then return end
    ns.prepareWindow()
    if not window or (InCombatLockdown() and window:IsProtected()) then return end
    pendingDockOpen=nil
    if toggle and window and window:IsShown() and target==view then window:Hide();return end
    if query~=nil and target~="overview" then queries[target]=tostring(query) end
    window:Show()
    window:Raise()
    SelectView(target,query~=nil,variant)
end
local function LastView()
    local state=NativeEconomyCharacterDB.ui
    local saved=state and state.lastTab
    return view or oldTabs[saved] or area[saved] and saved or "overview"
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
        ns.openView(LastView())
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
    ns.openView(LastView(),true)
end

function ns.inspectorRefresh(days)
    NativeEconomyCharacterDB.watchPeriod=days
    if not window then return end
    window.detail.plot.days=days
    if window:IsVisible() and Split(view) then ns.queueViews().detail=true end
end

function ns.favoritesChanged()
    if view=="favorites" and window:IsVisible() then ns.queueViews().favorites=true end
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
            while item do
                local i=item.index
                item.price=E.MarketValue(id,item.variant)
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
    if not window or not window:IsVisible() or view==nil then return end
    if view=="overview" then
        local disabled=not E.Enabled("wealth")
        if batch.owned and window.disabled:IsShown()~=disabled then Switch("overview")
        elseif batch.geometry and not batch.wealth then ns.dashboardResized() end
        return
    end
    if batch.geometry then window.detail.plot.start=nil end
    if batch.geometry and area[view]==4 or batch.loadedLayout==layouts[view]
        or view=="favorites" and batch.favorites or view=="inventory" and batch.inventory
        or view=="listings" and batch.auctions
        or Financial(view) and batch.transactions then
        Populate()
        return
    end
    if Split(view) then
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
                        row.cells[1]:SetText(E.DisplayPrice(item.id,item.variant))
                    end
                end)
            end
        end
    end
    if not Split(view) or not selected or not selected.id then return end
    if batch.geometry or batch.detail or batch.all then window.detail:ShowItem(selected.id,selected)
    elseif batch.items[selected.id]~=nil then window.detail:ShowItem(selected.id,selected)
    elseif batch.owned then window.detail:UpdateOwned() end
end
