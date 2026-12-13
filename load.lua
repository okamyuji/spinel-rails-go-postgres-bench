local sc = os.getenv("SC")
local tid = 0
function setup(t) tid = tid + 1; t:set("id", tid) end
function init(args) math.randomseed(os.time() * 100 + id) end
local R = math.random
local json = { ["Content-Type"] = "application/json" }
local st = { "pending", "paid", "shipped", "cancelled" }
local f = {}
f.product = function() return wrk.format("GET", "/products/" .. R(1, 1000)) end
f.detail = function() return wrk.format("GET", "/orders/" .. R(1, 200000)) end
f.list = function() return wrk.format("GET", "/orders?status=" .. st[R(1, 4)] .. "&page=" .. R(1, 10)) end
f.report = function()
  local m, d = R(1, 11), R(1, 20)
  return wrk.format("GET", string.format("/reports/daily_sales?from=2026-%02d-%02d&to=2026-%02d-%02d", m, d, m, d + 6))
end
f.create = function()
  return wrk.format("POST", "/orders", json, string.format('{"customer_id":%d,"product_a":%d,"product_b":%d,"quantity":%d}', R(1, 10000), R(1, 1000), R(1, 1000), R(1, 5)))
end
f.mixed = function()
  local x = R(1, 100)
  if x <= 40 then return f.detail() elseif x <= 70 then return f.list() elseif x <= 85 then return f.product() elseif x <= 95 then return f.create() else return f.report() end
end
request = f[sc]
function done(s, l, r)
  local e = s.errors
  io.write(string.format("RES %d %.1f %.3f %.3f %.3f %d\n", s.requests, s.requests / (s.duration / 1e6), l:percentile(50) / 1000, l:percentile(95) / 1000, l:percentile(99) / 1000, e.connect + e.read + e.write + e.status + e.timeout))
end
