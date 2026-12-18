-- Run with Lua 5.1 from tools/companion. Only the data functions are used.
local ns = {}
for _, file in ipairs({"Core", "Prices"}) do
    assert(loadfile("../../NativeEconomy/"..file..".lua"))("NativeEconomy", ns)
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
NativeEconomyCharacterDB = {localScans={[market]=scans}}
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

-- Missing online rows must not mask a local low. Hourly collisions use
-- the local observation, including a confirmed absence of listings.
local other = "US / normal / alliance"
local localData = {
    days={{at=day-86400,prices={[65]=9}},{at=day,prices={}}},
    hours={{at=now-300,prices={[65]=5}},{at=now-30,prices={}}},
}
NativeEconomyCharacterDB.localScans[other] = localData
ns.data = {version=1,market=other,updated=now,current={[65]=77},
    days={day-2*86400,day-86400,day},daily={[65]="5,10,7"},
    hours={now-400,now-300,now-30},hourly={[65]="4,8,2"}}
assert(E.ResolvePrices(other) and E.Price(65)==77)
local daily=E.History(65,false,7)
assert(#daily==3 and daily[1].price==5 and daily[2].price==9 and daily[3].price==7)
local hourly=E.History(65,true,1)
assert(#hourly==3 and hourly[1].price==4 and hourly[2].price==5 and hourly[3].price==false)
now=now+86400-300
assert(#E.History(65,true,1)==2)
assert(E.ResolvePrices(market) and E.Price(65)==20)
