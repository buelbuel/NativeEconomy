local _,ns=...
local E=ns.economy
local controls={}
local function Modern()
    return NativeEconomyDB and NativeEconomyDB.appearance=="modern"
end
local function Surface(frame)
    local fill=frame:CreateTexture(nil,"BACKGROUND",nil,-7)
    fill:SetAllPoints()
    local edges={}
    for i,point in ipairs({"TOP","BOTTOM","LEFT","RIGHT"}) do
        local edge=frame:CreateTexture(nil,"BACKGROUND",nil,-6)
        edge:SetColorTexture(.38,.39,.41,.56)
        if i<=2 then
            edge:SetPoint(point.."LEFT")
            edge:SetPoint(point.."RIGHT")
            edge:SetHeight(1)
        else
            edge:SetPoint("TOP"..point)
            edge:SetPoint("BOTTOM"..point)
            edge:SetWidth(1)
        end
        edges[i]=edge
    end
    return fill,function(show)
        fill:SetShown(show)
        for _,edge in ipairs(edges) do edge:SetShown(show) end
    end
end

-- Preserve the template's interaction, anchors and hit area. Keep native
-- regions intact so an appearance change needs no replacement controls.
function E.StyleControl(f,kind)
    local textures={}
    for _,r in ipairs({f:GetRegions()}) do
        if r:IsObjectType("Texture") and r~=f.arrow and r~=f.searchIcon then textures[r]=r:GetAlpha() end
    end
    local fill,surface=Surface(f)
    local button=f:IsObjectType("Button")
    local text=button and f:GetFontString()
    local normal=button and f:GetNormalFontObject()
    local disabled=button and f:GetDisabledFontObject()
    local highlight=button and f:GetHighlightFontObject()
    local mark
    if kind=="close" or kind=="step" then
        mark=f:CreateFontString(nil,"OVERLAY","GameFontHighlight")
        mark:SetPoint("CENTER")
        mark:SetText(kind=="close" and "×" or f==f:GetParent().Back and "−" or "+")
    end
    local function Paint()
        if not Modern() then return end
        local active=button and not f:IsEnabled() and (kind=="tab" or f.segment)
        local v=active and .27 or f.neHover and .225 or kind=="thumb" and .43 or
            kind=="input" and .075 or kind=="track" and .09 or .155
        fill:SetColorTexture(v,v+.005,v+.013,1)
        if kind=="tab" then
            f.Text:ClearAllPoints()
            f.Text:SetPoint("CENTER",0,1)
        end
    end
    if button or kind=="thumb" then
        f:HookScript("OnEnter",function() f.neHover=true;Paint() end)
        f:HookScript("OnLeave",function() f.neHover=nil;Paint() end)
        if button then
            f:HookScript("OnEnable",Paint)
            f:HookScript("OnDisable",Paint)
        end
    end
    local function Apply(modern)
        for texture,alpha in pairs(textures) do texture:SetAlpha(modern and 0 or alpha) end
        surface(modern)
        if mark then mark:SetShown(modern) end
        if kind=="close" and f.Icon then f.Icon:SetShown(not modern) end
        if text and normal then
            if highlight then f:SetHighlightFontObject(modern and GameFontHighlightSmall or highlight) end
            f:SetNormalFontObject(modern and GameFontHighlightSmall or normal)
            if disabled then f:SetDisabledFontObject(modern and ((kind=="tab" or f.segment) and GameFontHighlightSmall or GameFontDisableSmall) or disabled) end
        end
        Paint()
    end
    controls[#controls+1]=Apply
    Apply(Modern())
end
local tip=CreateFrame("GameTooltip","NativeEconomyTooltip",UIParent,"GameTooltipTemplate")
local tipFill,tipSurface=Surface(tip)
tipFill:SetColorTexture(.075,.078,.084,.99)
function E.Tooltip() return tip end
function E.HideTip() tip:Hide() end

function E.StyleRow(row,item)
    local odd=item.index%2==1
    if Modern() then
        row.stripe:SetColorTexture(1,1,1,odd and .043 or .012)
        row.selected:SetColorTexture(.75,.8,.82,.16)
        row.highlight:SetColorTexture(1,1,1,.075)
    else
        row.stripe:SetAtlas(odd and "auctionhouse-rowstripe-1" or "auctionhouse-rowstripe-2")
        row.selected:SetAtlas("auctionhouse-ui-row-select")
        row.highlight:SetAtlas("auctionhouse-ui-row-highlight")
    end
end
function E.Navigation(f)
    if not Modern() then return end
    for _,b in ipairs(f.Tabs) do
        b.Text:ClearAllPoints()
        b.Text:SetPoint("CENTER",0,1)
    end
end
function E.StylePanel(f)
    local fill,surface=Surface(f)
    fill:SetColorTexture(.085,.089,.097,.99)
    local backing=f:CreateTexture(nil,"BACKGROUND",nil,-8)
    backing:SetPoint("TOPLEFT",5,-22)
    backing:SetPoint("BOTTOMRIGHT",-5,5)
    backing:SetColorTexture(.045,.037,.03,.98)
    E.StyleControl(f.CloseButton,"close")
    local title=f:GetTitleText()
    local native={title:GetTextColor()}
    function ns.applyAppearance()
        local modern=Modern()
        surface(modern)
        backing:SetShown(not modern)
        f.Bg:SetShown(not modern)
        f.NineSlice:SetShown(not modern)
        f.PortraitContainer:SetShown(not modern)
        f:SetTitleOffsets(modern and 16 or 35,-195)
        if modern then title:SetTextColor(.91,.92,.94) else title:SetTextColor(unpack(native)) end
        tip.NineSlice:SetShown(not modern)
        tipSurface(modern)
        if f.listBg then f.listBg:SetShown(not modern) end
        if f.detail then
            f.detail.depth.title:SetTextColor(modern and .86 or 1,modern and .88 or .82,modern and .9 or 0)
        end
        if f.Tabs and f.selectedTab then PanelTemplates_SetTab(f,f.selectedTab) end
        for _,apply in ipairs(controls) do apply(modern) end
        if f.list and f.list:IsVisible() then f.scroll:ForEachFrame(f.paintRow) end
        if f.detail then f.detail.plot:Style(modern) end
        if ns.styleDashboard then ns.styleDashboard(modern) end
    end
    ns.applyAppearance()
end
