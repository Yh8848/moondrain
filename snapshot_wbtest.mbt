///|
test "restore reproduces pending eviction and overflow decisions" {
  let first = Engine::new(capacity=2, max_children=2).unwrap()
  ignore(first.learn("alpha server started"))
  ignore(first.learn("beta server stopped"))
  ignore(first.learn("beta server stopped"))
  let saved = first.snapshot().stringify()
  let restored = Engine::restore(@json.parse(saved))
  ignore(restored.match_line("beta server stopped"))
  assert_eq(restored.snapshot().stringify(), saved)
  for line in ["gamma disk ready", "beta server stopped", "delta former event"] {
    assert_eq(first.learn(line).unwrap().id, restored.learn(line).unwrap().id)
    assert_eq(first.snapshot().stringify(), restored.snapshot().stringify())
  }
}

///|
test "reject model versions from newer writers and malformed snapshots" {
  let engine = Engine::new().unwrap()
  let saved = engine.snapshot().stringify()
  let incompatible = saved.replace(old="\"version\":2", new="\"version\":3")
  let result = Ok(Engine::restore(@json.parse(incompatible))) catch {
    err => Err(err)
  }
  assert_true(result is Err(UnsupportedVersion(3)))
  let malformed = Ok(Engine::restore(@json.parse("{}"))) catch {
    err => Err(err)
  }
  assert_true(malformed is Err(_))
}
