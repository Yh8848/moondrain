///|
test "learn order logs and extract original numeric fields in order" {
  let engine = @moondrain.Engine::new().unwrap()
  let first = engine
    .learn_event("User 1024 completed order 8301 in 125 ms")
    .unwrap()
  let second = engine
    .learn_event("User 2048 completed order 9302 in 238 ms")
    .unwrap()
  let third = engine
    .learn_event("User 4096 completed order 7612 in 162 ms")
    .unwrap()
  assert_eq(first.cluster.id, third.cluster.id)
  assert_eq(second.cluster.id, third.cluster.id)
  assert_eq(third.cluster.template, "User <*> completed order <*> in <*> ms")
  assert_eq(third.cluster.count, 3)
  assert_eq(third.parameters.map(fn(p) { p.index }), [1, 4, 6])
  assert_eq(third.parameters.map(fn(p) { p.value }), ["4096", "7612", "162"])
}

///|
test "preserve literal wildcard and capture generalized word" {
  let engine = @moondrain.Engine::new().unwrap()
  ignore(engine.learn_event("node <*> connected to alpha"))
  let result = engine.learn_event("node <*> connected to beta").unwrap()
  assert_eq(result.parameters.length(), 1)
  assert_eq(result.parameters[0].value, "beta")
}
