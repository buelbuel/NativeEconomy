local _,ns=...
local E=ns.economy

-- One persistent transaction per confirmation. The current sales view
-- contains references only and is rebuilt on login or an owned update.
local sales={}
E.sales=sales
local function Record(a,current)
    local log=E.transactions
    log[#log+1]=a
    if current then
        a.current=true
        sales[#sales+1]=a
    end
end

function E.PruneTransactions(now)
    local log=E.transactions
    local kept=0
    wipe(sales)
    for _,a in ipairs(log) do
        if E.Table(a) and E.Number(a.at) and a.at>=now-90*86400 then
            kept=kept+1
            log[kept]=a
            if a.current then sales[#sales+1]=a end
        end
    end
    for i=#log,kept+1,-1 do log[i]=nil end
end

-- Owned rows are a multiset. The same auction ID can have a remainder
-- plus several sold lots. Consume each prior occurrence at most once.
function E.AcceptSales(rows,now,hasTemp)
    local buckets={}
    for _,a in ipairs(rows) do buckets[a.auctionID or -a.id]={} end
    local temp
    if #rows>0 then
        for i=#E.transactions,1,-1 do
            local a=E.transactions[i]
            if a.at<now-86400 then break end
            if a.kind=="Sold" then
                local bucket=a.id and buckets[a.auctionID or -a.id]
                if bucket then
                    bucket[#bucket+1]=a
                elseif hasTemp and not a.id and a.invoiced and not a.paid then
                    temp=temp or {}
                    temp[#temp+1]=a
                end
            end
        end
    end
    for _,a in ipairs(sales) do a.current=nil end
    wipe(sales)
    for _,a in ipairs(rows) do
        local bucket=buckets[a.auctionID or -a.id]
        local match
        for i,b in ipairs(bucket) do
            if b.id==a.id and (b.notice or
                ((not b.quantity or not a.quantity or b.quantity==a.quantity) and (not b.amount or not a.amount or b.amount==a.amount)
                and ((a.auctionID and not b.paid) or not b.expires or not a.expires or math.abs(b.expires-a.expires)<=5))) then
                match=b
                bucket[i]=bucket[#bucket]
                bucket[#bucket]=nil
                break
            end
        end
        -- A temporary invoice can arrive before the first owned refresh.
        -- Require the net amount and quantity as well as a loaded name.
        if not match and temp and a.amount then
            local name=C_Item.GetItemNameByID(a.id)
            if not issecretvalue(name) and name then
                for i,b in ipairs(temp) do
                    if b.name==name and b.quantity==a.quantity and b.amount==a.amount then
                        match=table.remove(temp,i)
                        break
                    end
                end
            end
        end
        if not match then
            Record(a,true)
        elseif not match.paid then
            match.id,match.auctionID,match.quantity=a.id,a.auctionID,a.quantity or match.quantity
            match.amount,match.expires=a.amount or match.amount,a.expires
            match.ask,match.limit,match.notice,match.name=nil,nil,nil,nil
            match.current=true
            sales[#sales+1]=match
        end
    end
end

function E.AuctionNotice(db,kind,id)
    local ah=db.auctions
    if not E.Number(id) or id==0 then
        db.ahIncomplete=kind=="sold" and "Sale reported without auction ID" or "Notice without auction ID"
        return true
    end
    if db.returning and db.returning[id] then return end
    if not ah then
        db.ahIncomplete="Notice before first owned list"
        ah={rows={}}
    end
    local label=kind=="sold" and "Sold" or kind=="expired" and "Expired" or "Cancelled"
    local index
    for i,a in ipairs(ah.rows) do
        if a.auctionID==id then
            if index then ah.uncertain="Notice has multiple active rows"; return true end
            index=i
        end
    end
    for _,a in ipairs(sales) do
        if a.auctionID==id and (not index or kind=="sold") then
            if index then ah.uncertain="Sale notice with an active remainder"; return true end
            return
        end
    end
    if not index then
        for i=#E.transactions,1,-1 do
            local prior=E.transactions[i]
            if prior.auctionID==id and prior.kind==label then return end
        end
        -- A notification can beat the post response. The ID lookup
        -- supplies an item key, but no quantity or settlement amount.
        local info=C_AuctionHouse.GetAuctionInfoByID and C_AuctionHouse.GetAuctionInfoByID(id)
        local item=E.Table(info) and E.Table(info.itemKey) and info.itemKey.itemID
        if E.Number(item) and item>0 then
            local row={id=item,auctionID=id,at=time(),kind=label}
            if kind=="sold" then row.notice=true end
            Record(row,kind=="sold")
        end
        ah.uncertain="Notice for uncached auction "..id
        return true
    end
    local a=table.remove(ah.rows,index)
    local held=ah.held and ah.held[a.id] or 0
    if held>0 then
        ah.held[a.id]=held>a.quantity and held-a.quantity or nil
        if not next(ah.held) then ah.held=nil end
        ah.uncertain="Mail arrived before auction notice"
        return true
    end
    local now=time()
    if kind=="sold" then
        -- A sale notice gives neither quantity nor proceeds. A stack can
        -- split. Only an authoritative row or invoice can supply those.
        Record({id=a.id,auctionID=id,kind="Sold",at=now,notice=true,
            quantity=a.quantity==1 and 1 or nil,limit=a.quantity,ask=a.buyout or a.bid},true)
    else
        Record({id=a.id,quantity=a.quantity,kind=label,at=now,auctionID=id})
        db.returning=db.returning or {}
        db.returning[id]={id=a.id,quantity=a.quantity,kind=kind,at=now}
    end
    return true
end

-- Quotes and bids are evidence of price only. Nothing is written until
-- the client confirms a purchase. The two success events can arrive in
-- either order, so consume each submitted purchase once.
local quote,buyout
function ns.initPurchases()
    local ah=C_AuctionHouse
    hooksecurefunc(ah,"StartCommoditiesPurchase",function(id,n)
        quote=nil
        if E.Enabled("wealth") and E.Number(id) and E.Number(n) then quote={id=id,n=n} end
    end)
    hooksecurefunc(ah,"ConfirmCommoditiesPurchase",function(id,n)
        if not E.Enabled("wealth") or not E.Number(id) or not E.Number(n) then quote=nil;return end
        if not quote or quote.id~=id or quote.n~=n then quote={id=id,n=n} end
        quote.confirmed=true
    end)
    hooksecurefunc(ah,"PlaceBid",function(key,amount)
        buyout=nil
        if not E.Enabled("wealth") or not E.Number(key) or not E.Number(amount) or amount==0 then return end
        local info=ah.GetAuctionInfoByID(key)
        if E.Table(info) and E.Table(info.itemKey) and E.Number(info.itemKey.itemID)
            and E.Number(info.buyoutAmount) and info.buyoutAmount==amount then
            buyout={id=info.itemKey.itemID,key=key,amount=amount}
        end
    end)
end

function E.ClearPurchases()
    quote,buyout=nil,nil
end

function E.PurchaseEvent(event,id,n)
    local purchase
    if event=="COMMODITY_PRICE_UPDATED" then
        if quote and not quote.confirmed then quote.amount=E.Number(n) and n>0 and n or nil end
        return
    elseif event=="COMMODITY_PURCHASE_FAILED" or event=="COMMODITY_PRICE_UNAVAILABLE" then
        quote=nil
        return
    elseif event=="AUCTION_HOUSE_SHOW_ERROR" then
        buyout=nil
        return
    elseif event=="COMMODITY_PURCHASE_SUCCEEDED" then
        if not quote or not quote.confirmed then return end
        purchase,id,n=quote,quote.id,quote.n
    elseif event=="COMMODITY_PURCHASED" then
        if quote and quote.confirmed and E.Number(id) and E.Number(n) and quote.id==id and quote.n==n then
            purchase=quote
        end
    elseif event=="AUCTION_HOUSE_PURCHASE_COMPLETED" then
        if not E.Number(id) or not buyout or buyout.key~=id then return end
        purchase,id,n=buyout,buyout.id,1
    elseif event=="ITEM_PURCHASED" then
        if buyout and E.Number(id) and buyout.id==id then purchase=buyout end
        n=1
    else return end
    if not E.Number(id) or id==0 or not E.Number(n) or n==0 then return end
    if purchase then
        if purchase.done then return end
        purchase.done=true
    end
    Record({kind="Bought",id=id,quantity=n,at=time(),auctionID=purchase and purchase.key,
        amount=purchase and purchase.amount})
    return true
end

-- Buyer letters carry the total paid, never pending cash. Count identical
-- receipts separately and enrich confirmed purchases instead of appending
-- a second transaction on delivery. A name alone cannot identify a purchase.
local function CheckBuys(previous,mail,receipts)
    local before=previous and previous.purchases
    for key,letters in pairs(receipts) do
        local added=#letters-(before and before[key] or 0)
        if added>0 then
            -- Only the newest copies are new evidence. Old mail must not
            -- claim a later purchase of the same quantity at the same price.
            if #letters>1 then table.sort(letters,function(a,b) return a.sent>b.sent end) end
            for j=1,added do
                local b=letters[j]
                local match
                for i=#E.transactions,1,-1 do
                    local a=E.transactions[i]
                    if a.at<mail.at-30*86400 then break end
                    if a.kind=="Bought" and not a.invoiced and a.at<=b.sent+2
                        and (a.quantity==b.quantity or (not b.quantity and b.id and a.amount))
                        and (not a.amount or a.amount==b.amount) then
                        if b.id then
                            if a.id==b.id then match=a;break end
                        elseif a.id and a.amount and b.quantity then
                            local name=C_Item.GetItemNameByID(a.id)
                            if not issecretvalue(name) and name==b.name then match=a;break end
                        end
                    end
                end
                if match then
                    match.amount,match.invoiced=b.amount,true
                else
                    Record({kind="Bought",id=b.id,name=not b.id and b.name or nil,quantity=b.quantity,
                        at=mail.at,amount=b.amount,invoiced=true})
                end
            end
        end
    end
end

-- Localized subject formats classify system returns only. Attachment IDs
-- and quantities, never text, establish what was actually returned.
local function Subject(subject,format)
    if type(format)~="string" or type(subject)~="string" then return false end
    local start,finish=format:find("%%[%d$]*s")
    return start and subject:sub(1,start-1)==format:sub(1,start-1)
        and (finish==#format or subject:sub(finish-#format)==format:sub(finish+1))
end

local function ReadInbox(previous)
    local loaded,total=GetInboxNumItems()
    if not E.Number(loaded) or not E.Number(total) or loaded~=total then return end
    local mail={at=time(),pending=0,returns={}}
    local invoices,attachmentsByItem,receipts={},{},{}
    local buyerLoading
    for i=1,loaded do
        local _,_,sender,subject,money,cod,days,attachments,_,returned,_,reply=GetInboxHeaderInfo(i)
        if hasanysecretvalues(sender,subject,money,cod,days,attachments,returned,reply)
            or not subject or not E.Number(money) or not E.Number(cod) then return end
        local kind,name,_,bid,buyout,deposit,cut,_,_,_,count=GetInboxInvoiceInfo(i)
        if hasanysecretvalues(kind,name,bid,buyout,deposit,cut,count) then return end
        local temporary=kind=="seller_temp_invoice"
        local tracked=false
        if kind=="buyer" and (not E.Number(bid) or bid==0 or not name or name=="") then
            buyerLoading=true
        elseif kind=="buyer" then
            local id,stack
            if attachments and attachments>0 then
                local _,item,_,n=GetInboxItem(i,1)
                if E.Number(item) and item>0 then id=item end
                if attachments==1 and E.Number(n) and n>0 then stack=n end
            end
            local qty=E.Number(count) and count>0 and count or nil
            -- The attachment goes away on collection. Use only invoice
            -- fields for the persistent count of already seen letters.
            local key=table.concat({name,qty or 0,bid},"\031")
            local letters=receipts[key] or {}
            local age=E.Number(days) and math.max(0,30-days)*86400 or 0
            letters[#letters+1]={name=name,id=id,quantity=qty or stack,amount=bid,sent=mail.at-age}
            receipts[key]=letters
            mail.purchases=mail.purchases or {}
            mail.purchases[key]=#letters
        elseif temporary or kind=="seller" then
            -- A collected seller letter can remain visible with zero money.
            if temporary or money>0 or (E.Number(bid) and E.Number(deposit) and E.Number(cut) and bid+deposit>cut) then
                if not name or name=="" then mail.partial=true end
                local amount=money
                if temporary or money==0 then
                    if not E.Number(bid) or not E.Number(deposit) or not E.Number(cut) then return end
                    amount=bid+deposit-cut
                    if amount<=0 then return end
                end
                local unknown=not E.Number(count) or count<1
                if unknown then count=1;mail.partial=true end
                -- Identical sales have multiplicity. During delivery a pending
                -- and a payable copy may overlap; only count the excess copies.
                local key=table.concat({name or "",count,amount,bid or 0,buyout or 0},"\031")
                local sale=invoices[key]
                if not sale then
                    sale={name=name,count=count,unknown=unknown,bid=bid,buyout=buyout,amount=amount,temp=0,paid=0,collected=0}
                    invoices[key]=sale
                end
                -- AH letters expire after 30 days. Use age only to reject
                -- older evidence, never as the recorded time of sale.
                if E.Number(days) then
                    local sent=mail.at-math.max(0,30-days)*86400
                    sale.sent=math.min(sale.sent or sent,sent)
                end
                if temporary then sale.temp=sale.temp+1
                else
                    sale.paid=sale.paid+1
                    if money==0 then sale.collected=sale.collected+1 end
                end
                tracked=true
            end
        elseif not kind and not reply and not returned and cod==0 then
            if Subject(subject,AUCTION_WON_MAIL_SUBJECT) then
                buyerLoading=true
            elseif Subject(subject,AUCTION_EXPIRED_MAIL_SUBJECT) or Subject(subject,AUCTION_REMOVED_MAIL_SUBJECT) then
                if attachments and attachments>0 then
                    if attachments~=1 or money~=0 then return end
                    local _,id,_,n=GetInboxItem(i,1)
                    if not E.Number(id) or id==0 or not E.Number(n) or n==0 then return end
                    local label=Subject(subject,AUCTION_EXPIRED_MAIL_SUBJECT) and "Expired" or "Cancelled"
                    attachmentsByItem[#attachmentsByItem+1]={id=id,quantity=n,kind=label,at=mail.at}
                    mail.returns[id]=(mail.returns[id] or 0)+n
                    tracked=true
                end
            elseif Subject(subject,AUCTION_INVOICE_MAIL_SUBJECT) or Subject(subject,AUCTION_SOLD_MAIL_SUBJECT) then
                -- Do not open mail or mark it read to force invoice loading.
                if money>0 or Subject(subject,AUCTION_INVOICE_MAIL_SUBJECT) then return end
            end
        end
        if tracked and E.Number(days) then
            mail.expires=math.min(mail.expires or math.huge,mail.at+math.ceil(days*86400))
        end
    end
    for key,sale in pairs(invoices) do
        if sale.temp>0 and sale.paid>0 then mail.partial=true end
        sale.units=sale.count*math.max(sale.temp,sale.paid)
        if sale.temp>sale.paid then
            mail.temp=mail.temp or {}
            mail.temp[key]=sale.temp-sale.paid
            mail.delayed=(mail.delayed or 0)+mail.temp[key]*sale.amount
        end
        mail.pending=mail.pending+sale.amount*(math.max(sale.temp,sale.paid)-sale.collected)
        mail.units=mail.units or {}
        mail.units[key]=sale.units
    end
    -- Keep counts through a transient invoice gap without delaying other
    -- confirmed purchases or making an old letter look new on the next read.
    if buyerLoading and previous and previous.purchases then
        mail.purchases=mail.purchases or {}
        for key,n in pairs(previous.purchases) do
            mail.purchases[key]=math.max(mail.purchases[key] or 0,n)
        end
    end
    return mail,invoices,loaded,attachmentsByItem,receipts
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

-- Only reserve a possible overlap. A receipt without an auction ID
-- cannot delete or split a current listing.
local function PriceFits(a,sale)
    local price=a.ask or a.buyout or a.bid
    local bid=sale.bid
    if not price or not bid or bid<=0 or not (a.limit or a.quantity) then return false end
    return bid==price or bid==price*sale.count or (sale.buyout and sale.buyout>0 and price==sale.buyout)
        or bid*(a.limit or a.quantity)==price*sale.count
end

local function CheckSales(db,invoices,mail)
    local ah,previous=db.auctions,db.mail
    local names,units={},{}
    local unsettled
    local function Name(a)
        if not a.id then return a.name end
        if names[a.id]==nil then
            local name=C_Item.GetItemNameByID(a.id)
            names[a.id]=not issecretvalue(name) and name or false
        end
        return names[a.id]
    end
    for key,sale in pairs(invoices) do
        local before=previous and previous.units and previous.units[key] or 0
        local temp=previous and previous.temp and previous.temp[key] or 0
        local added=(sale.units-before)/sale.count
        local delivered=sale.paid-(before/sale.count-temp)
        if added>0 or delivered>0 then
            local matches={}
            local function Match(a)
                if a.kind~="Sold" or a.paid or sale.unknown or not sale.name then return end
                if (a.quantity and a.quantity~=sale.count) or (a.limit and a.limit<sale.count) then return end
                if a.invoiced and (temp==0 or delivered<=0) then return end
                if a.expires and a.expires>mail.at and sale.temp==0 and not a.invoiced then return end
                if not a.invoiced and sale.sent and sale.temp==0 and sale.sent+2<(a.expires or a.at) then return end
                if a.amount and a.amount~=sale.amount then return end
                if not a.amount and not PriceFits(a,sale) then return end
                if Name(a)==sale.name then matches[#matches+1]=a end
            end
            if not unsettled then
                unsettled={}
                for i=#E.transactions,1,-1 do
                    local a=E.transactions[i]
                    if a.at<mail.at-30*86400 then break end
                    if a.kind=="Sold" and not a.paid then
                        unsettled[#unsettled+1]=a
                    end
                end
            end
            for _,a in ipairs(unsettled) do Match(a) end
            local ambiguous=#matches>math.max(added,delivered)
            if ambiguous then
                mail.partial=true
            else
                for _,a in ipairs(matches) do
                    if not a.invoiced then added=added-1 end
                    a.invoiced,a.quantity,a.amount=true,sale.count,sale.amount
                    a.ask,a.limit,a.notice=nil,nil,nil
                    if delivered>0 then a.paid=true; delivered=delivered-1 end
                end
            end
            if added>0 and not ambiguous and sale.name and sale.name~="" then
                -- Seller invoices supply a name, not a unique item ID.
                for i=1,added do
                    Record({name=sale.name,quantity=not sale.unknown and sale.count or nil,kind="Sold",
                        at=mail.at,amount=sale.amount,invoiced=true,paid=i<=delivered or nil})
                end
            end
            if added>0 and ah and not sale.unknown and (not sale.sent or sale.sent+2>=ah.at) then
                local possible={}
                for _,a in ipairs(ah.rows) do
                    if PriceFits(a,sale) and Name(a)==sale.name then possible[a.id]=true end
                end
                for id in pairs(possible) do units[id]=(units[id] or 0)+added*sale.count end
            end
        end
    end
    if ah then Reserve(ah,units) end
end

function E.ReconcileInbox(db,opening)
    local mail,invoices,loaded,attachments,receipts=ReadInbox(db.mail)
    if not mail or (opening and loaded==0) then
        db.mailIncomplete=true
        return
    end
    local ah=db.auctions
    local units={}
    for id,n in pairs(mail.returns) do
        units[id]=n-(db.mail and db.mail.returns[id] or 0)
    end
    for _,a in ipairs(attachments) do
        local n=units[a.id]
        if n>=a.quantity then
            local found
            if db.returning then
                for key,r in pairs(db.returning) do
                    if r.id==a.id and r.quantity==a.quantity and
                        ((r.kind=="expired" and a.kind=="Expired") or (r.kind=="cancelled" and a.kind=="Cancelled")) then
                        db.returning[key]=nil
                        found=true
                        break
                    end
                end
            end
            if not found then Record(a) end
            units[a.id]=n-a.quantity
            if not found and ah then Reserve(ah,{[a.id]=a.quantity}) end
        end
    end
    -- A complete inbox supersedes transit estimates, even when empty.
    db.returning=nil
    if next(receipts) then CheckBuys(db.mail,mail,receipts) end
    if next(invoices) then CheckSales(db,invoices,mail) end
    for i=#sales,1,-1 do
        local a=sales[i]
        if a.paid or (a.invoiced and not mail.temp) then
            a.current=nil
            table.remove(sales,i)
        end
    end
    db.mail=mail
    db.mailIncomplete=nil
end
