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
    return points[i]
end

-- Keep actual first, low, high and last observations in chronological
-- order per time column. No synthetic observations or per-column tables.
local function Sample(points, first, last, s, market, start, step, values, deadline)
    local key, out = s.key, s.points
    local i = first
    while i <= last do
        local edge = start + (math.floor((points[i].at-start)/step)+1)*step
        local a, low, high, b
        repeat
            local p = points[i]
            local v = p[key]
            if v and (key == "gold" or p.market == market) then
                values[#values+1] = v
                a, b = a or p, p
                if not low or v < low[key] then low = p end
                if not high or v > high[key] then high = p end
            end
            i = i+1
        until i > last or points[i].at >= edge
        if a then
            if high.at < low.at then low, high = high, low end
            out[#out+1] = a
            if low ~= a and low ~= b then out[#out+1] = low end
            if high ~= low and high ~= a and high ~= b then out[#out+1] = high end
            if b ~= a then out[#out+1] = b end
        end
        -- Yield only between complete columns so extrema are never split.
        if i <= last and debugprofilestop() >= deadline then return i end
    end
end

-- Select the middle value without sorting a full 90 days of wealth.
-- Only this draw's scratch array is partitioned. History stays chronological.
local function Statistics(s, values, deadline, lo, hi)
    local n = #values
    if n == 0 then s.median = nil; return end
    local mid = math.floor(n/2)+1
    lo, hi = lo or 1, hi or n
    while lo < hi do
        if deadline and debugprofilestop()>=deadline then return lo,hi end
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
    local x = GetCursorPosition() / plot:GetEffectiveScale() - left
    if x == plot.mouseX and GameTooltip:GetOwner() == plot then return end
    plot.mouseX = x
    local stamp = plot.start + x/w * plot.span
    local best = Nearest(plot.samples, stamp, plot.first, plot.last)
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
            if plot.market then GameTooltip:AddLine(best and "No listings" or "No sample", unpack(E.colors.missing)) end
        end
    end
    for _,s in ipairs(plot.series) do
        if s.median then
            GameTooltip:AddDoubleLine(s.label.." median",E.Money(s.median,true),1,1,1,unpack(s.color))
        end
    end
    if best and best.partial and best.net and best.market == plot.wealthMarket then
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

local function Paint(plot, series, start, finish, wealthStep, request)
    for i=1,plot.dotCount do plot.dots[i]:Hide() end
    for i=1,plot.lineCount do plot.lines[i]:Hide() end
    plot.dotCount, plot.lineCount = 0, 0
    for _, line in ipairs(plot.guides) do line:Hide() end
    for i, label in ipairs(plot.ylabels) do label:Hide(); plot.grid[i]:Hide() end
    for _, label in ipairs(plot.xlabels) do label:Hide() end
    for days, button in pairs(plot.buttons) do button:SetEnabled(days ~= plot.days) end
    local low, high
    for _, s in ipairs(series) do
        for _, p in ipairs(s.points) do
            local value = p[s.key]
            if value then
                low = low and math.min(low, value) or value
                high = high and math.max(high, value) or value
            end
        end
    end
    -- Clip in time before scaling. The intersection belongs only to the
    -- renderer, never to the observations, sampling or hover arrays.
    for _,s in ipairs(series) do
        local edge,first=s.points.edge,s.points[1]
        s.boundary=nil
        if edge and first and edge.at<start and first.at>start then
            local fraction=(start-edge.at)/(first.at-edge.at)
            s.boundary=edge[s.key]+(first[s.key]-edge[s.key])*fraction
            low,high=math.min(low,s.boundary),math.max(high,s.boundary)
        end
    end
    plot.market = not wealthStep
    plot.empty:SetShown(not low)
    if not low then
        plot.empty:SetText(plot.market and "No listings recorded in this period." or "No recorded history yet.")
        return
    end

    local base, tick, steps = Axis(low, high)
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
                missing=s.key=="net" and (s.points.edge.partial or s.points.skipped)
            end
            while index <= #s.points do
                local p = s.points[index]
                local value = p[s.key]
                if value then
                    local x = (p.at - start) / plot.span * w
                    local y = (value - base) / plot.range * h
                    local partial = s.key == "net" and p.partial
                    dots = dots+1
                    local dot = plot.dots[dots]
                    if not dot then
                        dot = plot.canvas:CreateTexture(nil, "OVERLAY")
                        plot.dots[dots] = dot
                        dot:SetSize(3,3)
                    end
                    dot:SetColorTexture(r,g,b,partial and 0.65 or 1)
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
                        local gap = missing or p.at-prev > (wealthStep and wealthStep*2.5 or plot.days == 1 and 5400 or 86400)
                        line:SetColorTexture(r,g,b,gap and 0.45 or partial and 0.75 or 0.95)
                        line:SetStartPoint("BOTTOMLEFT", plot, px, py)
                        line:SetEndPoint("BOTTOMLEFT", plot, x, y)
                        line:Show()
                    end
                    prev, px, py, missing = p.at, x, y, partial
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

local function Draw(plot, series, start, finish, wealthStep, history, market)
    if not plot:IsVisible() then return end
    HideHover(plot)
    plot.series = nil
    plot.request = plot.request+1
    local request = plot.request
    plot.samples = history or series[1].points
    plot.first, plot.last = 1, #plot.samples
    local values = {}
    if not history then
        local s = series[1]
        if s.points.median then s.median=s.points.median;return Paint(plot,series,start,finish,nil,request) end
        for _,p in ipairs(s.points) do
            if p.price then
                values[#values+1] = p.price
            end
        end
        Statistics(s,values)
        s.points.median=s.median
        return Paint(plot, series, start, finish, nil, request)
    end

    plot.wealthMarket = market
    plot.first = LowerBound(history, start, 1, #history)
    plot.last = LowerBound(history, finish+1, plot.first, #history)-1
    local columns = math.max(1, math.floor(plot:GetWidth()/4))
    local step = math.max(1, math.ceil((finish-start)/columns))
    local i, first = 1, plot.first
    local lo, hi
    for _,s in ipairs(series) do
        wipe(s.points)
        for j=plot.first-1,1,-1 do
            local p=history[j]
            if p[s.key] and (s.key=="gold" or p.market==market) then s.points.edge=p;break end
            s.points.skipped=true
        end
    end
    local function Prepare()
        if request ~= plot.request or not plot:IsVisible() then return end
        local deadline = debugprofilestop()+1.1
        while i <= #series do
            local s = series[i]
            if first then
                first = Sample(history, first, plot.last, s, market, start, step, values, deadline)
                if first then C_Timer.After(0, Prepare); return end
            end
            lo,hi = Statistics(s,values,deadline,lo,hi)
            if lo then C_Timer.After(0, Prepare); return end
            wipe(values)
            i, first = i+1, plot.first
            if debugprofilestop() >= deadline then C_Timer.After(0, Prepare); return end
        end
        Paint(plot, series, start, finish, wealthStep, request)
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
    function plot:Style(theme)
        surface:SetShown(theme~="native")
        surface:SetAlpha(theme=="minimal" and .55 or 1)
        if theme=="modern" then self.cross:SetColorTexture(E.modern.muted[1],E.modern.muted[2],E.modern.muted[3],.55)
        else self.cross:SetColorTexture(1,1,1,.25) end
    end
    plot:Style(ns.theme or "native")
    plot:EnableMouse(true)
    plot:SetScript("OnEnter", StartHover)
    plot:SetScript("OnLeave", HideHover)
    plot:SetScript("OnHide", function(self)
        self.request = self.request+1
        if not self.series then self.samples = nil end
        HideHover(self)
    end)
    return plot
end
