///|
test "network parameter values and types survive learning matching and restore" {
  let engine = @moondrain.Engine::new(mask_profile=2).unwrap()
  let created = engine.learn_event("peer [fe80::1%eth0]:443 ready").unwrap()
  assert_eq(created.parameters[0].value, "[fe80::1%eth0]:443")
  assert_eq(created.parameters[0].kind, "ipv6_endpoint")
  let restored = @moondrain.Engine::restore(engine.snapshot())
  let matched = restored
    .match_line("peer [::ffff:192.0.2.2]:8080 ready")
    .unwrap()
  assert_eq(matched.cluster.id, created.cluster.id)
  assert_eq(matched.parameters[0].value, "[::ffff:192.0.2.2]:8080")
  assert_true(restored.match_line("peer [::1]:99999 ready") is None)
}
