package main
import ("fmt";"strconv";"strings";"time")
type O struct{ id int; status string; total int; name string }
func fib(n int) int { if n < 2 { return n }; return fib(n-1) + fib(n-2) }
func loopSum(n int) int { s := 0; for i := 0; i < n; i++ { s = (s*31 + i) % 1000003 }; return s }
// Rubyと同じ手順（構造体→map→文字列）
func renderMap(k int) int {
	var os []*O
	for i := 0; i < 50; i++ { os = append(os, &O{i + k, "pending", i * 100, "Customer " + strconv.Itoa(i+k)}) }
	var hs []map[string]string
	for _, o := range os { hs = append(hs, map[string]string{"id": strconv.Itoa(o.id), "status": o.status, "total": strconv.Itoa(o.total), "name": o.name}) }
	var b strings.Builder; b.WriteString("[")
	for _, h := range hs { if b.Len() > 1 { b.WriteString(",") }; b.WriteString("{"); f := true
		for a, v := range h { if !f { b.WriteString(",") }; f = false; b.WriteString("\""); b.WriteString(a); b.WriteString("\":\""); b.WriteString(v); b.WriteString("\"") }
		b.WriteString("}") }
	b.WriteString("]"); return b.Len()
}
func main() {
	fib(30); loopSum(10_000_000); for i := 0; i < 3000; i++ { renderMap(i) }
	a := time.Now(); x := fib(38); fmt.Printf("fib38 %.1f ms %d\n", float64(time.Since(a).Microseconds())/1000, x)
	a = time.Now(); x = loopSum(200_000_000); fmt.Printf("loop200M %.1f ms %d\n", float64(time.Since(a).Microseconds())/1000, x)
	a = time.Now(); x = 0; for i := 0; i < 20000; i++ { x += renderMap(i) }
	fmt.Printf("render50 %.2f us/op %d\n", float64(time.Since(a).Nanoseconds())/1000/20000, x)
}
