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
