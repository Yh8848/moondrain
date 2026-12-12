///|
test "match a new version without changing counts or creating clusters" {
  let engine = @moondrain.Engine::new(threshold=0.9).unwrap()
  let old = engine.learn("User 101 login successful").unwrap()
  let known = engine.match_line("User 203 login successful").unwrap()
  assert_eq(known.cluster.id, old.id)
  assert_eq(known.parameters[0].value, "203")
  assert_true(engine.match_line("User 204 login failed") is None)
  assert_true(engine.match_line("User root login successful") is None)
  assert_true(engine.match_line(" ") is None)
  assert_eq(engine.learn("User 205 login successful").unwrap().count, 2)
  assert_eq(engine.learn("User 204 login failed").unwrap().id, 2)
}
