///|
test "mask signed integers but preserve identifiers and literal wildcard text" {
  assert_true(mask("-09") == Number)
  assert_true(mask("+0") == Number)
  assert_true(mask("+") == Literal("+"))
  assert_true(mask("v2") == Literal("v2"))
  assert_true(mask("<*>") == Literal("<*>"))
}
