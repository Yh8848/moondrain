///|
test "mask only standalone valid IPv4 addresses" {
  let engine = @moondrain.Engine::new(threshold=1.0).unwrap()
  let created = engine.learn("Connected to 192.0.2.10").unwrap()
  assert_eq(created.template, "Connected to <*>")
  let matched = engine.match_line("Connected to 203.0.113.255").unwrap()
  assert_eq(matched.parameters[0].value, "203.0.113.255")
  for invalid in ["256.0.2.1", "1..2.3", "01.2.3.4", "1.2.3.4.", "1.2.3.4:80"] {
    assert_true(engine.match_line("Connected to " + invalid) is None)
  }
}
