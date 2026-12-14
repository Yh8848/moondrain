///|
fn assert_links(engine : Engine) -> Unit raise {
  assert_eq(engine.lru.length(), engine.clusters.length())
  let mut current = engine.oldest
  let mut previous = None
  let mut count = 0
  while current is Some(id) {
    let links = engine.lru[id]
    assert_true(links.previous == previous)
    assert_true(engine.clusters.contains(id))
    previous = current
    current = links.next
    count += 1
    assert_true(count <= engine.capacity)
  }
  assert_eq(count, engine.clusters.length())
  assert_true(previous == engine.newest)
}

///|
test "seeded churn preserves LRU links and checkpoint decisions" {
  for capacity in [1, 2, 8, 32] {
    let engine = Engine::new(capacity~, threshold=1.0).unwrap()
    let mut restored = Engine::restore(engine.snapshot())
    let mut seed = 17U
    for step in 0..<2000 {
      seed = seed * 1664525U + 1013904223U
      let key = (seed % 71U).reinterpret_as_int()
      let line = "service\{key} online"
      assert_eq(
        engine.learn(line).unwrap().id,
        restored.learn(line).unwrap().id,
      )
      assert_links(engine)
      assert_true(engine.clusters.length() <= capacity)
      if step % 37 == 0 {
        let before = engine.snapshot().stringify()
        ignore(engine.match_line(line))
        assert_eq(engine.snapshot().stringify(), before)
        restored = Engine::restore(engine.snapshot())
        assert_eq(restored.snapshot().stringify(), before)
        assert_links(restored)
      }
    }
  }
}

///|
test "exhausted identifier and clock reject training without mutation" {
  let engine = Engine::new().unwrap()
  ignore(engine.learn("ready"))
  engine.next_id = 2147483647
  let before = engine.snapshot().stringify()
  assert_true(engine.learn("new") is None)
  assert_eq(engine.snapshot().stringify(), before)
  engine.next_id = 2
  engine.clock = 9223372036854775807L
  let before_clock = engine.snapshot().stringify()
  assert_true(engine.learn("ready") is None)
  assert_eq(engine.snapshot().stringify(), before_clock)
}
