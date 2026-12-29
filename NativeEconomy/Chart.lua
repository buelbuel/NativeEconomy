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
    if plot.horizontal then plot.horizontal:Hide() end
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

-- A step holds the last recorded balance until the next observation.
-- Never carry it over a tracking break, missing value or reduced column.
local function Connected(samples, i)
    return i>1 and samples[i].linked and samples.rows[i]==samples.rows[i-1]+1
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
    local best,index = Nearest(plot.samples, stamp, plot.first, plot.last)
    if not plot.market then
        local right=best.at<stamp and index+1 or index
        if math.abs(best.at-stamp)*w/plot.span>7 and (right>plot.last or not Connected(plot.samples,right)) then
            plot.lastSample=nil
            plot.cross:Hide()
            plot.horizontal:Hide()
            plot.markers[1]:Hide()
            if GameTooltip:GetOwner()==plot then GameTooltip:Hide() end
            return
        end
        -- Use cursor height only to resolve events recorded in the same second.
        local samples=plot.samples
        if (samples[index-1] and samples[index-1].at==best.at) or (samples[index+1] and samples[index+1].at==best.at) then
            local key=plot.series[1].key
            local value=plot.low+(my/plot:GetEffectiveScale()-plot:GetBottom())/h*plot.range
            local i=LowerBound(samples,best.at,1,index)
            while samples[i] and samples[i].at==best.at do
                if math.abs(samples[i][key]-value)<math.abs(best[key]-value) then best=samples[i] end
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
            if not plot.market then
                plot.horizontal:SetPoint("LEFT",plot,"BOTTOMLEFT",0,sy)
                plot.horizontal:SetWidth(w)
                plot.horizontal:Show()
            end
            local r,g,b = unpack(series.color)
            GameTooltip:AddDoubleLine(series.label, E.Money(value), r,g,b, 1,1,1)
        else
            marker:Hide()
            if plot.market then GameTooltip:AddLine(best and "No listings" or "No sample", unpack(E.colors.missing)) end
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
        if plot.series[1].key~="gold" then Detail("Gold",best.gold) end
        Detail("Inventory",best.bag)
        Detail("Bank",best.bank)
        Detail("Auctions and mailed items",best.ah)
        if best.pending~=0 then Detail("Pending gold",best.pending) end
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

local function Summary(plot,s,low,high)
    local samples=plot.samples
    local change,percent="—",""
    if #samples>1 then
        local first=samples[1][s.key]
        local delta=samples[#samples][s.key]-first
        local color=delta>0 and "|cff83c99a" or delta<0 and "|cffe18b84" or "|cffbec2c8"
        local sign=delta>0 and "+" or delta<0 and "-" or ""
        if first>0 then
            local pct=100*math.abs(delta)/first
            local amount=pct>0 and pct<0.01 and "<0.01" or sign..string.format("%.2f",pct)
            percent="  ("..amount.."%)"
        end
        change=color..sign..E.Money(math.abs(delta),true)..percent.."|r"
    end
    plot.summary:SetText("High  "..E.Money(high,true).."      Low  "..E.Money(low,true).."      Change  "..change)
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

local function PaintSteps(plot,series,w,h,request)
    local s=series[1]
    local samples,indices=plot.samples,plot.indices
    local r,g,b=unpack(s.color)
    if not plot.horizontal then
        plot.horizontal=plot.canvas:CreateTexture(nil,"OVERLAY")
        plot.horizontal:SetHeight(1)
        plot.horizontal:SetColorTexture(1,1,1,.22)
        plot.horizontal:Hide()
    end
    local marker=plot.markers[1]
    if not marker then
        marker=plot.canvas:CreateTexture(nil,"OVERLAY",nil,2)
        marker:SetSize(7,7)
        marker:Hide()
        plot.markers[1]=marker
    end
    marker:SetColorTexture(r,g,b,1)
    local bottom,top=CreateColor(r,g,b,.008),CreateColor(r,g,b,.18)
    local function Stroke(x,y,x2,y2)
        local n=plot.lineCount+1
        local line=plot.lines[n]
        if not line then
            line=plot.canvas:CreateLine(nil,"ARTWORK")
            line:SetThickness(2)
            plot.lines[n]=line
        end
        line:SetColorTexture(r,g,b,1)
        line:SetStartPoint("BOTTOMLEFT",plot,x,y)
        line:SetEndPoint("BOTTOMLEFT",plot,x2,y2)
        line:Show()
        plot.lineCount=n
    end
    local function Fill(x,y,width)
        if width<1 or y<=0 then return end
        local n=plot.fillCount+1
        local fill=plot.fills[n]
        if not fill then
            fill=plot.canvas:CreateTexture(nil,"BACKGROUND")
            fill:SetColorTexture(1,1,1,1)
            plot.fills[n]=fill
        end
        fill:SetGradient("VERTICAL",bottom,top)
        fill:SetPoint("BOTTOMLEFT",plot,x,0)
        fill:SetSize(width,y)
        fill:Show()
        plot.fillCount=n
    end
    local i,px,py=1
    local function Batch()
        if request~=plot.request or not plot:IsVisible() then return end
        local deadline=debugprofilestop()+1.1
        while i<=#indices do
            local j=indices[i]
            local p=samples[j]
            local x=(p.at-plot.start)/plot.span*w
            local y=(p[s.key]-plot.low)/plot.range*h
            if plot.holds[j] or (indices[i-1]==j-1 and Connected(samples,j)) then
                if x>px then
                    Stroke(px,py,x,py)
                    Fill(px,py,x-px)
                end
                if y~=py then Stroke(x,py,x,y) end
            elseif not plot.holds[indices[i+1]] and (indices[i+1]~=j+1 or not Connected(samples,j+1)) then
                -- A lone observation has no duration. Give it a short
                -- unfilled stroke, including at the edges of the viewport.
                Stroke(math.max(0,x-3),y,math.min(w,x+3),y)
            end
            px,py=x,y
            i=i+1
            if i%16==0 and debugprofilestop()>=deadline then C_Timer.After(0,Batch);return end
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
    for i=1,plot.dotCount do plot.dots[i]:Hide() end
    for i=1,plot.lineCount do plot.lines[i]:Hide() end
    plot.dotCount, plot.lineCount = 0, 0
    for _, line in ipairs(plot.guides) do line:Hide() end
    for i, label in ipairs(plot.ylabels) do label:Hide(); plot.grid[i]:Hide() end
    for _, label in ipairs(plot.xlabels) do label:Hide() end
    for days, button in pairs(plot.buttons) do button:SetEnabled(days ~= plot.days) end
    local low, high
    if not market then
        low,high=series[1].low,series[1].high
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
        plot.empty:SetText(plot.market and "No listings recorded in this period." or "No "..series[1].label.." observations in this period.")
        return
    end

    local base, tick, steps = (market and Axis or WealthAxis)(low, high)
    if not market then
        Summary(plot,series[1],low,high)
        local count=#plot.samples
        local note=count==1 and "1 observation" or count.." observations"
        plot.scaleNote:SetText(base>0 and note.."  ·  Truncated scale" or note)
    end
    plot.start, plot.span, plot.low, plot.range = start, finish-start, base, steps*tick
    local margin = 58
    for i=1,steps+1 do
        local label = plot.ylabels[i]
        if not label then
            label = plot:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            plot.ylabels[i] = label
            local line = plot:CreateTexture(nil, "BACKGROUND")
            line:SetColorTexture(0.68,0.69,0.7,0.13)
            line:SetHeight(1)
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
        line:SetWidth(w)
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
        label:SetText(date(format, stamp))
        label:Show()
    end
    if not market then return PaintSteps(plot,series,w,h,request) end
    -- Keep median guides one physical pixel high at any UI scale.
    local pixel = PixelUtil.GetPixelToUIUnitFactor()/plot:GetEffectiveScale()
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
            line:SetColorTexture(r,g,b,0.62)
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
    local i, index, dots, lines = 1, 1, 0, 0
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
                    dots = dots+1
                    local dot = plot.dots[dots]
                    if not dot then
                        dot = plot.canvas:CreateTexture(nil, "OVERLAY")
                        plot.dots[dots] = dot
                        dot:SetSize(3,3)
                    end
                    dot:SetColorTexture(r,g,b,1)
                    dot:SetPoint("CENTER", plot, "BOTTOMLEFT", x, y)
                    dot:Show()
                    if prev then
                        lines = lines+1
                        local line = plot.lines[lines]
                        if not line then
                            line = plot.canvas:CreateLine(nil, "ARTWORK")
                            plot.lines[lines] = line
                            line:SetThickness(1)
                        end
                        local gap = missing or p.at-prev > (plot.days == 1 and 5400 or 86400)
                        line:SetColorTexture(r,g,b,gap and 0.45 or 0.95)
                        line:SetStartPoint("BOTTOMLEFT", plot, px, py)
                        line:SetEndPoint("BOTTOMLEFT", plot, x, y)
                        line:Show()
                    end
                    prev, px, py, missing = p.at, x, y, false
                else
                    missing = true
                end
                index = index+1
                if index%16 == 0 and debugprofilestop() >= deadline then
                    plot.dotCount, plot.lineCount = dots, lines
                    C_Timer.After(0, DrawPoints)
                    return
                end
            end
            i, index, prev, missing = i+1, 1, nil, nil
        end
        plot.dotCount, plot.lineCount = dots, lines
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

-- Keep original references for binary-search hover. Only reduce the line
-- geometry, retaining first, minimum, maximum and last in each time column.
local function DrawWealth(plot,series,start,finish,history,market)
    if not plot:IsVisible() then return end
    local request=BeginDraw(plot)
    local s=series[1]
    local samples=plot.samples or {}
    local rows=wipe(samples.rows or {})
    wipe(samples)
    samples.rows=rows
    plot.samples,plot.wealthMarket=samples,market
    plot.indices=wipe(plot.indices or {})
    local indices=plot.indices
    local columns=math.max(1,math.floor(plot:GetWidth()/4))
    local i=LowerBound(history,start,1,#history)
    local last=LowerBound(history,finish+1,i,#history)-1
    local low,high
    local column,a,lo,hi,flat
    local holds=wipe(plot.holds or {})
    plot.holds=holds
    local function Emit(b)
        if not a then return end
        if hi<lo then lo,hi=hi,lo end
        indices[#indices+1]=a
        if lo>a and lo<b then indices[#indices+1]=lo end
        if hi~=lo and hi>a and hi<b then indices[#indices+1]=hi end
        if b>a then
            -- A whole column of identical linked balances has no hidden
            -- transitions. Keep its fill continuous even at 90 days.
            if flat then holds[b]=true end
            indices[#indices+1]=b
        end
    end
    local function Prepare()
        if request~=plot.request or not plot:IsVisible() then return end
        local deadline=debugprofilestop()+1.1
        while i<=last do
            local p=history[i]
            local v=p[s.key]
            if E.Number(v) and (s.key=="gold" or p.market==market) then
                low,high=math.min(low or v,v),math.max(high or v,v)
                local n=#samples+1
                local col=math.floor((p.at-start)*columns/(finish-start))
                if col~=column then
                    Emit(n-1)
                    column,a,lo,hi=col,n,n,n
                    flat=true
                elseif not p.linked or rows[n-1]~=i-1 or v~=samples[a][s.key] then
                    flat=false
                end
                samples[n],rows[n]=p,i
                if v<samples[lo][s.key] then lo=n end
                if v>samples[hi][s.key] then hi=n end
            end
            i=i+1
            if i%64==0 and debugprofilestop()>=deadline then C_Timer.After(0,Prepare);return end
        end
        Emit(#samples)
        plot.first,plot.last=1,#samples
        s.points,s.low,s.high=samples,low,high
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
    plot.dotCount, plot.lineCount = 0, 0
    plot.buttons, plot.lines, plot.dots, plot.markers = {}, {}, {}, {}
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
