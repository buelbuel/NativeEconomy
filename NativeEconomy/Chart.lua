local _, ns = ...
local GameTooltip=ns.economy.Tooltip()
local E = ns.economy

E.periods = {1, 7, 30, 90}
function E.PeriodLabel(days)
    return days == 1 and "24h" or days.."d"
end

local function HideHover(plot)
    plot:SetScript("OnUpdate", nil)
    plot.lastSample = nil
    plot.cross:Hide()
    for _, marker in ipairs(plot.markers) do marker:Hide() end
    if GameTooltip:GetOwner() == plot then GameTooltip:Hide() end
end

-- Points are chronological. Search original observations, never the subset
-- used to draw a long wealth series.
local function LowerBound(points, stamp, first, last)
    local lo, hi = first, last + 1
    while lo < hi do
        local mid = math.floor((lo+hi)/2)
        if points[mid].at < stamp then lo = mid+1 else hi = mid end
    end
    return lo
end

local function Nearest(points, stamp, first, last)
    local i = LowerBound(points, stamp, first, last)
    if i > last or (i > first and stamp-points[i-1].at <= points[i].at-stamp) then i = i-1 end
    return points[i],i
end

local function Balance(p,key,market)
    if key=="net" and p.market~=market then return end
    if E.Number(p[key]) then return p[key] end
end

local function Stamp(p)
    return date(p.daily and "!%d.%m.%Y (UTC day)" or "%d.%m.%Y %H:%M:%S",p.at)
end

-- Snap only to an original row. Cursor height disambiguates changes
-- recorded in the same second without merging their balances.
local function Observation(plot,x,y)
    local samples=plot.samples
    if not samples[1] then return end
    local stamp=plot.start+x/plot:GetWidth()*plot.span
    if stamp<samples[1].at and (samples[1].at-stamp)*plot:GetWidth()/plot.span>6 then return end
    local best,index=Nearest(samples,stamp,1,#samples)
    if plot.market then return best end
    local value=plot.low+y/plot:GetHeight()*plot.range
    local distance=math.huge
    local i=LowerBound(samples,best.at,1,index)
    while samples[i] and samples[i].at==best.at do
        for _,s in ipairs(plot.series) do
            local v=Balance(samples[i],s.key,plot.wealthMarket)
            if v and math.abs(v-value)<distance then
                best,distance=samples[i],math.abs(v-value)
            end
        end
        i=i+1
    end
    return best
end

local function Hover(plot,elapsed)
    plot.elapsed=plot.elapsed+elapsed
    if plot.elapsed<1/30 then return end
    plot.elapsed=0
    local mx,my=GetCursorPosition()
    local scale=plot:GetEffectiveScale()
    local x,y=mx/scale-plot:GetLeft(),my/scale-plot:GetBottom()
    local best=Observation(plot,x,y)
    if best and best==plot.lastSample and GameTooltip:GetOwner()==plot then return end
    if not best and plot.lastSample==false then return end
    plot.lastSample=best or false
    local sx=best and (best.at-plot.start)/plot.span*plot:GetWidth() or 0
    plot.cross:SetPoint("BOTTOM",plot,"BOTTOMLEFT",sx,0)
    plot.cross:SetHeight(plot:GetHeight())
    plot.cross:SetShown(best~=nil)
    if not best and not plot.series[1].edge and not (plot.series[2] and plot.series[2].edge) then
        for _,marker in ipairs(plot.markers) do marker:Hide() end
        if GameTooltip:GetOwner()==plot then GameTooltip:Hide() end
        return
    end
    GameTooltip:SetOwner(plot,"ANCHOR_CURSOR")
    GameTooltip:SetText(best and Stamp(best) or "Last known before this period")
    if best and best.source then GameTooltip:AddLine(best.source) end
    for i,s in ipairs(plot.series) do
        local marker=plot.markers[i]
        local value=best and Balance(best,s.key,plot.wealthMarket)
        local r,g,b=unpack(s.color)
        marker:SetShown(value~=nil)
        if value then
            local sy=(value-plot.low)/plot.range*plot:GetHeight()
            marker:SetPoint("CENTER",plot,"BOTTOMLEFT",sx,sy)
            GameTooltip:AddDoubleLine(s.label,E.Money(value),r,g,b,1,1,1)
        elseif s.edge and (not best or #s.indices==0) then
            GameTooltip:AddDoubleLine("Last known "..s.label,E.Money(s.edge[s.key]),r,g,b,1,1,1)
            GameTooltip:AddLine(Stamp(s.edge)..(s.edge.source and " · "..s.edge.source or ""))
            if s.key=="net" and s.edge.partial then GameTooltip:AddLine(s.edge.reason or "Incomplete valuation") end
        elseif best then
            GameTooltip:AddDoubleLine(s.label,"Unavailable",r,g,b,unpack(E.colors.missing))
        end
        if s.median and best then GameTooltip:AddDoubleLine("Median",E.Money(s.median,true)) end
    end
    if best and not plot.market then
        local function Detail(label,v)
            if E.Number(v) then GameTooltip:AddDoubleLine(label,E.Money(v),.78,.8,.82,1,1,1) end
        end
        if best.market==plot.wealthMarket then
            if best.valuation==1 and best.net then GameTooltip:AddLine("Assets estimated at Market Value") end
            Detail("Inventory",best.bag)
            Detail("Bank",best.bank)
            Detail("Auctions and mailed items",best.ah)
            if best.pending~=0 then Detail("Pending gold",best.pending) end
        end
        if best.partial then
            GameTooltip:AddLine(best.reason or "Incomplete valuation",.75,.75,.75,true)
        end
    end
    if plot.low>0 then GameTooltip:AddLine("Scale starts at "..E.Money(plot.low,true),.68,.7,.72) end
    GameTooltip:Show()
end

local function StartHover(plot)
    if not plot.series then return end
    plot.elapsed = 1
    plot:SetScript("OnUpdate", Hover)
    Hover(plot, 0)
end

local function Summary(plot,s)
    if not s.low then return end
    local samples,indices=plot.samples,s.indices
    local change,percent="—",""
    if #indices>1 then
        local first=samples[indices[1]].net
        local delta=samples[indices[#indices]].net-first
        local color=delta>0 and "|cff83c99a" or delta<0 and "|cffe18b84" or "|cffbec2c8"
        local sign=delta>0 and "+" or delta<0 and "-" or ""
        if first>0 then
            local pct=100*math.abs(delta)/first
            local amount=pct>0 and pct<0.01 and "<0.01" or sign..string.format("%.2f",pct)
            percent="  ("..amount.."%)"
        end
        change=color..sign..E.Money(math.abs(delta),true)..percent.."|r"
    end
    local totals="High  "..E.Money(s.high,true).."    Low  "..E.Money(s.low,true).."    Change  "
    plot.summary:SetText("Net Worth    "..totals..change)
    if plot.summary:IsTruncated() then plot.summary:SetText(totals..change) end
end

local function Axis(low,high)
    local pad=math.max(1,(high-low)*.06)
    if low==high then pad=2 end
    local bottom,top=math.max(0,low-pad),high+pad
    local target=math.max(1,(top-bottom)/5)
    local unit=10^math.floor(math.log(target)/math.log(10))
    local tick=math.ceil(target/unit)*unit
    local base=math.floor(bottom/tick)*tick
    return base,tick,math.ceil((top-base)/tick)
end

local function Unsnapped(region)
    if region.SetSnapToPixelGrid then region:SetSnapToPixelGrid(false) end
    if region.SetTexelSnappingBias then region:SetTexelSnappingBias(0) end
end

-- SimpleLine exposes endpoints and thickness, but no join or AA mode.
-- Overlap at interior joins only. Leave recorded endpoints unsnapped.
local function Stroke(plot,s,x,y,x2,y2,alpha,join)
    local dx,dy=x2-x,y2-y
    if dx==0 and dy==0 then return end
    if join then
        local extra=.8/math.sqrt(dx*dx+dy*dy)
        x,y=x-dx*extra,y-dy*extra
    end
    local n=plot.lineCount+1
    local line=plot.lines[n]
    if not line then
        line=plot.canvas:CreateLine(nil,"ARTWORK")
        Unsnapped(line)
        line:SetThickness(2)
        plot.lines[n]=line
    end
    line:SetColorTexture(s.color[1],s.color[2],s.color[3],alpha)
    line:SetStartPoint("BOTTOMLEFT",plot,x,y)
    line:SetEndPoint("BOTTOMLEFT",plot,x2,y2)
    line:Show()
    plot.lineCount=n
end

-- Adjacent solid trapezoids share a physical pixel edge. No per-segment
-- gradient, overlap or fill across an uncertain interval.
local function Fill(plot,s,x,y,x2,y2)
    local pixel,left=plot.pixel,plot:GetLeft()
    x=math.floor((left+x)/pixel+.5)*pixel-left
    x2=math.floor((left+x2)/pixel+.5)*pixel-left
    local height=math.max(y,y2)
    if x2<=x or height<=0 then return end
    local n=plot.fillCount+1
    local fill=plot.fills[n]
    if not fill then
        fill=plot.canvas:CreateTexture(nil,"BACKGROUND")
        Unsnapped(fill)
        plot.fills[n]=fill
    end
    fill:SetColorTexture(s.color[1],s.color[2],s.color[3],.085)
    fill:SetPoint("BOTTOMLEFT",plot,x,0)
    fill:SetPoint("BOTTOMRIGHT",plot,"BOTTOMLEFT",x2,0)
    fill:SetHeight(height)
    fill:SetVertexOffset(UPPER_LEFT_VERTEX,0,y-height)
    fill:SetVertexOffset(UPPER_RIGHT_VERTEX,0,y2-height)
    fill:Show()
    plot.fillCount=n
end

local function Paint(plot,series,request)
    local low,high,reference
    for _,s in ipairs(series) do
        local first=plot.samples[s.indices[1]]
        if first and first.at==plot.start then s.edge=nil end
        if s.edge then
            local v=s.edge[s.key]
            low,high=math.min(low or v,v),math.max(high or v,v)
            if not first then reference=reference and "balances" or s.label end
        end
        if s.low then
            low,high=math.min(low or s.low,s.low),math.max(high or s.high,s.high)
        end
    end
    plot.empty:SetShown(not low)
    if not low then
        local day=plot.samples.dayOnly
        plot.empty:SetText(day and Stamp(day).." · "..E.Money(day.price,true)
            or plot.market and "No recorded price." or "No wealth observations in this period.")
        return
    end
    if plot.summary then
        Summary(plot,series[1])
        if reference then plot.scaleNote:SetText("Last known "..reference) end
    end
    local base,tick,steps=Axis(low,high)
    plot.low,plot.range=base,steps*tick
    plot.pixel=PixelUtil.GetPixelToUIUnitFactor()/plot:GetEffectiveScale()
    local margin = 58
    for i=1,steps+1 do
        local label = plot.ylabels[i]
        if not label then
            label = plot:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            plot.ylabels[i] = label
            local line = plot:CreateTexture(nil, "BACKGROUND")
            line:SetColorTexture(0.68,0.69,0.7,0.10)
            label:SetTextColor(.75,.77,.79)
            plot.grid[i] = line
        end
        label:SetText(E.Money(base + (i-1)*tick, true))
        margin = math.max(margin, label:GetStringWidth()+8)
    end
    plot:SetPoint("TOPLEFT", plot:GetParent(), "TOPLEFT", 20+margin, -(plot.top or 134))
    local w,h = plot:GetWidth(), plot:GetHeight()
    if w <= 0 or h <= 0 then return end
    for i=1,steps+1 do
        local y = h*(i-1)/steps
        local line, label = plot.grid[i], plot.ylabels[i]
        line:SetPoint("BOTTOMLEFT", plot, "BOTTOMLEFT", 0, y)
        line:SetSize(w,plot.pixel)
        line:Show()
        label:SetPoint("RIGHT", plot, "BOTTOMLEFT", -8, y)
        label:Show()
    end
    local format = plot.days == 1 and "%H:%M" or plot.market and "!%d.%m" or "%d.%m"
    for i,label in ipairs(plot.xlabels) do
        local fraction = (i-1)/2
        label:SetPoint(i == 1 and "TOPLEFT" or i == 3 and "TOPRIGHT" or "TOP", plot, "BOTTOMLEFT", w*fraction, -8)
        local stamp = math.floor(plot.start + plot.span*fraction)
        if i == 3 and plot.market and plot.days ~= 1 then stamp = stamp-1 end
        label:SetTextColor(.75,.77,.79)
        label:SetText(date(format, stamp))
        label:Show()
    end
    local function Y(value) return (value-base)/plot.range*h end
    if series[1].median and #plot.samples>1 then
        for i=1,20 do
            local guide=plot.guides[i] or plot:CreateTexture(nil,"BACKGROUND",nil,2)
            plot.guides[i]=guide
            guide:SetColorTexture(.93,.83,.62,.27)
            guide:SetSize(w/36,plot.pixel)
            guide:SetPoint("LEFT",plot,"BOTTOMLEFT",(i-1)*w/20,Y(series[1].median))
            guide:Show()
        end
    end

    local k,i,px,py=1,1
    local function Batch()
        if request~=plot.request or not plot:IsVisible() then return end
        local deadline=debugprofilestop()+1.1
        while k<=#series do
            local s=series[k]
            if not plot.markers[k] then
                local marker=plot.canvas:CreateTexture(nil,"OVERLAY",nil,2)
                marker:SetSize(5,5)
                marker:SetColorTexture(unpack(s.color))
                marker:Hide()
                plot.markers[k]=marker
            end
            if i==1 and s.edge then
                px,py=0,Y(s.edge[s.key])
                if #s.indices==0 then Stroke(plot,s,0,py,w,py,.4) end
            end
            while i<=#s.indices do
                local j=s.indices[i]
                local p=plot.samples[j]
                local x,y=(p.at-plot.start)/plot.span*w,Y(p[s.key])
                if px then
                    local prev=s.indices[i-1]
                    local uncertain=(prev or 0)<s.breaks[j]
                    Stroke(plot,s,px,py,x,y,uncertain and .48 or 1,prev and (i>2 or s.edge))
                    if k==1 and not uncertain then Fill(plot,s,px,py,x,y) end
                elseif #s.indices==1 then
                    -- A lone observation has no time span.
                    Stroke(plot,s,x,y-4,x,y+4,1)
                end
                px,py=x,y
                i=i+1
                if i%16==0 and debugprofilestop()>=deadline then C_Timer.After(0,Batch);return end
            end
            k,i,px,py=k+1,1,nil,nil
        end
        plot.series=series
        if plot:IsMouseMotionFocus() then StartHover(plot) end
    end
    Batch()
end

-- Keep first, low, high and last per time column independently for each
-- balance. Indices always refer to the full shared hover timeline.
local function Emit(s)
    local a,b,lo,hi=s.a,s.b,s.lo,s.hi
    if not a then return end
    local out=s.indices
    if hi<lo then lo,hi=hi,lo end
    out[#out+1]=a
    if lo>a and lo<b then out[#out+1]=lo end
    if hi~=lo and hi>a and hi<b then out[#out+1]=hi end
    if b>a then out[#out+1]=b end
    s.a=nil
end

-- Reduce drawing only. The samples array retains every original row
-- with at least one valid metric for the shared hover cursor.
local function Draw(plot,series,start,finish,history,market)
    if not plot:IsVisible() then return end
    HideHover(plot)
    plot.request=plot.request+1
    local request=plot.request
    plot.series=nil
    plot.start,plot.span=start,finish-start
    plot.market,plot.wealthMarket=not history,market
    plot.empty:Hide()
    if plot.summary then plot.scaleNote:SetText("");plot.summary:SetText("") end
    for i=1,plot.lineCount do plot.lines[i]:Hide() end
    plot.lineCount=0
    for _, line in ipairs(plot.guides) do line:Hide() end
    for i, label in ipairs(plot.ylabels) do label:Hide(); plot.grid[i]:Hide() end
    for _, label in ipairs(plot.xlabels) do label:Hide() end
    for days, button in pairs(plot.buttons) do button:SetEnabled(days ~= plot.days) end
    for i=1,plot.fillCount do plot.fills[i]:Hide() end
    plot.fillCount=0

    local points=history or series[1].points
    local samples=history and wipe(plot.samples or {}) or points
    plot.samples=samples
    for _,s in ipairs(series) do
        s.indices,s.breaks=wipe(s.indices or {}),wipe(s.breaks or {})
        s.low,s.high,s.a,s.cut,s.edge=nil,nil,nil,0,points.edge
    end
    if not history then series[1].median=E.Median(points) end
    local columns=math.max(1,math.floor(plot:GetWidth()/3))
    local i=LowerBound(points,start,1,#points)
    local before,column=i-1
    local last=LowerBound(points,finish+1,i,#points)-1
    local function Prepare()
        if request~=plot.request or not plot:IsVisible() then return end
        local deadline=debugprofilestop()+1.1
        -- Find each incoming balance independently, across session changes.
        while before>0 do
            local p=points[before]
            local complete=true
            for _,s in ipairs(series) do
                if not s.edge then
                    if Balance(p,s.key,market) then s.edge=p else s.cut=1;complete=false end
                end
            end
            before=complete and 0 or before-1
            if before>0 and before%64==0 and debugprofilestop()>=deadline then C_Timer.After(0,Prepare);return end
        end
        while i<=last do
            local p=points[i]
            local col=math.floor((p.at-start)*columns/plot.span)
            if col~=column then
                for _,s in ipairs(series) do Emit(s) end
                column=col
            end
            local n=history and #samples+1 or i
            for _,s in ipairs(series) do
                local v=Balance(p,s.key,market)
                -- Carry uncertainty through reduction, never disconnect.
                if not v or p.linked==false then s.cut=n end
                if v then
                    if history then samples[n]=p end
                    if plot.market then
                        local prev=points[i-1] or s.edge
                        if prev and p.at-prev.at>(plot.days==1 and 5400 or 172800) then s.cut=n end
                    end
                    s.breaks[n]=s.cut
                    s.low,s.high=math.min(s.low or v,v),math.max(s.high or v,v)
                    if not s.a then s.a,s.lo,s.hi=n,n,n end
                    if v<samples[s.lo][s.key] then s.lo=n end
                    if v>samples[s.hi][s.key] then s.hi=n end
                    s.b=n
                end
            end
            i=i+1
            if i%64==0 and debugprofilestop()>=deadline then C_Timer.After(0,Prepare);return end
        end
        for _,s in ipairs(series) do Emit(s) end
        Paint(plot,series,request)
    end
    Prepare()
end

function E.Chart(parent, days, onPeriod)
    local plot = CreateFrame("Frame", nil, parent)
    plot:SetPoint("TOPLEFT", 78, -134)
    plot:SetPoint("BOTTOMRIGHT", -20, 98)
    plot:SetFrameLevel(parent:GetFrameLevel()+2)
    local surface=plot:CreateTexture(nil,"BACKGROUND",nil,-1)
    surface:SetAllPoints()
    surface:SetColorTexture(unpack(E.modern.input))
    local canvas=CreateFrame("Frame",nil,plot)
    canvas:SetAllPoints()
    canvas:SetClipsChildren(true)
    plot.canvas=canvas
    plot.Draw, plot.days, plot.request = Draw, days, 0
    plot.lineCount=0
    plot.buttons, plot.lines, plot.markers = {}, {}, {}
    plot.guides = {}
    plot.fills,plot.fillCount={},0
    plot.grid, plot.ylabels, plot.xlabels = {}, {}, {}
    for i, period in ipairs(E.periods) do
        local button = E.Button(parent, E.PeriodLabel(period), -20-(#E.periods-i)*64, -94, 60, function()
            plot.days = period
            onPeriod(period)
        end, "TOPRIGHT",false,true)
        plot.buttons[period] = button
    end
    for i=1,3 do plot.xlabels[i] = plot:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall") end
    plot.empty = plot:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    plot.empty:SetPoint("CENTER")
    plot.empty:SetTextColor(unpack(E.colors.missing))
    plot.cross = plot.canvas:CreateTexture(nil, "OVERLAY")
    plot.cross:SetWidth(1)
    plot.cross:SetColorTexture(1,1,1,0.25)
    plot.cross:Hide()
    function plot:Style(modern)
        if modern then self.cross:SetColorTexture(E.modern.muted[1],E.modern.muted[2],E.modern.muted[3],.55)
        else self.cross:SetColorTexture(1,1,1,.25) end
    end
    plot:Style(NativeEconomyDB.appearance=="modern")
    plot:EnableMouse(true)
    plot:SetScript("OnEnter", StartHover)
    plot:SetScript("OnLeave", HideHover)
    plot:SetScript("OnHide", function(self)
        self.request = self.request+1
        if not self.series then self.start=nil end
        HideHover(self)
    end)
    return plot
end
