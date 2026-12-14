///|
test "mask UUIDs, decimals, and colon-hex IPv6" {
  assert_true(mask("550e8400-e29b-41d4-a716-446655440000") == Uuid)
  assert_true(mask("-0.08") == Decimal)
  assert_true(mask("2001:db8::5") == IPv6)
  assert_true(mask("::") == IPv6)
  assert_true(mask("2001:db8:0:0:0:0:0:5") == IPv6)
  for
    invalid in [
      "2001:::5", "2001::5::", ":1:2:3:4:5:6:7", "1:2:3:4:5:6:7:8:", "-.8", "1.2.3",
    ] {
    assert_true(mask(invalid) == Literal(invalid))
  }
}
