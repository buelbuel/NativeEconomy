local _,ns=...
local E=ns.economy
local AH=C_AuctionHouse
local floor=math.floor

-- Forever AuctionHouse.db2, faction houses only. The cut is rounded down
-- once per sale. A returned deposit is neither income nor a selling cost.
function E.SaleNet(gross)
    return gross-floor(gross/20)
end

function E.MinimumProfit()
    local silver=NativeEconomyDB.minimumProfit
    return E.Number(silver) and silver<=100 and floor(silver) or 5
end

local function Deposit(id,count,location,duration)
    local status=AH.GetItemCommodityStatus(location)
    if not E.Number(status) then return end
    local amount
    if status==Enum.ItemCommodityStatus.Commodity then
        amount=AH.CalculateCommodityDeposit(id,duration,count)
    elseif status==Enum.ItemCommodityStatus.Item then
        amount=AH.CalculateItemDeposit(location,duration,count)
    end
    if E.Number(amount) then
        if not AH.SupportsCopperValues() then return math.ceil(amount/100)*100 end
        return amount
    end
end

E.NativeDeposit=Deposit
local durations={2,8,24}
local rates={5,20,60}
function E.ResaleDeposit(a)
    if InCombatLockdown() or not AuctionHouseFrame or not AuctionHouseFrame:IsVisible() or not E.AtFactionHouse() then return end
    local raw=GetCVar("auctionHouseDurationDropdown")
    local d=not issecretvalue(raw) and tonumber(raw)
    if not durations[d] then return end
    if a.book.commodity then
        local ok,v=pcall(AH.CalculateCommodityDeposit,a.id,d,a.quantity)
        if ok and E.Number(v) then return AH.SupportsCopperValues() and v or math.ceil(v/100)*100,durations[d] end
    end
    local unit=select(11,C_Item.GetItemInfo(a.id))
    if E.Number(unit) and unit>0 then return math.max(1,floor(unit*a.quantity*rates[d]/100)),durations[d] end
end
local auction={0.38,0.88,0.44}
local vendor={0.9,0.72,0.41}
local gray=E.colors.missing

-- Inspect only this item's native lines. Blizzard may already show the
-- exact vendor total, and equipped items can be bound even when BoE.
local function ItemLines(data)
    if not data or not E.Table(data.lines) then return end
    local bound,shown
    for _,line in ipairs(data.lines) do
        if E.Table(line) and E.Number(line.type) then
            if line.type==Enum.TooltipDataLineType.SellPrice and E.Number(line.price) then
                shown=line.price
            elseif line.type==Enum.TooltipDataLineType.ItemBinding then
                local b=line.binding
                if E.Number(b) and b~=Enum.TooltipDataItemBinding.BindOnEquip and b~=Enum.TooltipDataItemBinding.BindOnUse then
                    bound=true
                elseif not issecretvalue(line.leftText) and line.leftText and line.leftText==ITEM_SOULBOUND then
                    bound=true
                end
            end
        end
    end
    return bound,shown
end

-- One proposed stack of unbound inventory, or bank stock if bags are empty.
function E.StockListing(id)
    local bags,bank=E.Holdings()
    local n=bags and bags[id] or bank and bank.items[id]
    if not n then return 1,nil,nil,bank and bank.bound and bank.bound[id]~=nil end
    if not C_Item.IsItemDataCachedByID(id) then return 1 end
    local limit=select(8,C_Item.GetItemInfo(id))
    return E.Number(limit) and math.min(limit,n) or 1
end

function E.AddSelling(tip,id,count,price,data,location,info,boundOnly)
    if not E.Enabled("selling") or InCombatLockdown() then return end
    if not C_Item.IsItemDataCachedByID(id) then return end
    local _,_,_,_,_,_,_,maxStack,_,_,unit,_,_,bind=C_Item.GetItemInfo(id)
    if hasanysecretvalues(unit,bind,maxStack) then return end
    if not E.Number(count) or count<1 or count~=floor(count) then count=1 end
    if maxStack==1 then count=1 end
    local bound,shown=ItemLines(data)
    if info then
        if hasanysecretvalues(info.hasNoValue,info.isBound,info.hasLoot) then return end
        if info.hasNoValue then unit=0 end
        bound=bound or info.isBound or info.hasLoot
    end
    local blocked=bound or boundOnly or bind==1 or bind==4 or bind==5
    if not blocked and not location then
        local account=C_Item.IsItemBindToAccount(id)
        local untilEquip=C_Item.IsItemBindToAccountUntilEquip(id)
        if hasanysecretvalues(account,untilEquip) then return end
        blocked=account or untilEquip
    end
    if location and not blocked then
        local ok,valid=pcall(AH.IsSellItemValid,location,false)
        if not ok or issecretvalue(valid) or type(valid)~="boolean" then return end
        blocked=not valid
    end
    local total=E.Number(unit) and unit*count
    local suffix=count>1 and " ×"..count or ""
    if total and total>0 and shown~=total then
        tip:AddDoubleLine("Vendor"..suffix,E.Money(total),1,1,1,1,1,1)
    end
    if blocked then
        tip:AddLine(total==0 and "Cannot auction or vendor" or "Cannot auction",unpack(gray))
        return
    end
    if total==0 then tip:AddLine("Cannot vendor",unpack(gray)) end
    local atHouse=AuctionHouseFrame and AuctionHouseFrame:IsShown()
    if atHouse and not E.AtFactionHouse() then
        tip:AddLine("Faction prices only · sale estimate unavailable",unpack(gray))
        return
    end
    local delayed=E.DelayedPrice(id)
    if not price or price~=floor(price) then
        tip:AddLine("Insufficient market data",unpack(gray))
        return
    end
    local gross=price*count
    local net=E.SaleNet(gross)
    tip:AddDoubleLine((delayed and "Estimated net · delayed" or "If sold · net")..suffix,E.Money(net),1,1,1,1,1,1)
    if not total or not E.Number(bind) then
        tip:AddLine("Selling comparison unavailable",unpack(gray))
        return
    end
    local choice=GetCVar("auctionHouseDurationDropdown")
    local duration=not issecretvalue(choice) and tonumber(choice)
    local loss
    if location and atHouse and durations[duration] then
        local ok,amount=pcall(Deposit,id,count,location,duration)
        if ok then loss=amount end
    end
    local estimated=not loss
    if estimated and rates[duration] then
        loss=math.max(1,floor(total*rates[duration]/100))
    end
    local diff=net-total
    if IsShiftKeyDown() then
        tip:AddDoubleLine("Faction cut · 5%"..suffix,E.Money(gross-net))
        if total>0 then
            tip:AddDoubleLine("Auction advantage"..suffix,E.Signed(diff))
            -- Lowest whole-copper unit price whose listing net covers the vendor total.
            local even=total+floor((total-1)/19)
            tip:AddDoubleLine("Break-even / unit",E.Money(math.ceil(even/count)))
        end
        if loss then
            tip:AddDoubleLine((estimated and "Est. expiry loss" or "Expiry loss").." · "..durations[duration].."h"..suffix,E.Money(loss))
        end
    end
    if total==0 then return end
    if diff<=0 or diff<E.MinimumProfit()*100 then
        tip:AddLine((delayed and "Vendor favored · delayed estimate" or "Vendor recommended")..suffix,unpack(vendor))
    elseif loss and diff<=loss then
        tip:AddLine((delayed and "Marginal AH advantage · delayed" or "Marginal auction profit")..suffix,unpack(gray))
    else
        tip:AddLine((delayed and "AH estimated better · delayed data" or "Auction recommended")..suffix,unpack(auction))
    end
end
