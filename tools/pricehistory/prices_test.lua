-- Run with Lua 5.1 from tools/pricehistory. Only the data functions are used.
local ns = {}
for _, file in ipairs({"Economy", "Scanner"}) do
    assert(loadfile("../../NativeUI_PriceHistory/"..file..".lua"))("NativeUI_PriceHistory", ns)
end
local E, market = ns.economy, "EU / normal / horde"
local now = 1800000000
time = function() return now end
local day = math.floor(now / 86400) * 86400
local scans = {
    hours = {{at=now-60, prices={[65]=5, [66]=4}}},
    days = {
        {at=day-86400, blocks={[1]=",11:13,1:80,"}},
        {at=day, prices={[65]=40}},
    },
}
NativeUIPriceEconomyDB = {localScans={[market]=scans}}
ns.data = {
    version=1, market=market, updated=now, current={[65]=100},
    days={day-86400, day}, daily={[65]="70,0"},
}

assert(E.ResolvePrices(market))
assert(E.Price(65)==100 and E.Price(66)==nil) -- never fill gaps from an older snapshot
local points = E.History(65, false, 7)
assert(points[1].price==70 and points[2].price==40)
assert(E.History(65, false, 7)==points and E.Median7(65)==55)
assert(E.History(75, false, 7)[1].price==13)
assert(E.History(66, false, 7)[1].price==false)
assert(E.Money(0)~=E.Money(nil))

scans.hours[2] = {at=now, prices={[65]=20}}
scans.days[2].prices[65] = 20
assert(E.ResolvePrices(market)) -- local wins a timestamp tie
assert(E.Price(65)==20 and E.History(65, false, 7)[2].price==20)
assert(E.Median7(65)==45)
assert(not E.ResolvePrices(market))
