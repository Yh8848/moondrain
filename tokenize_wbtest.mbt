///|
test "split whitespace and preserve Unicode fields" {
  assert_eq(tokenize("  日志\t🚀 ready\r\n"), ["日志", "🚀", "ready"])
  assert_eq(tokenize(" \t\r\n"), [])
}
