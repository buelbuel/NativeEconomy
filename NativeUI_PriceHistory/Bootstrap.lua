local _, ns = ...
local revision = "preview 4"
local lastClick = "none"

local function Open(value)
    if type(ns.open) ~= "function" then
        print("NativeUI Price History | Chart code did not initialize. Enable Lua errors and reload.")
        return
    end
    local ok, err = pcall(ns.open, value)
    if not ok then
        print("NativeUI Price History | "..tostring(err))
        geterrorhandler()(err)
    end
end

SLASH_NATIVEUIPRICEHISTORY1 = "/nph"
SlashCmdList.NATIVEUIPRICEHISTORY = function(msg)
    if msg == "status" then
        print("NativeUI Price History | "..revision.." | chart: "..type(ns.open)..
            " | data: "..(type(ns.data) == "table" and "loaded" or "missing")..
            " | last click: "..lastClick)
        return
    end
    Open(msg ~= "" and msg or nil)
end
function NativeUI_OpenPriceHistory(value) Open(value) end

local function Plain(value)
    return not (issecretvalue and issecretvalue(value))
end

local function RowItemID(row)
    if not row or not row.GetRowData then return end
    local data = row:GetRowData()
    if type(data) ~= "table" or (issecrettable and issecrettable(data)) then return end
    local key = data.itemKey
    if type(key) ~= "table" or (issecrettable and issecrettable(key)) then return end
    local id = key.itemID
    if Plain(id) and type(id) == "number" and id > 0 then return id end
end

local function HoveredAuctionItem()
    local ah = AuctionHouseFrame
    if not ah or not ah:IsShown() then return end
    local inside = false
    -- Read the actual mouse focus at click time, including cells/icons.
    local foci = GetMouseFoci and GetMouseFoci()
    if not foci and GetMouseFocus then foci = {GetMouseFocus()} end
    for _, focus in ipairs(foci or {}) do
        local node = focus
        local candidate
        for i = 1, 24 do
            if not node then break end
            candidate = candidate or RowItemID(node)
            if node == ah then
                inside = true
                if candidate then return candidate end
                break
            end
            node = node.GetParent and node:GetParent()
        end
    end
    -- Some table cells are not the mouse focus. Examine only visible
    -- browse rows, once per explicit click, never on a frame update.
    local browse = ah.BrowseResultsFrame
    local list = browse and browse:IsShown() and browse.ItemList
    local scroll = list and list.ScrollBox
    if scroll and scroll.ForEachFrame then
        local id
        scroll:ForEachFrame(function(row)
            if not id and row:IsVisible() and row:IsMouseOver() then
                id = RowItemID(row)
            end
        end)
        if id then return id end
    end
    if inside and GameTooltip and GameTooltip:IsShown() then
        local _, link = GameTooltip:GetItem()
        if Plain(link) and link then return link end
        local data = GameTooltip.GetTooltipData and GameTooltip:GetTooltipData()
        if type(data) == "table" and not (issecrettable and issecrettable(data))
            and Plain(data.type) and data.type == Enum.TooltipDataType.Item and Plain(data.id) then
            return data.id
        end
    end
end

local listener = CreateFrame("Frame")
listener:RegisterEvent("PLAYER_LOGIN")
local ok, err = pcall(listener.RegisterEvent, listener, "GLOBAL_MOUSE_DOWN")
if not ok then
    print("NativeUI Price History | Mouse event unavailable: "..tostring(err))
end
listener:SetScript("OnEvent", function(self, event, button)
    if event == "PLAYER_LOGIN" then
        self:UnregisterEvent(event)
        print("NativeUI Price History | "..revision.." | chart: "..(type(ns.open) == "function" and "ready" or "FAILED").." | Alt + Right Click in AH.")
        return
    end
    if button ~= "RightButton" or not IsAltKeyDown() or InCombatLockdown() then return end
    if not AuctionHouseFrame or not AuctionHouseFrame:IsShown() then return end
    local success, item = pcall(HoveredAuctionItem)
    if not success then
        lastClick = "error: "..tostring(item)
        print("NativeUI Price History | "..lastClick)
        return
    end
    if not item then
        lastClick = "no auction item under mouse"
        print("NativeUI Price History | "..lastClick)
        return
    end
    lastClick = tostring(item)
    -- Snapshot the item before Blizzard's click changes the tooltip.
    -- Open after the native mouse handler, without replacing protected scripts.
    C_Timer.After(0, function() Open(item) end)
end)
