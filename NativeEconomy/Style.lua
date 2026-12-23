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

-- Skin only our own regions. Keep native hit boxes and all input scripts.
local accent={.83,.72,.47}
local function Rule(frame)
    local rule=frame:CreateTexture(nil,"ARTWORK")
    rule:SetPoint("BOTTOMLEFT",4,0)
    rule:SetPoint("BOTTOMRIGHT",-4,0)
    rule:SetHeight(2)
    rule:SetColorTexture(unpack(accent))
    return rule
end
function E.StyleControl(f,kind)
    local textures={}
    for _,r in ipairs({f:GetRegions()}) do
        if r:IsObjectType("Texture") and r~=f.arrow and r~=f.searchIcon then textures[r]=r:GetAlpha() end
    end
    local button=f:IsObjectType("Button")
    local text=button and f:GetFontString()
    local nativeText=kind=="tab" and {f.Text:GetTextColor()}
    local normal=button and f:GetNormalFontObject()
    local disabled=button and f:GetDisabledFontObject()
    local highlight=button and f:GetHighlightFontObject()
    local fill=f:CreateTexture(nil,"BACKGROUND")
    if kind=="track" or kind=="thumb" then
        fill:SetPoint("TOP")
        fill:SetPoint("BOTTOM")
        fill:SetWidth(kind=="thumb" and 5 or 2)
    else fill:SetAllPoints() end
    local rule=Rule(f)
    local mark,point,w,h
    if kind=="close" then
        mark=f:CreateFontString(nil,"OVERLAY","GameFontHighlight")
        mark:SetPoint("CENTER")
        mark:SetText("×")
        point={f:GetPoint()}
        w,h=f:GetSize()
    end
    local hover,pressed=false,false
    local function Paint()
        if not Modern() then return end
        local selected=kind=="tab" and f:GetParent().selectedTab==f:GetID()
            or f.segment and not f:IsEnabled()
        local focus=kind=="input" and f:HasFocus()
        local disabled=button and not f:IsEnabled() and not selected
        rule:SetShown(selected or focus or false)
        if kind=="track" then fill:SetColorTexture(.22,.23,.25,.7)
        elseif kind=="thumb" then fill:SetColorTexture(.71,.72,.74,hover and 1 or .68)
        elseif kind=="input" then fill:SetColorTexture(.05,.055,.062,1)
        elseif disabled then fill:SetColorTexture(1,1,1,.018)
        elseif pressed then fill:SetColorTexture(0,0,0,.26)
        elseif selected then fill:SetColorTexture(.83,.72,.47,.12)
        elseif hover then fill:SetColorTexture(1,1,1,.105)
        elseif kind=="header" then fill:SetColorTexture(1,1,1,.043)
        elseif kind=="tab" or f.segment or mark then fill:SetColorTexture(0,0,0,0)
        elseif f.primary then fill:SetColorTexture(.27,.235,.17,1)
        else fill:SetColorTexture(.15,.16,.175,1) end
        if mark then
            mark:SetTextColor(hover and 1 or .8,hover and .67 or .81,hover and .62 or .83)
        end
        if kind=="tab" then
            f.Text:ClearAllPoints()
            f.Text:SetPoint("CENTER",0,0)
            if selected then f.Text:SetTextColor(unpack(accent))
            elseif hover then f.Text:SetTextColor(1,1,1)
            else f.Text:SetTextColor(.73,.75,.77) end
        end
    end
    if kind=="tab" then f.paintTab=Paint end
    if kind=="input" then
        f:HookScript("OnEditFocusGained",Paint)
        f:HookScript("OnEditFocusLost",Paint)
    elseif button or kind=="thumb" then
        f:HookScript("OnEnter",function() hover=true;Paint() end)
        f:HookScript("OnLeave",function() hover,pressed=false,false;Paint() end)
        f:HookScript("OnMouseDown",function() pressed=true;Paint() end)
        f:HookScript("OnMouseUp",function() pressed=false;Paint() end)
        if button then
            f:HookScript("OnEnable",Paint)
            f:HookScript("OnDisable",Paint)
        end
    end
    local function Apply(modern)
        for texture,alpha in pairs(textures) do texture:SetAlpha(modern and 0 or alpha) end
        fill:SetShown(modern)
        rule:Hide()
        if mark then
            mark:SetShown(modern)
            f:ClearAllPoints()
            if modern then f:SetSize(20,20);f:SetPoint("TOPRIGHT",-5,-3)
            else f:SetSize(w,h);f:SetPoint(unpack(point)) end
        end
        if text and normal then
            if highlight then f:SetHighlightFontObject(modern and GameFontHighlightSmall or highlight) end
            f:SetNormalFontObject(modern and GameFontHighlightSmall or normal)
            if disabled then f:SetDisabledFontObject(modern and ((kind=="tab" or f.segment) and GameFontHighlightSmall or GameFontDisableSmall) or disabled) end
        end
        if nativeText and not modern then f.Text:SetTextColor(unpack(nativeText)) end
        Paint()
    end
    controls[#controls+1]=Apply
    Apply(Modern())
end
local tip=CreateFrame("GameTooltip","NativeEconomyTooltip",UIParent,"GameTooltipTemplate")
tip:SetClampedToScreen(true)
local tipFill,tipSurface=Surface(tip)
tipFill:SetColorTexture(.075,.078,.084,.99)
function E.Tooltip() return tip end
function E.HideTip() tip:Hide() end

function E.StyleRow(row,item)
    local odd=item.index%2==1
    if Modern() then
        row.star:SetVertexColor(.93,.78,.45)
        row.star:SetSize(13,13)
        row.stripe:SetColorTexture(1,1,1,odd and .033 or .008)
        row.selected:SetColorTexture(.83,.72,.47,.18)
        row.highlight:SetColorTexture(1,1,1,.075)
    else
        row.star:SetVertexColor(1,1,1)
        row.star:SetSize(15,15)
        row.stripe:SetAtlas(odd and "auctionhouse-rowstripe-1" or "auctionhouse-rowstripe-2")
        row.selected:SetAtlas("auctionhouse-ui-row-select")
        row.highlight:SetAtlas("auctionhouse-ui-row-highlight")
    end
end
function E.Navigation(f)
    if not Modern() then return end
    for _,b in ipairs(f.Tabs) do b.paintTab() end
end
function E.StylePanel(f)
    local fill,surface=Surface(f)
    fill:SetColorTexture(.085,.089,.097,1)
    f:SetBackgroundColor(PANEL_BACKGROUND_COLOR)
    local strip=f:CreateTexture(nil,"BACKGROUND")
    strip:SetPoint("TOPLEFT",f,"BOTTOMLEFT",0,1)
    strip:SetPoint("TOPRIGHT",f,"BOTTOMRIGHT",0,1)
    strip:SetHeight(29)
    strip:SetColorTexture(.065,.069,.077,1)
    local top=f:CreateTexture(nil,"BACKGROUND")
    top:SetPoint("TOPLEFT",1,-1)
    top:SetPoint("TOPRIGHT",-1,-1)
    top:SetHeight(25)
    top:SetColorTexture(.115,.12,.13,1)
    E.StyleControl(f.CloseButton,"close")
    local title=f:GetTitleText()
    local native={title:GetTextColor()}
    function ns.applyAppearance()
        local modern=Modern()
        surface(modern)
        strip:SetShown(modern)
        top:SetShown(modern)
        if f.scrollBar then
            local bar=f.scrollBar
            bar.Back:SetShown(not modern)
            bar.Forward:SetShown(not modern)
            bar.Track:SetPoint("TOP",0,modern and -2 or -19)
            bar.Track:SetPoint("BOTTOM",0,modern and 2 or 19)
        end
        for i,b in ipairs(f.Tabs or {}) do
            b:ClearAllPoints()
            b:SetHeight(modern and 27 or 32)
            if i==1 then b:SetPoint("BOTTOMLEFT",f,"BOTTOMLEFT",modern and 10 or 20,-28)
            else b:SetPoint("TOPLEFT",f.Tabs[i-1],"TOPRIGHT",modern and 0 or 3,0) end
        end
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
        if f.Tabs then E.Navigation(f) end
        if f.list and f.list:IsVisible() then f.scroll:ForEachFrame(f.paintRow) end
        if f.detail then f.detail.plot:Style(modern) end
        if ns.styleDashboard then ns.styleDashboard(modern) end
    end
    ns.applyAppearance()
end
