local _, ns = ...
local E, AH = ns.economy, C_AuctionHouse
local browsing, pending, waitingForInfo = false, {}, {}

-- A character-local mirror. The four fields belong to the native ItemKey.
-- Suffixes can be negative, and two favorites can share a price history.
local keyFields={"itemLevel","itemSuffix","battlePetSpeciesID"}
local function CopyKey(key)
    if not E.Table(key) or not E.Number(key.itemID) or key.itemID == 0 then return end
    local copy = {itemID=key.itemID}
    for _, field in ipairs(keyFields) do
        local v = key[field]
        if issecretvalue(v) or (v ~= nil and type(v) ~= "number") then return end
        copy[field] = v or 0
    end
    return copy, table.concat({copy.itemID, copy.itemLevel, copy.itemSuffix, copy.battlePetSpeciesID}, ":")
end

E.CopyKey=CopyKey

local function Metadata(entry)
    local info = AH.GetItemKeyInfo(entry.key)
    if not E.Table(info) or issecretvalue(info.itemName) or not info.itemName or info.itemName == ""
        or not E.Number(info.iconFileID) or info.iconFileID == 0 then
        waitingForInfo[entry.key.itemID] = true
        return false
    end
    if entry.name == info.itemName and entry.icon == info.iconFileID then return false end
    entry.name, entry.icon = info.itemName, info.iconFileID
    return true
end

local function Remember(token, key)
    local cache = NativeEconomyCharacterDB.favorites
    local entry = cache[token]
    if entry then return Metadata(entry) end
    entry = {token=token, key=key}
    cache[token] = entry
    Metadata(entry)
    return true
end

-- FAVORITES_UPDATED has no payload. Verify membership directly, including
-- items with no current listings. An absent browse row never removes a key.
local function Favorite(key)
    local value=AH.IsFavoriteItem(key)
    if not issecretvalue(value) then return value end
end

local function Reconcile()
    if not AH.FavoritesAreAvailable() then return end
    local cache = NativeEconomyCharacterDB.favorites
    local changed = false
    for token, entry in pairs(cache) do
        if Favorite(entry.key) == false then
            cache[token] = nil
            changed = true
        end
    end
    for token, key in pairs(pending) do
        if Favorite(key) then
            pending[token] = nil
            changed = Remember(token, key) or changed
        end
    end
    if changed then ns.favoritesChanged() end
end

local function CancelBrowse()
    browsing = false
end

function ns.initFavorites()
    local db = NativeEconomyCharacterDB
    if not E.Table(db.favorites) then db.favorites={} end
    for token,entry in pairs(db.favorites) do
        if not E.Table(entry) or not E.Table(entry.key) or not E.Number(entry.key.itemID) or entry.key.itemID==0 then
            db.favorites[token]=nil
        end
    end
    -- Results have no query ID. Observe the native request and invalidate it
    -- if another browse operation takes over, including one from another addon.
    hooksecurefunc(AH, "SearchForFavorites", function() browsing = true end)
    hooksecurefunc(AH, "SendBrowseQuery", CancelBrowse)
    hooksecurefunc(AH, "SearchForItemKeys", CancelBrowse)
    hooksecurefunc(AH, "SetFavoriteItem", function(itemKey, state)
        local key, token = CopyKey(itemKey)
        if not key or issecretvalue(state) then return end
        pending[token] = state and key or nil
        Reconcile()
    end)
end

function ns.favoriteEvent(event, id)
    if event == "AUCTION_HOUSE_CLOSED" then
        browsing = false
        wipe(pending)
        wipe(waitingForInfo)
    elseif event == "AUCTION_HOUSE_BROWSE_FAILURE" then
        browsing = false
    elseif event == "AUCTION_HOUSE_SHOW" or event == "AUCTION_HOUSE_FAVORITES_UPDATED" then
        if AuctionHouseFrame and AuctionHouseFrame:IsShown() then Reconcile() end
    elseif event == "ITEM_KEY_ITEM_INFO_RECEIVED" then
        if not E.Number(id) or not waitingForInfo[id] then return end
        waitingForInfo[id] = nil
        local changed = false
        for _, entry in pairs(NativeEconomyCharacterDB.favorites) do
            if entry.key.itemID == id then changed = Metadata(entry) or changed end
        end
        if changed then ns.favoritesChanged() end
    elseif browsing and AH.HasFullBrowseResults() then
        browsing = false
        if not AuctionHouseFrame or not AuctionHouseFrame:IsShown()
            or AuctionHouseFrame:GetBrowseSearchContext() ~= AuctionHouseSearchContext.AllFavorites
            or not AH.FavoritesAreAvailable() or not AH.HasFavorites() then return end
        local results = AH.GetBrowseResults()
        if not E.Table(results) then return end
        local confirmed = {}
        for _, row in ipairs(results) do
            if not E.Table(row) then return end
            local key, token = CopyKey(row.itemKey)
            if not key or not Favorite(key) then return end
            confirmed[token] = {key=key, quantity=row.totalQuantity}
        end
        local now, cache = time(), NativeEconomyCharacterDB.favorites
        -- A missing result clears availability, never membership.
        for token,entry in pairs(cache) do
            if not confirmed[token] then entry.available,entry.availableAt = nil,nil end
        end
        for token, row in pairs(confirmed) do
            Remember(token, row.key)
            local entry = cache[token]
            entry.available = E.Number(row.quantity) and row.quantity or nil
            entry.availableAt = now
        end
        ns.favoritesChanged()
    end
end
