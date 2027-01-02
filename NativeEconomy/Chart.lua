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
    if (key=="net" or p.market) and p.market~=market then return end
    if E.Number(p[key]) then return p[key] end
end

local function Stamp(p,expanded)
    if p.daily then return date("!%d %b %Y · UTC daily low",p.at) end
    return date(expanded and "%d %b %Y · %H:%M:%S" or "%d %b · %H:%M",p.at)
end

-- Snap only to an original row. Cursor height disambiguates changes
-- recorded in the same second without merging their balances.
local function Observation(plot,stamp,y)
    local samples=plot.samples
    if not samples[1] then return end
    if stamp<samples[1].at and (samples[1].at-stamp)*plot:GetWidth()/plot.span>6 then return end
    local best,index=Nearest(samples,stamp,1,#samples)
    if plot.market then return best end
    local value=plot.low+y/plot:GetHeight()*plot.range
    local distance=math.huge
    local i=LowerBound(samples,best.at,1,index)
    -- Bound work even for a burst of same-second balance changes.
    local last=LowerBound(samples,best.at+1,index,#samples)-1
    if i==last then return best end
    local stride=math.max(1,math.ceil((last-i)/31))
    while i<=last do
        for _,s in ipairs(plot.series) do
            local v=Balance(samples[i],s.key,plot.wealthMarket)
            if v and math.abs(v-value)<distance then
                best,distance=samples[i],math.abs(v-value)
            end
        end
        if i==last then break end
        i=math.min(i+stride,last)
    end
    return best
end

local function BridgeAt(s,stamp)
    if not s or #s.bridges==0 then return end
    local spans=s.bridges
    local interval=spans[LowerBound(spans,stamp,1,#spans)]
    return interval~=nil and stamp>=interval.first
end

local function ValuationDetails(p,expanded)
    if expanded and p.valuation==1 and p.net then GameTooltip:AddLine("Assets estimated at Market Value") end
    if p.partial then
        local text=expanded and (p.reason or "Incomplete valuation") or "Partial valuation · Shift for details"
        GameTooltip:AddLine(text,.8,.8,.8,true)
    end
end

local function Hover(plot,elapsed)
    if not plot.start then HideHover(plot);return end
    plot.elapsed=plot.elapsed+elapsed
    if plot.elapsed<1/30 then return end
    plot.elapsed=0
    local mx,my=GetCursorPosition()
    local scale=plot:GetEffectiveScale()
    local x,y=mx/scale-plot:GetLeft(),my/scale-plot:GetBottom()
    local stamp=plot.start+x/plot:GetWidth()*plot.span
    local best=Observation(plot,stamp,y)
    local expanded=IsShiftKeyDown()
    local netGap,goldGap=BridgeAt(plot.series[1],stamp),BridgeAt(plot.series[2],stamp)
    local sample=best or false
    if sample==plot.lastSample and expanded==plot.expanded and netGap==plot.netGap and goldGap==plot.goldGap
        and (not best or GameTooltip:GetOwner()==plot) then return end
    plot.lastSample,plot.expanded,plot.netGap,plot.goldGap=sample,expanded,netGap,goldGap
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
    GameTooltip:SetText(best and Stamp(best,expanded) or "Last known before this period")
    for i,s in ipairs(plot.series) do
        local marker=plot.markers[i]
        local value=best and Balance(best,s.key,plot.wealthMarket)
        local r,g,b=unpack(s.color)
        marker:SetShown(value~=nil)
        if value then
            local sy=(value-plot.low)/plot.range*plot:GetHeight()
            marker:SetPoint("CENTER",plot,"BOTTOMLEFT",sx,sy)
            local label=plot.market and (best.daily and "Daily low" or "Observed Price") or s.label
            GameTooltip:AddDoubleLine(label,E.Money(value),r,g,b,1,1,1)
        elseif not best and s.edge then
            GameTooltip:AddDoubleLine(s.label,E.Money(s.edge[s.key]),r,g,b,1,1,1)
            GameTooltip:AddLine(Stamp(s.edge,expanded)..(s.edge.source and " · "..s.edge.source or ""))
            if s.key=="net" then ValuationDetails(s.edge,expanded) end
        elseif best then
            GameTooltip:AddDoubleLine(s.label,"Unavailable",r,g,b,unpack(E.colors.missing))
            if expanded and s.edge and #s.indices==0 then
                GameTooltip:AddDoubleLine("Previous · "..Stamp(s.edge,true),E.Money(s.edge[s.key]))
                if s.key=="net" then ValuationDetails(s.edge,true) end
            end
        end
        if s.reference then
            GameTooltip:AddDoubleLine("Current Market Value",E.Money(s.reference),unpack(E.colors.net))
        end
        if i==1 and netGap or i==2 and goldGap then
            GameTooltip:AddLine(s.label.." · dashed line bridges missing readings",.76,.8,.83,true)
        end
    end
    if plot.market then
        if best and best.source then GameTooltip:AddLine(best.source.." · base item",.76,.8,.83) end
    elseif best then
        local function Detail(label,v)
            if E.Number(v) then GameTooltip:AddDoubleLine(label,E.Money(v),.78,.8,.82,1,1,1) end
        end
        if best.market==plot.wealthMarket then
            Detail("Inventory",best.bag)
            Detail("Bank",best.bank)
            Detail("Auctions",best.ah)
            if best.pending~=0 then Detail("Pending gold",best.pending) end
        end
        ValuationDetails(best,expanded)
    end
    GameTooltip:Show()
end

local function StartHover(plot)
    if not plot.series or not plot.start then return end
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

-- Choose an integer copper grid near the desired spacing. Keep the floor
-- explicit even when the entire visible range is only a few copper.
local function Axis(low,high,height)
    local intervals=math.max(3,math.min(5,math.floor(height/36)))
    local pad=math.max(1,(high-low)*.045)
    local bottom,top=math.max(0,low-pad),high+pad
    local target=math.max(1,(top-bottom)/intervals)
    local unit=10^math.floor(math.log(target)/math.log(10))
    local quantum=math.max(1,math.floor(unit*(target<unit*2 and .25 or target<unit*5 and .5 or 1)))
    local tick=math.ceil(target/quantum)*quantum
    local base=math.floor(bottom/tick)*tick
    local steps=math.ceil((top-base)/tick)
    if steps<3 then
        base=math.max(0,base-tick)
        steps=3
    end
    return base,tick,steps
end

local function Currency(v)
    local g,s,c=math.floor(v/10000),math.floor(v/100)%100,v%100
    local text=g>0 and string.format("%.0fg",g) or ""
    if s>0 then text=text..(g>0 and " " or "")..s.."s" end
    if c>0 or text=="" then text=text..(text~="" and " " or "")..c.."c" end
    return text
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
        local extra=math.min(.25,.4*plot.pixel/math.sqrt(dx*dx+dy*dy))
        x,y=x-dx*extra,y-dy*extra
    end
    local n=plot.lineCount+1
    local line=plot.lines[n]
    if not line then
        line=plot.canvas:CreateLine(nil,"ARTWORK")
        Unsnapped(line)
        plot.lines[n]=line
    end
    line:SetThickness(math.max(plot.pixel,s.key=="gold" and 1.25 or 1.65))
    line:SetColorTexture(s.color[1],s.color[2],s.color[3],alpha)
    line:SetStartPoint("BOTTOMLEFT",plot,x,y)
    line:SetEndPoint("BOTTOMLEFT",plot,x2,y2)
    line:Show()
    plot.lineCount=n
end

-- Record the rendered interval for hover, never as a wealth sample.
-- Limit dashes by horizontal resolution, even for near-vertical moves.
local function Bridge(plot,s,x,y,x2,y2,first,last)
    local dx,dy=x2-x,y2-y
    local n=math.min(48,math.max(2,math.floor(dx/9)))
    for i=0,n-1 do
        local a,b=i/(n-.38),(i+.62)/(n-.38)
        Stroke(plot,s,x+a*dx,y+a*dy,x+b*dx,y+b*dy,.8)
    end
    s.bridges[#s.bridges+1]={first=first,at=last}
end

-- The stroke and both neighboring fills share one rounded x coordinate.
local function Fill(plot,s,x,y,x2,y2)
    local height=math.max(y,y2)
    if x2<=x or height<=0 then return end
    local n=plot.fillCount+1
    local fill=plot.fills[n]
    if not fill then
        fill=plot.canvas:CreateTexture(nil,"BACKGROUND")
        Unsnapped(fill)
        plot.fills[n]=fill
    end
    fill:SetColorTexture(s.color[1],s.color[2],s.color[3],.1)
    fill:SetPoint("BOTTOMLEFT",plot,x,0)
    fill:SetSize(x2-x,height)
    fill:SetVertexOffset(UPPER_LEFT_VERTEX,0,y-height)
    fill:SetVertexOffset(UPPER_RIGHT_VERTEX,0,y2-height)
    fill:Show()
    plot.fillCount=n
end

-- Two separate columns outside the canvas keep badges off the scale.
-- A short leader starts at the true height even when the badges separate.
local function Badge(plot,i,value,color,prefix)
    local tag=plot.tags[i]
    if not tag then
        tag=plot:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall")
        tag.bg=plot:CreateTexture(nil,"ARTWORK")
        tag.leader=plot:CreateLine(nil,"ARTWORK")
        Unsnapped(tag.leader)
        plot.tags[i]=tag
    end
    tag.y=(value-plot.low)/plot.range*plot:GetHeight()
    tag:SetText(prefix..Currency(value))
    tag:SetTextColor(unpack(color))
    tag.bg:SetColorTexture(color[1],color[2],color[3],.13)
    tag.leader:SetColorTexture(color[1],color[2],color[3],.8)
    tag.leader:SetThickness(plot.pixel)
    return math.ceil(tag:GetStringWidth())+6
end

local function PlaceBadges(plot,count,width)
    local h=plot:GetHeight()
    local a,b=plot.tags[1],plot.tags[2]
    for i=1,count do
        local tag=plot.tags[i]
        tag.pos=math.max(9,math.min(h-9,tag.y))
    end
    if count==2 and math.abs(a.pos-b.pos)<19 then
        if a.y>b.y then a,b=b,a end
        a.pos=math.max(9,math.min(h-28,(a.pos+b.pos-19)/2))
        b.pos=a.pos+19
    end
    for i=1,count do
        local tag=plot.tags[i]
        local y=tag.pos
        tag.leader:SetStartPoint("BOTTOMRIGHT",plot,0,tag.y)
        tag.leader:SetEndPoint("BOTTOMRIGHT",plot,7,y)
        tag.bg:SetPoint("LEFT",plot,"BOTTOMRIGHT",7,y)
        tag.bg:SetSize(width,16)
        tag:SetPoint("CENTER",tag.bg)
        tag:Show()
        tag.bg:Show()
        tag.leader:Show()
    end
end

-- Calendar ticks are independent of the selected range and its samples.
-- Daily item history uses UTC. Rebuild local midnights across DST changes.
local function TimeAxis(plot,w,h)
    local hourly=plot.days==1
    local utc=plot.market and not hourly
    local target=math.max(3,math.min(7,math.floor(w/105)+1))
    local step
    if hourly then step=target>=6 and 4 or target>=4 and 6 or 8
    elseif plot.days==7 then step=target>=6 and 1 or 2
    elseif plot.days==30 then step=target>=6 and 5 or 7
    else step=target>=6 and 14 or 21 end
    local finish=plot.start+plot.span
    local d=date(utc and "!*t" or "*t",plot.start)
    local function Midnight(offset)
        if utc then return (math.floor(plot.start/86400)+offset)*86400 end
        return time({year=d.year,month=d.month,day=d.day+offset,hour=0,min=0,sec=0})
    end
    local offset=step%7==0 and (2-d.wday)%7 or 0
    local at=hourly and plot.start-d.min*60-d.sec or Midnight(offset)
    local count,right=0,-math.huge
    while at<=finish and count<8 do
        local hour=hourly and tonumber(date("%H",at))
        if at>=plot.start and (not hourly or hour%step==0) and (not utc or at<finish) then
            local i=count+1
            local label=plot.xlabels[i]
            if not label then
                label=plot:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall")
                label:SetTextColor(.72,.76,.81)
                label:Hide()
                plot.xlabels[i]=label
                local line=plot:CreateTexture(nil,"BACKGROUND")
                line:SetColorTexture(.74,.8,.86,.075)
                line:Hide()
                plot.vertical[i]=line
            end
            local format=hourly and (hour==0 and "%d %b" or "%H:%M") or utc and "!%d %b" or "%d %b"
            label:SetText(date(format,at))
            local width=label:GetStringWidth()
            local x=(at-plot.start)/plot.span*w
            local left=math.max(0,math.min(x-width/2,w-width))
            if left>=right+10 then
                label:SetPoint("TOPLEFT",plot,"BOTTOMLEFT",left,-8)
                local line=plot.vertical[i]
                line:SetPoint("BOTTOM",plot,"BOTTOMLEFT",x,0)
                line:SetSize(plot.pixel,h)
                line:Show()
                label:Show()
                count,right=i,left+width
            end
        end
        if hourly then at=at+3600
        else
            offset=offset+step
            at=Midnight(offset)
        end
    end
end

local function Axes(plot,series,low,high)
    local h=plot:GetHeight()
    if h<=0 then return end
    local base,tick,steps=Axis(low,high,h)
    plot.low,plot.range=base,steps*tick
    plot.cross:SetWidth(plot.pixel)
    local count,width,margin=0,0,0
    for _,s in ipairs(series) do
        local last=plot.samples[s.indices[#s.indices]]
        local point=last or s.edge
        if point then
            count=count+1
            local prefix=not last and "Prev " or point.daily and "Low " or ""
            width=math.max(width,Badge(plot,count,point[s.key],s.color,prefix))
        end
    end
    local mv=series[1].reference
    if mv and mv>=base and mv<=base+plot.range then
        count=count+1
        width=math.max(width,Badge(plot,count,mv,E.colors.net,"MV "))
    else mv=nil end
    for i=1,steps+1 do
        local label=plot.ylabels[i]
        if not label then
            label=plot:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall")
            label:SetTextColor(.76,.79,.83)
            plot.ylabels[i]=label
            local line=plot:CreateTexture(nil,"BACKGROUND")
            line:SetColorTexture(.74,.8,.86,.125)
            plot.grid[i]=line
        end
        label:SetText(Currency(base+(i-1)*tick))
        margin=math.max(margin,math.ceil(label:GetStringWidth()))
    end
    -- In a narrow inspector share the rail if at least three scale
    -- labels, including both bounds, can stay clear of the badges.
    PlaceBadges(plot,count,width)
    local shared=plot:GetWidth()<620
    local visible=0
    for i=1,steps+1 do
        local y=h*(i-1)/steps
        local clear=true
        for j=1,count do
            if math.abs(plot.tags[j].pos-y)<17 then clear=false end
        end
        if clear then visible=visible+1
        elseif i==1 or i==steps+1 then shared=false end
        plot.ylabels[i].clear=clear
    end
    shared=shared and visible>=3
    local gutter=shared and math.max(width,margin)+7 or width+margin+13
    plot:SetPoint("BOTTOMRIGHT",plot:GetParent(),"BOTTOMRIGHT",-20-gutter,98)
    plot.surface:SetPoint("BOTTOMRIGHT",plot,"BOTTOMRIGHT",gutter+6,-26)
    local w=plot:GetWidth()
    if w<=0 then return end
    for i=1,steps+1 do
        local y=h*(i-1)/steps
        local label,line=plot.ylabels[i],plot.grid[i]
        line:SetPoint("BOTTOMLEFT",plot,"BOTTOMLEFT",0,y)
        line:SetSize(w,plot.pixel)
        line:Show()
        label:SetPoint("RIGHT",plot,"BOTTOMRIGHT",gutter,y)
        label:SetShown(not shared or label.clear)
    end
    TimeAxis(plot,w,h)
    if mv then
        plot.referenceKey:Show()
        local y=(mv-base)/plot.range*h
        local n=math.min(64,math.max(1,math.floor(w/14)))
        for i=1,n do
            local guide=plot.guides[i] or plot:CreateTexture(nil,"BACKGROUND",nil,2)
            plot.guides[i]=guide
            guide:SetColorTexture(.49,.85,.77,.65)
            guide:SetSize(w/n*.56,plot.pixel)
            guide:SetPoint("LEFT",plot,"BOTTOMLEFT",(i-1)*w/n,y)
            guide:Show()
        end
    end
    return w,h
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
    local w,h=Axes(plot,series,low,high)
    if not w then return end
    local left,pixel=plot:GetLeft(),plot.pixel
    local function X(at)
        local x=(at-plot.start)/plot.span*w
        return math.max(0,math.min(w,math.floor((left+x)/pixel+.5)*pixel-left))
    end
    local function Y(value) return (value-plot.low)/plot.range*h end

    local k,i,px,py,join=1,1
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
                if #s.indices==0 and s.cut==0 then
                    Stroke(plot,s,0,py,w,py,.55)
                elseif #s.indices==0 or s.breaks[s.indices[1]]>0 then
                    Stroke(plot,s,0,py,5,py,1)
                end
            end
            while i<=#s.indices do
                local j=s.indices[i]
                local p=plot.samples[j]
                local x,y=X(p.at),Y(p[s.key])
                local prev,nextIndex=s.indices[i-1],s.indices[i+1]
                -- A missing metric is distinct from an incompatible market.
                if px and (prev or 0)>=s.breaks[j] then
                    if (prev or 0)<s.gaps[j] then
                        Bridge(plot,s,px,py,x,y,prev and plot.samples[prev].at or plot.start,p.at)
                        join=false
                    else
                        Stroke(plot,s,px,py,x,y,1,join)
                        join=true
                    end
                    if k==1 then Fill(plot,s,px,py,x,y) end
                else
                    join=false
                    if not nextIndex or s.breaks[nextIndex]>j then
                        Stroke(plot,s,x,y-4,x,y+4,1)
                    end
                end
                px,py=x,y
                i=i+1
                if i%16==0 and debugprofilestop()>=deadline then C_Timer.After(0,Batch);return end
            end
            k,i,px,py,join=k+1,1,nil,nil,false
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
    plot:SetPoint("TOPLEFT",plot:GetParent(),"TOPLEFT",20,-(plot.top or 134))
    plot:SetPoint("BOTTOMRIGHT",plot:GetParent(),"BOTTOMRIGHT",-20,98)
    plot.surface:SetPoint("BOTTOMRIGHT",plot,"BOTTOMRIGHT",0,-26)
    plot.empty:Hide()
    if plot.referenceKey then plot.referenceKey:Hide() end
    if plot.summary then plot.scaleNote:SetText("");plot.summary:SetText("") end
    for i=1,plot.lineCount do plot.lines[i]:Hide() end
    plot.lineCount=0
    for _, line in ipairs(plot.guides) do line:Hide() end
    for i, label in ipairs(plot.ylabels) do label:Hide(); plot.grid[i]:Hide() end
    for i,label in ipairs(plot.xlabels) do label:Hide();plot.vertical[i]:Hide() end
    for _,tag in ipairs(plot.tags) do tag:Hide();tag.bg:Hide();tag.leader:Hide() end
    for days, button in pairs(plot.buttons) do button:SetEnabled(days ~= plot.days) end
    for i=1,plot.fillCount do plot.fills[i]:Hide() end
    plot.fillCount=0

    local points=history or series[1].points
    local samples=history and wipe(plot.samples or {}) or points
    plot.samples=samples
    for _,s in ipairs(series) do
        s.indices,s.breaks=wipe(s.indices or {}),wipe(s.breaks or {})
        s.gaps,s.bridges=wipe(s.gaps or {}),wipe(s.bridges or {})
        s.low,s.high,s.a,s.cut,s.gap,s.edge=nil,nil,nil,0,0,points.edge
    end
    plot.pixel=PixelUtil.GetPixelToUIUnitFactor()/plot:GetEffectiveScale()
    local columns=math.max(1,math.floor(plot:GetWidth()/math.max(3,2*plot.pixel)))
    local i=LowerBound(points,start,1,#points)
    local before,column=i-1
    local last=LowerBound(points,finish+1,i,#points)-1
    local function Prepare()
        if request~=plot.request or not plot:IsVisible() then return end
        local deadline=debugprofilestop()+1.1
        -- Find each incoming balance independently, across session changes.
        while before>0 do
            local p=points[before]
            if p.market and p.market~=market then before=0;break end
            local complete=true
            for _,s in ipairs(series) do
                if not s.edge then
                    if Balance(p,s.key,market) then s.edge=p else s.gap=1;complete=false end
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
                if p.market and p.market~=market then
                    s.cut=n
                elseif not v then
                    s.gap=n
                else
                    if history then samples[n]=p end
                    s.breaks[n],s.gaps[n]=s.cut,s.gap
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
    plot:SetPoint("TOPLEFT", 20, -134)
    plot:SetPoint("BOTTOMRIGHT", -20, 98)
    plot:SetFrameLevel(parent:GetFrameLevel()+2)
    local surface=plot:CreateTexture(nil,"BACKGROUND",nil,-1)
    plot.surface=surface
    surface:SetPoint("TOPLEFT",plot,"TOPLEFT",-4,5)
    surface:SetPoint("BOTTOMRIGHT",plot,"BOTTOMRIGHT",0,-26)
    plot.vertical,plot.tags={},{}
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
    plot.empty = plot:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    plot.empty:SetPoint("CENTER")
    plot.empty:SetTextColor(unpack(E.colors.missing))
    plot.cross = plot.canvas:CreateTexture(nil, "OVERLAY")
    plot.cross:SetWidth(1)
    plot.cross:SetColorTexture(1,1,1,0.25)
    plot.cross:Hide()
    function plot:Style(modern)
        if modern then surface:SetColorTexture(.083,.092,.11,1)
        else surface:SetColorTexture(.095,.105,.118,1) end
        self.cross:SetColorTexture(.84,.9,.95,.42)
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
