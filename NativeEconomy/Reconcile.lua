local _,ns=...
local E=ns.economy

-- An owned-auctions notification identifies the listing but contains no
-- settlement amount. A listed buyout must never become liquid or pending gold.
function E.AuctionNotice(db,kind,id)
    local ah=db.auctions
    if not ah then
        db.ahIncomplete=true
        return true
    end
    if not E.Number(id) or id==0 then
        ah.uncertain=true
        return true
    end
    for i,a in ipairs(ah.rows) do
        if a.auctionID==id then
            table.remove(ah.rows,i)
            -- The inbox may have refreshed before the ID notice. Release
            -- only the overlap already held out of the active valuation.
            local held=ah.held and ah.held[a.id] or 0
            if held>0 then
                ah.held[a.id]=held>a.quantity and held-a.quantity or nil
                if not next(ah.held) then ah.held=nil end
                ah.uncertain=true
            end
            if kind=="sold" then
                ah.sold=ah.sold or {}
                a.expires=nil
                ah.sold[#ah.sold+1]=a
                if held==0 then db.awaitingSale=true end
            else
                -- Retain the identity until the next complete inbox snapshot.
                db.returning=db.returning or {}
                db.returning[id]={id=a.id,quantity=a.quantity,kind=kind,uncertain=held>0 or nil}
            end
            return true
        end
    end
    -- Duplicate notices already have a terminal record.
    if db.returning and db.returning[id] then return end
    if ah.sold then
        for _,a in ipairs(ah.sold) do if a.auctionID==id then return end end
    end
    ah.uncertain=true
    return true
end

-- Localized subject formats classify system returns only. Attachment IDs
-- and quantities, never text, establish what was actually returned.
local function Subject(subject,format)
    if type(format)~="string" or type(subject)~="string" then return false end
    local start,finish=format:find("%%[%d$]*s")
    return start and subject:sub(1,start-1)==format:sub(1,start-1)
        and (finish==#format or subject:sub(finish-#format)==format:sub(finish+1))
end

local function ReadInbox()
    local loaded,total=GetInboxNumItems()
    if not E.Number(loaded) or not E.Number(total) or loaded~=total then return end
    local mail={at=time(),pending=0,returns={}}
    local invoices={}
    for i=1,loaded do
        local _,_,sender,subject,money,cod,days,attachments,_,returned,_,reply=GetInboxHeaderInfo(i)
        if hasanysecretvalues(sender,subject,money,cod,days,attachments,returned,reply)
            or not subject or not E.Number(money) or not E.Number(cod) then return end
        local kind,name,_,bid,buyout,deposit,cut,_,_,_,count=GetInboxInvoiceInfo(i)
        if hasanysecretvalues(kind,name,bid,buyout,deposit,cut,count) then return end
        local temporary=kind=="seller_temp_invoice"
        local tracked=false
        if temporary or kind=="seller" then
            -- A collected seller letter can remain visible with zero money.
            if temporary or money>0 then
                if not name or name=="" then mail.partial=true end
                local amount=money
                if temporary then
                    if not E.Number(bid) or not E.Number(deposit) or not E.Number(cut) then return end
                    amount=bid+deposit-cut
                    if amount<=0 then return end
                end
                if not E.Number(count) or count<1 then count=1;mail.partial=true end
                -- Identical sales have multiplicity. During delivery a pending
                -- and a payable copy may overlap; only count the excess copies.
                local key=table.concat({name or "",count,amount,bid or 0,buyout or 0},"\031")
                local sale=invoices[key]
                if not sale then
                    sale={name=name,count=count,bid=bid,buyout=buyout,amount=amount,temp=0,paid=0}
                    invoices[key]=sale
                end
                if temporary then sale.temp=sale.temp+1 else sale.paid=sale.paid+1 end
                tracked=true
            end
        elseif not kind and not reply and not returned and cod==0 then
            if Subject(subject,AUCTION_EXPIRED_MAIL_SUBJECT) or Subject(subject,AUCTION_REMOVED_MAIL_SUBJECT) then
                if attachments and attachments>0 then
                    if attachments~=1 or money~=0 then return end
                    local _,id,_,n=GetInboxItem(i,1)
                    if not E.Number(id) or id==0 or not E.Number(n) or n==0 then return end
                    mail.returns[id]=(mail.returns[id] or 0)+n
                    tracked=true
                end
            elseif Subject(subject,AUCTION_INVOICE_MAIL_SUBJECT) or Subject(subject,AUCTION_SOLD_MAIL_SUBJECT) then
                -- Do not open mail or mark it read to force invoice loading.
                if money>0 or Subject(subject,AUCTION_INVOICE_MAIL_SUBJECT) then return end
            end
        end
        if tracked and not temporary and E.Number(days) then
            mail.expires=math.min(mail.expires or math.huge,mail.at+math.ceil(days*86400))
        end
    end
    for key,sale in pairs(invoices) do
        if sale.temp>0 and sale.paid>0 then mail.partial=true end
        sale.units=sale.count*math.max(sale.temp,sale.paid)
        mail.pending=mail.pending+sale.amount*math.max(sale.temp,sale.paid)
        mail.units=mail.units or {}
        mail.units[key]=sale.units
    end
    return mail,invoices,loaded
end

-- Only new invoice quantities can overlap a cached listing. Keep the
-- original rows; hold possible overlap by item until a full owned list.
local function Reserve(ah,units)
    for _,a in ipairs(ah.rows) do
        local n=units[a.id]
        if n and n>0 then
            ah.held=ah.held or {}
            ah.held[a.id]=(ah.held[a.id] or 0)+n
            units[a.id]=nil
        end
    end
end

local function CheckSales(ah,invoices,previous,now)
    local names,units={},{}
    local function Compatible(a,sale,sold)
        if names[a.id]==nil then
            local name=C_Item.GetItemNameByID(a.id)
            names[a.id]=not issecretvalue(name) and name or false
        end
        local price=a.buyout or a.bid
        local amount=sale.bid or sale.buyout
        local known=names[a.id] and sale.name
        if known and names[a.id]~=sale.name then return false end
        -- A same-name listing at an incompatible price is not evidence.
        if not amount or not price then
            ah.uncertain=true
            return a.quantity>=sale.count
        end
        local matches=(sold and sale.amount==price) or amount==price or (sale.buyout and sale.buyout>0 and price==sale.buyout)
            or amount==a.bid or amount*a.quantity==price*sale.count
            or (a.bid and amount>=a.bid and (not a.buyout or amount<=a.buyout))
        if known and not matches then ah.uncertain=true end
        return matches
    end
    for key,sale in pairs(invoices) do
        local added=sale.units-(previous and previous.units and previous.units[key] or 0)
        if added>0 then
            -- A confirmed sold row already left the active total. Consume
            -- its evidence once, even if another stack has the same name.
            if ah.sold and sale.name and (sale.bid or sale.buyout) then
                local matches={}
                for _,a in ipairs(ah.sold) do
                    -- Payable mail cannot cover a sale still counting down.
                    if not a.invoiced and a.quantity==sale.count and (a.bid or a.buyout)
                        and (sale.temp>0 or not a.expires or a.expires<=now)
                        and Compatible(a,sale,true) and names[a.id] then
                        matches[#matches+1]=a
                    end
                end
                -- Equal stacks can be settled as a group only when every
                -- candidate is covered. Never choose an arbitrary auction ID.
                local covered=#matches*sale.count
                if covered>added then
                    ah.uncertain=true
                else
                    for _,a in ipairs(matches) do a.invoiced=true end
                    added=added-covered
                end
            end
            if added>0 then
                local possible={}
                for _,a in ipairs(ah.rows) do
                    if Compatible(a,sale) then possible[a.id]=true end
                end
                for id in pairs(possible) do units[id]=(units[id] or 0)+added end
            end
        end
    end
    Reserve(ah,units)
end

function E.ReconcileInbox(db,opening)
    local mail,invoices,loaded=ReadInbox()
    if not mail or (opening and loaded==0) then
        -- Preserve the last verified snapshot. It may now include a collected
        -- attachment, so don't add it to current bags or cash during a gap.
        db.mailIncomplete=true
        return
    end
    local ah=db.auctions
    local units={}
    for id,n in pairs(mail.returns) do
        units[id]=n-(db.mail and db.mail.returns[id] or 0)
    end
    if db.returning then
        for key,a in pairs(db.returning) do
            local n=units[a.id] or 0
            if n>=a.quantity then
                units[a.id]=n-a.quantity
                db.returning[key]=nil
            elseif n>0 then
                -- A partial attachment cannot establish that the rest
                -- is still in transit. Retain the uncertain record.
                a.uncertain=true
            end
        end
        if not next(db.returning) then db.returning=nil end
    end
    if ah then
        Reserve(ah,units)
        if next(invoices) then CheckSales(ah,invoices,db.mail,mail.at) end
    end
    if db.awaitingSale then
        db.awaitingSale=nil
        if ah and ah.sold then
            for _,a in ipairs(ah.sold) do
                if not a.invoiced then db.awaitingSale=true;break end
            end
        end
    end
    db.mail=mail
    db.mailIncomplete=nil
end
