///|
test "training includes the threshold and breaks ties by earliest cluster" {
  let engine = @moondrain.Engine::new(threshold=0.75).unwrap()
  let first = engine.learn("a b c d").unwrap()
  let second = engine.learn("a b x y").unwrap()
  let tie = engine.learn("a b c y").unwrap()
  assert_eq(first.id, 1)
  assert_eq(second.id, 2)
  assert_eq(tie.id, first.id)
  assert_eq(tie.template, "a b c <*>")
  assert_eq(tie.count, 2)
}

///|
test "strict matching accepts generalized words and rejects changed constants" {
  let engine = @moondrain.Engine::new(threshold=0.75, depth=1).unwrap()
  ignore(engine.learn("node a online now"))
  let general = engine.learn("node b online now").unwrap()
  let matched = engine.match_line("node c online now").unwrap()
  assert_eq(matched.cluster.id, general.id)
  assert_eq(matched.parameters[0].value, "c")
  assert_true(engine.match_line("node c offline now") is None)
}
