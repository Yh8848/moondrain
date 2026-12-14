///|
test "overflow branches remain searchable after training and generalization" {
  let engine = @moondrain.Engine::new(depth=1, max_children=2).unwrap()
  ignore(engine.learn("alpha task completed now"))
  let overflow = engine.learn("beta connection reset unexpectedly").unwrap()
  let generalized = engine.learn("gamma connection reset unexpectedly").unwrap()
  assert_eq(generalized.id, overflow.id)
  assert_eq(generalized.template, "<*> connection reset unexpectedly")
  assert_eq(
    engine.match_line("delta connection reset unexpectedly").unwrap().cluster.id,
    overflow.id,
  )
}

///|
test "capacity evicts least recently trained template and prunes routes" {
  let engine = @moondrain.Engine::new(capacity=2).unwrap()
  ignore(engine.learn("alpha ready"))
  ignore(engine.learn("beta ready"))
  ignore(engine.learn("alpha ready"))
  ignore(engine.match_line("beta ready"))
  assert_eq(engine.learn("gamma ready").unwrap().id, 3)
  assert_true(engine.match_line("beta ready") is None)
  assert_true(engine.match_line("alpha ready") is Some(_))
  assert_eq(engine.learn("beta ready").unwrap().id, 4)
  assert_eq(engine.summaries().length(), 2)
}
