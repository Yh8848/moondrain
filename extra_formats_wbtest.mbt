///|
test "recognize bounded numeric hardware and timestamp formats" {
  for
    (text, kind) in [
      ("1.25e-3", "scientific"),
      ("2E+10", "scientific"),
      ("0x7ffA", "hex"),
      ("AA:00:11:22:33:44", "mac"),
      ("2024-02-29T23:59:59Z", "timestamp"),
    ] {
    assert_true(mask(text) == Custom(kind))
  }
  for
    text in [
      "1e", "e2", "0x", "0x7fg", "AA:00-11:22:33:44", "2023-02-29T00:00:00Z", "2024-04-31T00:00:00Z",
      "2024-13-01T00:00:00Z", "2024-01-01T24:00:00Z", "2024-01-01T00:60:00Z", "2024-01-01T00:00:60Z",
    ] {
    assert_true(mask(text) == Literal(text))
  }
}
