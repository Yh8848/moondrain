///|
test "training events expose creation generalization matches and eviction" {
  let engine = @moondrain.Engine::new(capacity=1, depth=0).unwrap()
  assert_eq(engine.update("service alpha online now").unwrap().kind, "created")
  let changed = engine.update("service beta online now").unwrap()
  assert_eq(changed.kind, "updated")
  assert_eq(changed.previous_template, "service alpha online now")
  assert_eq(changed.event.cluster.template, "service <*> online now")
  assert_eq(engine.update("service beta online now").unwrap().kind, "matched")
  assert_eq(engine.update("completely different log").unwrap().evicted_id, 1)
  assert_true(engine.update(" ") is None)
}

///|
test "a change in type constraints is observable even when the template looks identical" {
  let engine = @moondrain.Engine::new(threshold=0.5).unwrap()
  let initial = engine.update("svc 1 ok").unwrap()
  assert_eq(initial.event.parameters[0].kind, "integer")
  assert_true(engine.match_line("svc abc ok") is None)
  let change = engine.update("svc 1.5 ok").unwrap()
  assert_eq(change.kind, "updated")
  assert_eq(change.previous_template, change.event.cluster.template)
  assert_eq(change.event.parameters[0].kind, "wildcard")
  let restored = @moondrain.Engine::restore(engine.snapshot())
  assert_true(restored.match_line("svc abc ok") is Some(_))
  assert_eq(restored.update("svc abc ok").unwrap().kind, "matched")
}
