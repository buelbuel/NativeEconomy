package main

import (
	"encoding/json"
	"strings"
	"testing"
)

func TestDailyAndMissing(t *testing.T) {
	var r historyResponse
	if err := json.Unmarshal([]byte("{\"days\":[86400,172800],\"fields\":[\"qty\",\"minp\"],\"items\":{\"42\":[null,[3,123]]}}"), &r); err != nil {
		t.Fatal(err)
	}
	v, err := dailyPrices(r)
	if err != nil || numbers(v[42]) != "0,123" {
		t.Fatalf("%v %v", v, err)
	}
}
func TestCurrentPlainOnly(t *testing.T) {
	var r itemsResponse
	if err := json.Unmarshal([]byte("{\"fields\":[\"bkey\",\"minp\",\"id\"],\"rows\":[[\"\",100,42],[\"bonus\",1,42],[\"\",90,42]]}"), &r); err != nil {
		t.Fatal(err)
	}
	v, err := currentPrices(r)
	if err != nil || v[42] != 90 {
		t.Fatalf("%v %v", v, err)
	}
}
func TestHourlyAndLua(t *testing.T) {
	c := cache{}
	addSnapshot(&c, snapshot{TS: 86400, Prices: map[int]int64{42: 200}})
	addSnapshot(&c, snapshot{TS: 90000, Prices: map[int]int64{43: 300}})
	addSnapshot(&c, snapshot{TS: 90000, Prices: map[int]int64{43: 400}})
	stamps, values := hourlyPrices(c)
	if len(stamps) != 2 || numbers(values[42]) != "200,0" || numbers(values[43]) != "0,400" {
		t.Fatalf("%v %v", stamps, values)
	}
	data := string(luaData("EU / normal / horde", 90000, []int64{86400}, stamps, map[int][]int64{42: {200}}, values, map[int]int64{43: 400}))
	if !strings.Contains(data, "[42]=\"200,0\",") || !strings.Contains(data, "[43]=400,") {
		t.Fatal(data)
	}
}
