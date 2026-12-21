local _,ns=...
local E,AH=ns.economy,C_AuctionHouse
local floor=math.floor

-- Five distinct unit asks, each followed by total units, eligible units
-- and their exact combined buyout. Never price a fraction of a lot.
function E.AddLevel(b,price,n,cost,own)
    b.total=(b.total or 0)+n
    b.rows=(b.rows or 0)+1
    if own==nil then b.uncertain=true end
    if own then b.own=(b.own or 0)+n end
    for i=1,17,4 do
        if not b[i] or price<b[i] then
            for j=20,i+4,-1 do b[j]=b[j-4] end
            b[i],b[i+1],b[i+2],b[i+3]=price,0,0,0
        end
        if b[i]==price then
            b[i+1]=b[i+1]+n
            if not own then b[i+2],b[i+3]=b[i+2]+n,b[i+3]+cost end
            return
        end
    end
end

local books,overrides={},{}
local count=0
local cache={}
function E.LoadDepth(db,now)
    books,overrides,cache,count={},{},{},0
    if not db then return end
    if db.depthAt and now>=db.depthAt and now-db.depthAt<3600 then
        books,count=db.depth,db.depthCount
    else
        db.depth,db.depthCount,db.depthAt=nil,nil,nil
    end
    overrides=db.details or {}
    db.details=overrides
    for id,b in pairs(overrides) do
        if b.at>now or now-b.at>=3600 or db.depthAt and b.at<db.depthAt then
            overrides[id]=nil
        elseif b[1] then count=count+1 end
    end
end
function E.ScanDepth(j,db)
    db.depth,db.depthAt,db.depthCount=j.depth,j.at,j.items
    -- A complete item search may have finished while replication ran.
    for id,b in pairs(db.details or {}) do
        if b.at>=j.at and j.depth[id] then
            j.depth[id]=nil
            db.depthCount=db.depthCount-1
        end
    end
end
function E.SearchDepth(id,b,at)
    local db=E.LocalScans()
    if not db or db.depthAt and db.depthAt>at then return end
    db.details=overrides
    if books[id] then
        books[id]=nil
        db.depthCount=db.depthCount-1
        count=count-1
    end
    local old=overrides[id]
    if old and old[1] then count=count-1 end
    b.at=at
    overrides[id]=b
    if b[1] then count=count+1 end
    db.lastDetail=at
    cache[id]=nil
    E.ScheduleDepth(at)
    local batch=ns.queueViews()
    batch.items[id]=batch.items[id] or false
end
function E.ExpireDepth(now)
    local nextAt
    for id,b in pairs(overrides) do
        if now-b.at>=3600 then
            if b[1] then count=count-1 end
            overrides[id],cache[id]=nil,nil
            local items=ns.queueViews().items
            items[id]=items[id] or false
        elseif not nextAt or b.at<nextAt then nextAt=b.at end
    end
    return nextAt
end
function E.Depth(id)
    local b=overrides[id] or books[id]
    if not b or not b[1] then return end
    local at=b.at or E.LocalScans().depthAt
    if at and time()-at<3600 then return b,at,b.at and "AH search" or "AH scan" end
end
function E.DepthSources() return books,overrides,count end
function E.BookKey(id,b)
    return b.key or AH.MakeItemKey(id,0,b.suffix or 0,0)
end

-- Compare whole price levels. A higher target must clear every cheaper
-- eligible lot. Use the best total net among the observed targets.
function E.Analysis(id)
    local b,at,source=E.Depth(id)
    if not b then return end
    local day=floor(time()/86400)
    local a=cache[id]
    if a and a.day==day and a.book==b then return a end
    a={id=id,book=b,at=at,source=source,day=day,ask=b[1],quantity=b[2],low=b.total<=5}
    cache[id]=a
    local n,cost=0,0
    if not b.mixed then
        for i=1,17,4 do
            local price=b[i]
            if not price then break end
            if n>0 then
                local net=E.SaleNet(price*n)
                local gain=net-cost
                if gain>(a.gain or 0) then
                    a.gain,a.cost,a.net,a.quantity,a.target=gain,cost,net,n,price
                    a.roi,a.unit=100*gain/cost,floor(gain/n)
                end
            end
            n,cost=n+b[i+2],cost+b[i+3]
        end
    end
    local values={}
    for _,p in ipairs(E.History(id,false,7,true)) do
        if p.at<at then
            values[#values+1]=p.price
            a.previous=p.price
        end
    end
    -- Retrieve the preceding intraday ask even on the first day.
    local prevAt=0
    local function Previous(t,v)
        if v and t<at and t>prevAt then prevAt,a.previous=t,v end
    end
    for _,p in ipairs(E.History(id,true,1,true)) do Previous(p.at,p.price) end
    a.samples=#values
    if #values>0 then
        table.sort(values)
        local m=floor((#values+1)/2)
        a.median=floor((values[m]+values[#values-m+1])/2)
        a.below=a.ask<a.median
    end
    a.up=a.previous and a.ask>a.previous
    a.down=a.previous and a.ask<a.previous
    return a
end

local function SellLocation(id,key)
    for bag=0,NUM_TOTAL_BAG_FRAMES do
        local slots=C_Container.GetContainerNumSlots(bag)
        if not E.Number(slots) then return end
        for slot=1,slots do
            local item=C_Container.GetContainerItemID(bag,slot)
            if E.Number(item) and item==id then
                local loc=ItemLocation:CreateFromBagAndSlot(bag,slot)
                local valid=AH.IsSellItemValid(loc,false)
                if not issecretvalue(valid) and valid then
                    local actual=AH.GetItemKeyFromItem(loc)
                    if E.Table(actual) and not hasanysecretvalues(actual.itemSuffix,actual.battlePetSpeciesID,actual.itemLevel)
                        and actual.itemSuffix==key.itemSuffix and actual.battlePetSpeciesID==key.battlePetSpeciesID
                        and (key.itemLevel==0 or actual.itemLevel==key.itemLevel) then return loc end
                end
            end
        end
    end
end
function E.MarketAction(id,action)
    if InCombatLockdown() then return "Unavailable in combat." end
    local f=AuctionHouseFrame
    if not f or not f:IsVisible() or not E.AtFactionHouse() then return "Open the faction Auction House." end
    local b=E.Depth(id)
    if not b then return "Refresh this item's market depth." end
    local key=E.BookKey(id,b)
    if action=="favorite" then
        if b.mixed then return "Search a single variant first." end
        if not AH.FavoritesAreAvailable() then return "Favorites unavailable." end
        local state=AH.IsFavoriteItem(key)
        if issecretvalue(state) or type(state)~="boolean" then return "Favorite status unavailable." end
        if not state and AH.HasMaxFavorites() then return "Watchlist full. Remove a favorite first." end
        AH.SetFavoriteItem(key,not state)
        return
    end
    if AuctionHouseMultisellProgressFrame:IsShown() then return "Wait for posting to finish." end
    if action=="sell" then
        if b.mixed then return "Search a single variant first." end
        local loc=SellLocation(id,key)
        if not loc then return "No matching auctionable item in your bags." end
        local status=AH.GetItemCommodityStatus(loc)
        if not E.Number(status) or status==Enum.ItemCommodityStatus.Unknown then return "Item data unavailable." end
        f:SetPostItem(loc)
    else
        if not AH.IsThrottledMessageSystemReady() then return "Auction House busy. Try again shortly." end
        local info=AH.GetItemKeyInfo(key)
        if b.mixed or not b.key and not b.commodity and (not E.Table(info) or issecretvalue(info.isCommodity) or not info.isCommodity) then
            local name=C_Item.GetItemNameByID(id)
            if issecretvalue(name) or not name then return "Item name unavailable." end
            f:SetDisplayMode(AuctionHouseFrameDisplayMode.Buy)
            f.SearchBar:SetSearchText(name)
            f.SearchBar:StartSearch()
            return
        end
        if not E.Table(info) or issecretvalue(info.isCommodity) then return "Item data unavailable. Search by name in the Auction House." end
        f:SelectBrowseResult({itemKey=key,minPrice=b[1]})
    end
end
