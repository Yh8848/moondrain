///|
test "lightweight training and matching preserve full API behavior" {
  let full = @moondrain.Engine::new(capacity=2, depth=0).unwrap()
  let lean = @moondrain.Engine::new(capacity=2, depth=0).unwrap()
  for
    line in [
      "", "User 10 logged in", "User 20 logged in", "service alpha ready now", "service beta ready now",
      "new event", "User 30 logged in",
    ] {
    assert_eq(full.learn_event(line) is Some(_), lean.observe(line))
    assert_eq(full.snapshot().stringify(), lean.snapshot().stringify())
    let before = lean.snapshot().stringify()
    for query in [line, "unfamiliar log message"] {
      assert_eq(full.match_line(query) is Some(_), lean.contains(query))
    }
    assert_eq(lean.snapshot().stringify(), before)
  }
}

///|
test "lightweight APIs reject limits and blank lines without changing state" {
  let settings = { ..@moondrain.Settings::default(), max_line_length: 8, }
  let engine = @moondrain.Engine::new(settings~).unwrap()
  assert_true(engine.observe("ready"))
  let before = engine.snapshot().stringify()
  for line in ["", " \t", "line longer than eight"] {
    assert_true(!engine.observe(line))
    assert_true(!engine.contains(line))
    assert_eq(engine.snapshot().stringify(), before)
  }
}
