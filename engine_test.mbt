///|
test "streaming learning generalizes words and keeps a stable ID" {
  let engine = @moondrain.Engine::new().unwrap()
  let first = engine.learn("Service started on alpha").unwrap()
  let second = engine.learn("Service started on beta").unwrap()
  assert_eq(first.template, "Service started on alpha")
  assert_eq(second.template, "Service started on <*>")
  assert_eq(first.id, second.id)
  assert_eq(second.count, 2)
}

///|
test "blank lines and different token counts" {
  let engine = @moondrain.Engine::new().unwrap()
  assert_true(engine.learn(" ") is None)
  assert_eq(engine.learn("ready").unwrap().id, 1)
  assert_eq(engine.learn("service ready").unwrap().id, 2)
  assert_true(@moondrain.Engine::new(threshold=0.0) is None)
}

///|
test "high threshold distinguishes failed and successful events" {
  let engine = @moondrain.Engine::new(threshold=0.9).unwrap()
  let success = engine.learn("User 1024 login successful").unwrap()
  let failed = engine.learn("User 2048 login failed").unwrap()
  assert_true(success.id != failed.id)
}
