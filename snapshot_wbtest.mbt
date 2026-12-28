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
  let incompatible = saved.replace(old="\"version\":3", new="\"version\":5")
  let result = Ok(Engine::restore(@json.parse(incompatible))) catch {
    err => Err(err)
  }
  assert_true(result is Err(UnsupportedVersion(5)))
  let malformed = Ok(Engine::restore(@json.parse("{}"))) catch {
    err => Err(err)
  }
  assert_true(malformed is Err(_))
}

///|
test "compact routes preserve overflow and continuation without mutating the tree" {
  let prefix = "x".repeat(1024)
  let engine = Engine::new(depth=1, max_children=2, threshold=1.0, capacity=2).unwrap()
  ignore(engine.learn(prefix + " ready"))
  ignore(engine.learn("other ready"))
  let saved = engine.snapshot().stringify()
  assert_true(saved.contains("\"version\":4"))
  assert_true(saved.contains("\"path\":[\":\"]"))
  assert_true(saved.contains("\"path\":[\"\"]"))
  assert_true(engine.match_line(prefix + " ready") is Some(_))
  let restored = Engine::restore(@json.parse(saved))
  assert_eq(restored.snapshot().stringify(), saved)
  for line in ["other ready", "new ready", prefix + " ready"] {
    assert_eq(engine.learn(line).unwrap().id, restored.learn(line).unwrap().id)
    assert_eq(engine.snapshot().stringify(), restored.snapshot().stringify())
  }
  for
    bad in [
      saved.replace(old="\"version\":4", new="\"version\":3"),
      saved.replace(old="\"Literal\",\"" + prefix + "\"", new="\"Any\""),
    ] {
    let accepted = try {
      ignore(Engine::restore(@json.parse(bad)))
      true
    } catch {
      _ => false
    }
    assert_false(accepted)
  }
}
