local _,ns=...
local E=ns.economy
local C=E.modern
local controls={}
local function Theme()
    return ns.renderingTheme or ns.theme or "native"
end
local function Flat()
    return Theme()=="minimal" or Theme()=="modern"
end
local function Surface(frame)
    local fill=frame:CreateTexture(nil,"BACKGROUND",nil,-7)
    fill:SetAllPoints()
    local edges={}
    for i,point in ipairs({"TOP","BOTTOM","LEFT","RIGHT"}) do
        local edge=frame:CreateTexture(nil,"BACKGROUND",nil,-6)
        edge:SetColorTexture(unpack(C.border))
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
    return fill,function(theme)
        fill:SetShown(theme~="native")
        fill:SetAlpha(theme=="minimal" and .86 or 1)
        for _,edge in ipairs(edges) do edge:SetShown(theme=="modern") end
    end
end

-- Skin only our own regions. Keep native hit boxes and all input scripts.
local accent=C.accent
local function Rule(frame)
    local rule=frame:CreateTexture(nil,"ARTWORK")
    rule:SetPoint("BOTTOMLEFT",4,0)
    rule:SetPoint("BOTTOMRIGHT",-4,0)
    rule:SetHeight(1)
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
    local nativePoints=nativeText and RegionUtil.GetPointsArray(f.Text)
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
        if not Flat() then return end
        local selected=kind=="tab" and f:GetParent().selectedTab==f:GetID()
            or f.segment and not f:IsEnabled()
        local focus=kind=="input" and f:HasFocus()
        local disabled=button and not f:IsEnabled() and not selected
        rule:SetShown(focus or (selected and Theme()=="modern") or false)
        if kind=="track" then fill:SetColorTexture(unpack(C.control))
        elseif kind=="thumb" then fill:SetColorTexture(C.muted[1],C.muted[2],C.muted[3],hover and 1 or .68)
        elseif kind=="input" then fill:SetColorTexture(unpack(C.input))
        elseif disabled then fill:SetColorTexture(1,1,1,.018)
        elseif pressed then fill:SetColorTexture(0,0,0,.26)
        elseif selected and Theme()=="minimal" then fill:SetColorTexture(1,1,1,.14)
        elseif selected then fill:SetColorTexture(accent[1],accent[2],accent[3],.12)
        elseif hover then fill:SetColorTexture(1,1,1,.105)
        elseif Theme()=="minimal" and not f.primary then fill:SetColorTexture(1,1,1,.04)
        elseif kind=="header" then fill:SetColorTexture(unpack(C.header))
        elseif kind=="tab" or f.segment or mark then fill:SetColorTexture(0,0,0,0)
        elseif f.primary then fill:SetColorTexture(accent[1]*.32,accent[2]*.32,accent[3]*.32,1)
        else fill:SetColorTexture(unpack(C.control)) end
        if mark then
            mark:SetTextColor(unpack(hover and C.text or C.muted))
        end
        if kind=="tab" then
            f.Text:ClearAllPoints()
            f.Text:SetPoint("CENTER",0,0)
            if selected then f.Text:SetTextColor(unpack(Theme()=="minimal" and C.text or accent))
            elseif hover then f.Text:SetTextColor(1,1,1)
            else f.Text:SetTextColor(unpack(C.muted)) end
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
    local function Apply(flat)
        for texture,alpha in pairs(textures) do texture:SetAlpha(flat and 0 or alpha) end
        fill:SetShown(flat)
        rule:Hide()
        if mark then
            mark:SetShown(flat)
            f:ClearAllPoints()
            if flat then f:SetSize(20,20);f:SetPoint("TOPRIGHT",-5,-3)
            else f:SetSize(w,h);f:SetPoint(unpack(point)) end
        end
        if text and normal then
            if highlight then f:SetHighlightFontObject(flat and GameFontHighlightSmall or highlight) end
            f:SetNormalFontObject(flat and GameFontHighlightSmall or normal)
            if disabled then f:SetDisabledFontObject(flat and ((kind=="tab" or f.segment) and GameFontHighlightSmall or GameFontDisableSmall) or disabled) end
        end
        if nativeText and not flat then
            RegionUtil.ApplyRegionPoints(f.Text,nativePoints)
            f.Text:SetTextColor(unpack(nativeText))
        end
        Paint()
    end
    controls[#controls+1]=Apply
    Apply(Flat())
end
local tip=CreateFrame("GameTooltip","NativeEconomyTooltip",UIParent,"GameTooltipTemplate")
tip:SetClampedToScreen(true)
local tipFill,tipSurface=Surface(tip)
tipFill:SetColorTexture(unpack(C.surface))
function E.Tooltip() return tip end
function E.HideTip() tip:Hide() end

function E.StyleRow(row,item)
    local odd=item.index%2==1
    if Flat() then
        row.star:SetVertexColor(unpack(accent))
        row.star:SetSize(13,13)
        row.stripe:SetColorTexture(1,1,1,odd and .033 or .008)
        if Theme()=="minimal" then row.selected:SetColorTexture(1,1,1,.14)
        else row.selected:SetColorTexture(accent[1],accent[2],accent[3],.18) end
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
    if not Flat() then return end
    for _,b in ipairs(f.Tabs) do b.paintTab() end
end
local paintWindow
function ns.ApplyAppearance(theme)
    tip.NineSlice:SetShown(theme=="native")
    tipSurface(theme)
    if paintWindow then paintWindow(theme) end
end

function E.StylePanel(f)
    local fill,surface=Surface(f)
    fill:SetColorTexture(unpack(C.surface))
    f:SetBackgroundColor(PANEL_BACKGROUND_COLOR)
    local strip=f:CreateTexture(nil,"BACKGROUND")
    strip:SetPoint("TOPLEFT",f,"BOTTOMLEFT",0,1)
    strip:SetPoint("TOPRIGHT",f,"BOTTOMRIGHT",0,1)
    strip:SetHeight(29)
    strip:SetColorTexture(unpack(C.surface))
    local top=f:CreateTexture(nil,"BACKGROUND")
    top:SetPoint("TOPLEFT",1,-1)
    top:SetPoint("TOPRIGHT",-1,-1)
    top:SetHeight(25)
    top:SetColorTexture(unpack(C.header))
    E.StyleControl(f.CloseButton,"close")
    local title=f:GetTitleText()
    local native={title:GetTextColor()}
    paintWindow=function(theme)
        local flat=Flat()
        surface(theme)
        strip:SetShown(flat)
        strip:SetAlpha(theme=="minimal" and .86 or 1)
        top:SetShown(theme=="modern")
        if f.scrollBar then
            local bar=f.scrollBar
            bar.Back:SetShown(not flat)
            bar.Forward:SetShown(not flat)
            bar.Track:SetPoint("TOP",0,flat and -2 or -19)
            bar.Track:SetPoint("BOTTOM",0,flat and 2 or 19)
        end
        for i,b in ipairs(f.Tabs or {}) do
            b:ClearAllPoints()
            b:SetHeight(flat and 27 or 32)
            if i==1 then b:SetPoint("BOTTOMLEFT",f,"BOTTOMLEFT",flat and 10 or 20,-28)
            else b:SetPoint("TOPLEFT",f.Tabs[i-1],"TOPRIGHT",flat and 0 or 3,0) end
        end
        f.Bg:SetShown(not flat)
        f.NineSlice:SetShown(not flat)
        f.PortraitContainer:SetShown(not flat)
        f:SetTitleOffsets(flat and 16 or 35,-195)
        if flat then title:SetTextColor(unpack(C.text)) else title:SetTextColor(unpack(native)) end
        if f.listBg then f.listBg:SetShown(not flat) end
        if f.detail then
            if flat then f.detail.depth.title:SetTextColor(unpack(C.text))
            else f.detail.depth.title:SetTextColor(1,.82,0) end
        end
        for _,apply in ipairs(controls) do apply(flat) end
        -- Let the native template choose the final active/inactive text offsets.
        if f.Tabs and f.selectedTab then PanelTemplates_SetTab(f,f.selectedTab) end
        if f.Tabs then E.Navigation(f) end
        if f.list and f.list:IsVisible() then f.scroll:ForEachFrame(f.paintRow) end
        if f.detail then f.detail.plot:Style(theme) end
        if ns.styleDashboard then ns.styleDashboard(theme) end
    end
end
