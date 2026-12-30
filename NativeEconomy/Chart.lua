local _, ns = ...
local GameTooltip=ns.economy.Tooltip()
local E = ns.economy

E.periods = {1, 7, 30, 90}
function E.PeriodLabel(days)
    return days == 1 and "24h" or days.."d"
end

local function HideHover(plot)
    plot:SetScript("OnUpdate", nil)
    plot.lastSample, plot.mouseX = nil, nil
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

local function Statistics(s, values)
    local n = #values
    if n == 0 then s.median = nil; return end
    local mid = math.floor(n/2)+1
    local lo, hi = 1, n
    while lo < hi do
        local pivot = values[math.floor((lo+hi)/2)]
        local i,j = lo,hi
        repeat
            while values[i] < pivot do i=i+1 end
            while values[j] > pivot do j=j-1 end
            if i<=j then
                values[i],values[j] = values[j],values[i]
                i,j = i+1,j-1
            end
        until i>j
        if mid<=j then hi=j elseif mid>=i then lo=i else break end
    end
    s.median = values[mid]
    if n%2==0 then
        local lower = values[1]
        for i=2,mid-1 do if values[i]>lower then lower=values[i] end end
        s.median = (lower+s.median)/2
    end
end

local function ScaleTip(plot)
    if plot.low>0 then
        GameTooltip:AddLine("Scale starts at "..E.Money(plot.low,true),.68,.7,.72)
    end
end

local function Hover(plot, elapsed)
    plot.elapsed = plot.elapsed + elapsed
    if plot.elapsed < 1/30 then return end
    plot.elapsed = 0
    local left, w, h = plot:GetLeft(), plot:GetWidth(), plot:GetHeight()
    if not left or w <= 0 or h <= 0 then return end
    local mx,my=GetCursorPosition()
    local x=mx/plot:GetEffectiveScale()-left
    if x==plot.mouseX and (plot.market or my==plot.mouseY) and GameTooltip:GetOwner()==plot then return end
    plot.mouseX,plot.mouseY=x,my
    local stamp = plot.start + x/w * plot.span
    local best,index
    if plot.last>0 then best,index=Nearest(plot.samples,stamp,plot.first,plot.last) end
    if not plot.market then
        local samples=plot.samples
        if not best or ((stamp<samples[1].at or stamp>samples[plot.last].at) and math.abs(best.at-stamp)*w/plot.span>7) then
            local side=not best or stamp<samples[1].at
            if plot.lastSample==false and plot.beforeSamples==side and GameTooltip:GetOwner()==plot then return end
            plot.beforeSamples=side
            plot.lastSample=nil
            plot.cross:Hide()
            for _,marker in ipairs(plot.markers) do marker:Hide() end
            for _,s in ipairs(plot.series) do
                if s.boundary and (#s.indices==0 or stamp<samples[s.indices[1]].at) then
                    if plot.lastSample==nil then
                        plot.lastSample=false
                        GameTooltip:SetOwner(plot,"ANCHOR_CURSOR")
                        GameTooltip:SetText("Last known before this period")
                    end
                    local r,g,b=unpack(s.color)
                    GameTooltip:AddDoubleLine(s.label,E.Money(s.edge[s.key]),r,g,b,1,1,1)
                    GameTooltip:AddLine(date("%d.%m.%Y %H:%M:%S",s.edge.at))
                    if s.key=="net" and s.edge.partial then
                        GameTooltip:AddLine(s.edge.reason or "Incomplete valuation",.75,.75,.75,true)
                    end
                end
            end
            if plot.lastSample==false then
                ScaleTip(plot)
                GameTooltip:Show()
            elseif GameTooltip:GetOwner()==plot then GameTooltip:Hide() end
            return
        end
        local right=best.at<stamp and index+1 or index
        if right>1 and plot.stops[right]==right and math.abs(best.at-stamp)*w/plot.span>7 then
            plot.lastSample=nil
            plot.cross:Hide()
            for _,marker in ipairs(plot.markers) do marker:Hide() end
            if GameTooltip:GetOwner()==plot then GameTooltip:Hide() end
            return
        end
        -- Use cursor height only to resolve events recorded in the same second.
        if (samples[index-1] and samples[index-1].at==best.at) or (samples[index+1] and samples[index+1].at==best.at) then
            local distance=math.huge
            local value=plot.low+(my/plot:GetEffectiveScale()-plot:GetBottom())/h*plot.range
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
        end
    end
    -- Never snap across an unobserved hour or UTC day.
    if plot.market and math.abs(best.at-stamp) > (plot.days == 1 and 1800 or 43200) then best = nil end
    local interval = math.floor(stamp / (plot.days == 1 and 60 or 86400))
    if best == plot.lastSample and (best or interval == plot.interval) and GameTooltip:GetOwner() == plot then return end
    plot.interval = interval
    plot.lastSample = best
    local sx = best and (best.at - plot.start) / plot.span * w or x
    plot.cross:ClearAllPoints()
    plot.cross:SetPoint("BOTTOM", plot, "BOTTOMLEFT", sx, 0)
    plot.cross:SetHeight(h)
    plot.cross:Show()
    GameTooltip:SetOwner(plot, "ANCHOR_CURSOR")
    local format = best and best.daily and "!%d.%m.%Y (UTC day)" or "%d.%m.%Y %H:%M:%S"
    GameTooltip:SetText(date(format, best and best.at or math.floor(stamp)))
    if best and best.source then GameTooltip:AddLine(best.source) end
    for i, series in ipairs(plot.series) do
        local marker = plot.markers[i]
        local value = best and best[series.key]
        if E.Number(value) and (series.key ~= "net" or best.market == plot.wealthMarket) then
            local sy = (value - plot.low) / plot.range * h
            marker:ClearAllPoints()
            marker:SetPoint("CENTER", plot, "BOTTOMLEFT", sx, sy)
            marker:Show()
            local r,g,b = unpack(series.color)
            GameTooltip:AddDoubleLine(series.label, E.Money(value), r,g,b, 1,1,1)
        else
            marker:Hide()
            if plot.market then
                GameTooltip:AddLine(best and "No listings" or "No sample", unpack(E.colors.missing))
            else
                GameTooltip:AddDoubleLine(series.label,"Unavailable",.78,.8,.82,unpack(E.colors.missing))
            end
        end
    end
    for _,s in ipairs(plot.series) do
        if s.median then
            GameTooltip:AddDoubleLine(s.label.." median",E.Money(s.median,true),1,1,1,unpack(s.color))
        end
    end
    if best and not plot.market then
        local function Detail(label,v)
            if E.Number(v) then GameTooltip:AddDoubleLine(label,E.Money(v),.78,.8,.82,1,1,1) end
        end
        Detail("Inventory",best.bag)
        Detail("Bank",best.bank)
        Detail("Auctions and mailed items",best.ah)
        if best.pending~=0 then Detail("Pending gold",best.pending) end
        for _,s in ipairs(plot.series) do
            if s.boundary and #s.indices==0 then
                GameTooltip:AddDoubleLine("Last known "..s.label.." · "..date("%d.%m %H:%M",s.edge.at),E.Money(s.edge[s.key]))
            end
        end
        ScaleTip(plot)
    end
    if best and best.partial and not plot.market then
        local reason = best.reason
        GameTooltip:AddLine(type(reason) == "string" and reason ~= "" and reason or "Historical estimate: reason not recorded.", 0.75,0.75,0.75,true)
    end
    GameTooltip:Show()
end

local function StartHover(plot)
    if not plot.series then return end
    plot.elapsed = 1
    plot:SetScript("OnUpdate", Hover)
    Hover(plot, 0)
end

-- Round the grid interval to a whole number of copper, keeping the scale
-- readable even for a single point or a series with very little variation.
local function Axis(low, high)
    local step = math.max(1, (high-low)/4)
    local power = 10 ^ math.floor(math.log(step)/math.log(10))
    local ratio = step / power
    local tick = (ratio <= 1 and 1 or ratio <= 2 and 2 or ratio <= 5 and 5 or 10) * power
    local base = math.max(0, math.floor(low/tick) * tick)
    if high == low then base = math.max(0, base - 2*tick) end
    return base, tick, math.max(3, math.ceil((high-base)/tick))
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

local function WealthAxis(low,high)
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

-- Keep line endpoints on the recorded coordinates, including subpixel
-- changes. Both charts share the same pool and physical minimum weight.
local function Stroke(plot,color,x,y,x2,y2,alpha,width)
    if x==x2 and y==y2 then return end
    local n=plot.lineCount+1
    local line=plot.lines[n]
    if not line then
        line=plot.canvas:CreateLine(nil,"ARTWORK")
        Unsnapped(line)
        plot.lines[n]=line
    end
    line:SetThickness(math.max(width,1.65*plot.pixel))
    line:SetColorTexture(color[1],color[2],color[3],alpha)
    line:SetStartPoint("BOTTOMLEFT",plot,x,y)
    line:SetEndPoint("BOTTOMLEFT",plot,x2,y2)
    line:Show()
    plot.lineCount=n
end

local function PaintWealth(plot,series,w,h,request)
    local samples=plot.samples
    local r,g,b=unpack(series[1].color)
    local bottom,top=CreateColor(r,g,b,.018),CreateColor(r,g,b,.115)
    local pixel=plot.pixel
    local origin=plot:GetLeft() or 0
    local function Edge(x)
        return math.floor((origin+x)/pixel+.5)*pixel-origin
    end
    local function Fill(x,y,x2,y2)
        -- Align adjacent fill edges to the same physical pixel. A dense
        -- column may have no fill width, but its line still keeps the peak.
        x,x2=Edge(x),Edge(x2)
        local height=math.max(y,y2)
        if x2<=x or height<=0 then return end
        local n=plot.fillCount+1
        local fill=plot.fills[n]
        if not fill then
            fill=plot.canvas:CreateTexture(nil,"BACKGROUND")
            fill:SetColorTexture(1,1,1,1)
            fill:SetGradient("VERTICAL",bottom,top)
            Unsnapped(fill)
            plot.fills[n]=fill
        end
        fill:SetPoint("BOTTOMLEFT",plot,x,0)
        fill:SetPoint("BOTTOMRIGHT",plot,"BOTTOMLEFT",x2,0)
        fill:SetHeight(height)
        fill:SetVertexOffset(UPPER_LEFT_VERTEX,0,y-height)
        fill:SetVertexOffset(UPPER_RIGHT_VERTEX,0,y2-height)
        fill:Show()
        plot.fillCount=n
    end
    local k,i,px,py=1,1
    local function Batch()
        if request~=plot.request or not plot:IsVisible() then return end
        local deadline=debugprofilestop()+1.1
        while k<=#series do
            local s=series[k]
            r,g,b=unpack(s.color)
            local width=s.key=="gold" and 1.8 or 2.1
            if not plot.markers[k] then
                local marker=plot.canvas:CreateTexture(nil,"OVERLAY",nil,2)
                local size=s.key=="gold" and 5 or 8
                marker:SetSize(size,size)
                marker:SetColorTexture(r,g,b,1)
                marker:Hide()
                plot.markers[k]=marker
            end
            if i==1 and s.boundary then
                px,py=0,(s.boundary-plot.low)/plot.range*h
                if #s.indices==0 then Stroke(plot,s.color,0,py,w,py,.34,1.5) end
            end
            while i<=#s.indices do
                local j=s.indices[i]
                local p=samples[j]
                local x=(p.at-plot.start)/plot.span*w
                local y=(p[s.key]-plot.low)/plot.range*h
                local prev,nextIndex=s.indices[i-1],s.indices[i+1]
                local connected=(prev or s.boundary) and (prev or 0)>=plot.stops[j]
                if connected then
                    if (prev or 0)<s.breaks[j] then
                        Stroke(plot,s.color,px,py,x,y,.28,1.5)
                    elseif s.key=="gold" then
                        Stroke(plot,s.color,px,py,x,py,1,width)
                        Stroke(plot,s.color,x,py,x,y,1,width)
                    else
                        -- Avoid giving long spans between sparse legacy
                        -- readings the same emphasis as nearby observations.
                        local sparse=p.linked==nil and x-px>w*.2
                        Stroke(plot,s.color,px,py,x,y,sparse and .72 or 1,width)
                        Fill(px,py,x,y)
                    end
                elseif not nextIndex or plot.stops[nextIndex]>j then
                    Stroke(plot,s.color,math.max(0,x-3),y,math.min(w,x+3),y,1,width)
                end
                px,py=x,y
                i=i+1
                if i%16==0 and debugprofilestop()>=deadline then C_Timer.After(0,Batch);return end
            end
            k,i=k+1,1
        end
        plot.series=series
        if plot:IsMouseMotionFocus() then StartHover(plot) end
    end
    Batch()
end

local function Paint(plot, series, start, finish, market, request)
    if not market then
        for i=1,plot.fillCount do plot.fills[i]:Hide() end
        plot.fillCount=0
        plot.scaleNote:SetText("")
        plot.summary:SetText("")
    end
    for i=1,plot.lineCount do plot.lines[i]:Hide() end
    plot.lineCount=0
    for _, line in ipairs(plot.guides) do line:Hide() end
    for i, label in ipairs(plot.ylabels) do label:Hide(); plot.grid[i]:Hide() end
    for _, label in ipairs(plot.xlabels) do label:Hide() end
    for days, button in pairs(plot.buttons) do button:SetEnabled(days ~= plot.days) end
    local low, high
    if not market then
        for _,s in ipairs(series) do
            -- Clip the incoming segment only for drawing and axis bounds.
            -- A previous balance alone is a faint reference, never a sample.
            local first=plot.samples[s.indices[1]]
            if s.edge and (not first or first.at>start) then
                local value=s.edge[s.key]
                if first and s.key=="net" then
                    value=value+(first.net-value)*(start-s.edge.at)/(first.at-s.edge.at)
                end
                s.boundary=value
                low,high=math.min(low or value,value),math.max(high or value,value)
                if not first then plot.scaleNote:SetText("Last known "..s.label) end
            end
            if s.low then
                low,high=math.min(low or s.low,s.low),math.max(high or s.high,s.high)
            end
        end
    else
        for _,p in ipairs(series[1].points) do
            local value = p.price
            if value then
                low = low and math.min(low, value) or value
                high = high and math.max(high, value) or value
            end
        end
    end
    -- Clip in time before scaling. The intersection belongs only to the
    -- renderer, never to the observations, sampling or hover arrays.
    if market then
        local s=series[1]
        local edge,first=s.points.edge,s.points[1]
        s.boundary=nil
        if edge and first and edge.at<start and first.at>start then
            local fraction=(start-edge.at)/(first.at-edge.at)
            s.boundary=edge[s.key]+(first[s.key]-edge[s.key])*fraction
            low,high=math.min(low,s.boundary),math.max(high,s.boundary)
        end
    end
    plot.market = market
    plot.empty:SetShown(not low)
    if not low then
        plot.empty:SetText(plot.market and "No listings recorded in this period." or "No wealth observations in this period.")
        return
    end

    local base, tick, steps = (market and Axis or WealthAxis)(low, high)
    if not market then
        Summary(plot,series[1])
        if #plot.samples==0 and series[1].edge and series[2].edge then plot.scaleNote:SetText("Last known balances") end
    end
    plot.start, plot.span, plot.low, plot.range = start, finish-start, base, steps*tick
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
        local stamp = math.floor(start + plot.span*fraction)
        if i == 3 and plot.market and plot.days ~= 1 then stamp = stamp-1 end
        label:SetTextColor(.75,.77,.79)
        label:SetText(date(format, stamp))
        label:Show()
    end
    if not market then return PaintWealth(plot,series,w,h,request) end
    -- Keep median guides one physical pixel high at any UI scale.
    local pixel = plot.pixel
    local used = 0
    local function Guide(value, color)
        local parts=20
        local y = (value-base)/plot.range*h
        -- Mix the series color with neutral gray so observations stand out.
        local r,g,b = unpack(color)
        r,g,b = 0.4+0.45*r, 0.4+0.45*g, 0.4+0.45*b
        for n=1,parts do
            used = used+1
            local line = plot.guides[used]
            if not line then
                line = plot:CreateTexture(nil, "BACKGROUND", nil, 2)
                plot.guides[used] = line
            end
            line:SetColorTexture(r,g,b,0.3)
            line:SetSize(w/parts*0.55, pixel)
            line:SetPoint("LEFT", plot, "BOTTOMLEFT", (n-1)*w/parts, y)
            line:Show()
        end
    end
    for _,s in ipairs(series) do
        if s.median then
            Guide(s.median,s.color)
        end
    end
    local i, index = 1, 1
    local prev, px, py, missing
    local function DrawPoints()
        if request ~= plot.request or not plot:IsVisible() then return end
        local deadline = debugprofilestop()+1.1
        while i <= #series do
            local s = series[i]
            local r,g,b = unpack(s.color)
            if not plot.markers[i] then
                local marker = plot.canvas:CreateTexture(nil, "OVERLAY", nil, 2)
                marker:SetSize(5,5)
                marker:SetColorTexture(r,g,b,1)
                marker:Hide()
                plot.markers[i] = marker
            end
            if index==1 and s.boundary then
                prev,px,py=s.points.edge.at,0,(s.boundary-base)/plot.range*h
                missing=false
            end
            while index <= #s.points do
                local p = s.points[index]
                local value = p[s.key]
                if value then
                    local x = (p.at - start) / plot.span * w
                    local y = (value - base) / plot.range * h
                    if prev then
                        local gap=missing or p.at-prev>(plot.days==1 and 5400 or 86400)
                        Stroke(plot,s.color,px,py,x,y,gap and .32 or .97,gap and 1.5 or 1.9)
                    elseif #s.points==1 then
                        Stroke(plot,s.color,math.max(0,x-3),y,math.min(w,x+3),y,1,2)
                    end
                    prev, px, py, missing = p.at, x, y, false
                else
                    missing = true
                end
                index = index+1
                if index%16 == 0 and debugprofilestop() >= deadline then
                    C_Timer.After(0, DrawPoints)
                    return
                end
            end
            i, index, prev, missing = i+1, 1, nil, nil
        end
        plot.series = series
        if plot:IsMouseMotionFocus() then StartHover(plot) end
    end
    DrawPoints()
end

local function BeginDraw(plot)
    HideHover(plot)
    plot.series=nil
    plot.request=plot.request+1
    return plot.request
end

local function Draw(plot,series,start,finish)
    if not plot:IsVisible() then return end
    local request=BeginDraw(plot)
    local s=series[1]
    plot.samples=s.points
    plot.first,plot.last=1,#s.points
    if not s.points.median then
        local values={}
        for _,p in ipairs(s.points) do
            if p.price then values[#values+1]=p.price end
        end
        Statistics(s,values)
        s.points.median=s.median
    end
    s.median=s.points.median
    Paint(plot,series,start,finish,true,request)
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

local function DrawWealth(plot,series,start,finish,history,market)
    if not plot:IsVisible() then return end
    local request=BeginDraw(plot)
    local samples=wipe(plot.samples or {})
    plot.samples,plot.wealthMarket=samples,market
    plot.stops=wipe(plot.stops or {})
    local lastStop=0
    for _,s in ipairs(series) do
        s.indices,s.breaks=wipe(s.indices or {}),wipe(s.breaks or {})
        s.low,s.high,s.a,s.cut=nil,nil,nil,0
        s.edge,s.boundary=nil,nil
    end
    local columns=math.max(1,math.floor(plot:GetWidth()/4))
    local i=LowerBound(history,start,1,#history)
    local last=LowerBound(history,finish+1,i,#history)-1
    local before=i-1
    local column
    local function Prepare()
        if request~=plot.request or not plot:IsVisible() then return end
        local deadline=debugprofilestop()+1.1
        -- Search each metric independently. A false link belongs to the
        -- interval immediately preceding its row, not the following one.
        while before>0 do
            local p=history[before]
            for _,s in ipairs(series) do
                if not s.edge then
                    if Balance(p,s.key,market) then s.edge=p else s.cut=1 end
                end
            end
            if p.linked==false or (series[1].edge and series[2].edge) then before=0;break end
            before=before-1
            if before%64==0 and debugprofilestop()>=deadline then C_Timer.After(0,Prepare);return end
        end
        while i<=last do
            local p=history[i]
            local col=math.floor((p.at-start)*columns/(finish-start))
            if col~=column then
                for _,s in ipairs(series) do Emit(s) end
                column=col
            end
            local n=#samples+1
            if p.linked==false then lastStop=n end
            for _,s in ipairs(series) do
                local v=Balance(p,s.key,market)
                -- nil linkage is legacy history. Carry the last real break
                -- through reduction even if the interrupted row is skipped.
                if p.linked==false and not s.low then s.edge=nil end
                if not v then s.cut=n end
                if v then
                    samples[n]=p
                    plot.stops[n]=lastStop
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
        plot.first,plot.last=1,#samples
        Paint(plot,series,start,finish,false,request)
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
    plot.DrawWealth=DrawWealth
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
        surface:SetShown(modern)
        if modern then self.cross:SetColorTexture(E.modern.muted[1],E.modern.muted[2],E.modern.muted[3],.55)
        else self.cross:SetColorTexture(1,1,1,.25) end
    end
    plot:Style(NativeEconomyDB.appearance=="modern")
    plot:EnableMouse(true)
    plot:SetScript("OnEnter", StartHover)
    plot:SetScript("OnLeave", HideHover)
    plot:SetScript("OnHide", function(self)
        self.request = self.request+1
        if not self.series and not self.summary then self.samples = nil end
        HideHover(self)
    end)
    return plot
end
