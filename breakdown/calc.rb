class O
  attr_reader :id, :status, :total, :name
  def initialize(id, status, total, name)
    @id = id; @status = status; @total = total; @name = name
  end
end
def t; Process.clock_gettime(Process::CLOCK_MONOTONIC); end
def fib(n); n < 2 ? n : fib(n - 1) + fib(n - 2); end
def loop_sum(n)
  s = 0; i = 0
  while i < n
    s = (s * 31 + i) % 1000003
    i += 1
  end
  s
end
# 50件のモデル → Hash → JSON文字列
def render(k)
  os = []
  i = 0
  while i < 50
    os.push(O.new(i + k, "pending", i * 100, "Customer " + (i + k).to_s)); i += 1
  end
  hs = os.map { |o| { "id" => o.id.to_s, "status" => o.status, "total" => o.total.to_s, "name" => o.name } }
  out = String.new("[")
  hs.each { |h|
    out << "," if out.length > 1
    out << "{"
    first = true
    h.each { |a, b| out << "," if !first; first = false; out << "\"" << a << "\":\"" << b << "\"" }
    out << "}"
  }
  out << "]"
  out.length
end
fib(30); loop_sum(10_000_000); i = 0; while i < 3000; render(i); i += 1; end
a = t; x = fib(38); b = t; puts "fib38 #{((b - a) * 1000).round(1)} ms #{x}"
a = t; x = loop_sum(200_000_000); b = t; puts "loop200M #{((b - a) * 1000).round(1)} ms #{x}"
a = t; x = 0; i = 0
while i < 20000; x += render(i); i += 1; end
b = t; puts "render50 #{((b - a) * 1000000 / 20000).round(2)} us/op #{x}"
