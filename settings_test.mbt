///|
test "protected status codes remain distinct even below similarity threshold" {
  let settings = { ..@moondrain.Settings::default(), protected_positions: [3], }
  let engine = @moondrain.Engine::new(threshold=0.5, depth=1, settings~).unwrap()
  let success = engine.learn("HTTP GET /users 200").unwrap()
  let failure = engine.learn("HTTP GET /users 500").unwrap()
  assert_true(success.id != failure.id)
  assert_eq(success.template, "HTTP GET /users 200")
  let restored = @moondrain.Engine::restore(engine.snapshot())
  assert_eq(
    restored.match_line("HTTP GET /users 500").unwrap().cluster.id,
    failure.id,
  )
}

///|
test "ordered prefix suffix masks and custom delimiters round trip" {
  let settings = {
    ..@moondrain.Settings::default(),
    delimiters: "=",
    rules: [{ name: "request", prefix: "REQ-", suffix: "", }],
  }
  let engine = @moondrain.Engine::new(settings~).unwrap()
  let result = engine.learn_event("request=REQ-alpha done").unwrap()
  assert_eq(result.parameters[0].value, "REQ-alpha")
  assert_eq(result.parameters[0].kind, "request")
  let restored = @moondrain.Engine::restore(engine.snapshot())
  assert_eq(
    restored.match_line("request=REQ-beta done").unwrap().cluster.id,
    result.cluster.id,
  )
}

///|
test "resource rejection leaves snapshot unchanged" {
  let settings = {
    ..@moondrain.Settings::default(),
    max_line_length: 10,
    max_tokens: 2,
    max_token_length: 4,
  }
  let engine = @moondrain.Engine::new(settings~).unwrap()
  let before = engine.snapshot().stringify()
  for line in ["12345678901", "a b c", "abcde"] {
    assert_true(engine.learn(line) is None)
    assert_true(engine.match_line(line) is None)
    assert_eq(engine.snapshot().stringify(), before)
  }
}
