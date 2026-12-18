///|
// Strict matches can be checked by scanning every template independently of
// the prefix tree and its overflow branches.
fn exhaustive_match(engine : Engine, input : Array[Token]) -> Int32? {
  let mut best : Int32? = None
  let mut most_constraints = -1
  for id, cluster in engine.clusters {
    if cluster.tokens.length() != input.length() {
      continue
    }
    let mut constraints = 0
    let mut matches = true
    for index, token in cluster.tokens {
      if token != Any {
        constraints += 1
        if token != input[index] {
          matches = false
        }
      }
    }
    if matches &&
      (
        constraints > most_constraints ||
        (constraints == most_constraints && id < best.unwrap_or(2147483647))
      ) {
      best = Some(id)
      most_constraints = constraints
    }
  }
  best
}

///|
fn verify_routes(
  node : Route,
  length : Int32,
  depth : Int32,
  path : Array[String],
  engine : Engine,
  indexed : Map[Int32, Bool],
) -> Unit raise {
  assert_true(node.children.length() <= engine.max_children)
  if path.length() == depth {
    assert_true(node.children.is_empty())
    assert_true(!node.clusters.is_empty())
    for id, cluster in node.clusters {
      assert_true(!indexed.contains(id))
      assert_true(engine.clusters.contains(id))
      assert_eq(cluster.tokens.length(), length)
      assert_eq(cluster.path, path)
      indexed[id] = true
    }
  } else {
    assert_true(node.clusters.is_empty())
    assert_true(!node.children.is_empty())
    for key, child in node.children {
      path.push(key)
      verify_routes(child, length, depth, path, engine, indexed)
      ignore(path.pop())
    }
  }
}

///|
test "bounded tree and restored lookup agree with exhaustive matching" {
  let settings = { ..Settings::default(), protected_positions: [3], }
  for
    (depth, max_children, capacity) in [
      (0, 1, 7),
      (1, 2, 4),
      (2, 3, 16),
      (4, 8, 32),
    ] {
    let engine = Engine::new(
      depth~,
      max_children~,
      capacity~,
      settings~,
      threshold=0.5,
      mask_profile=2,
    ).unwrap()
    let mut restored = Engine::restore(engine.snapshot())
    let hosts = ["api", "billing", "cache", "db", "edge", "gateway", "worker"]
    let actions = ["ready", "failed", "retry"]
    let mut seed = 291U
    for step in 0..<600 {
      seed = seed * 1664525U + 1013904223U
      let host = hosts[((seed >> 4) % 7U).reinterpret_as_int()]
      let action = actions[((seed >> 12) % 3U).reinterpret_as_int()]
      let lane = (seed >> 21) % 5U
      let line = if seed % 8U == 0U {
        "\{host} \{action}"
      } else {
        "\{host} request \{seed % 1000U} lane\{lane} \{action}"
      }
      let query = "\{hosts[step % 7]} request 999 lane\{step % 5} \{actions[step % 3]}"
      let learned = engine.learn(line).unwrap()
      let resumed = restored.learn(line).unwrap()
      assert_eq(
        (learned.id, learned.count, learned.template),
        (resumed.id, resumed.count, resumed.template),
      )
      for text in [line, query, "peer [fe80::1%eth0]:443 ready"] {
        let expected = exhaustive_match(
          engine,
          engine.masked(engine.words(text).unwrap()),
        )
        assert_eq(
          engine.match_line(text).map(fn(event) { event.cluster.id }),
          expected,
        )
        assert_eq(
          restored.match_line(text).map(fn(event) { event.cluster.id }),
          expected,
        )
      }
      if step % 11 == 0 {
        let indexed = Map([])
        for length, root in engine.roots {
          verify_routes(
            root,
            length,
            engine.route_depth(length),
            [],
            engine,
            indexed,
          )
        }
        assert_eq(indexed.length(), engine.clusters.length())
      }
      if step % 29 == 0 {
        let checkpoint = engine.snapshot().stringify()
        assert_eq(restored.snapshot().stringify(), checkpoint)
        restored = Engine::restore(@json.parse(checkpoint))
      }
    }
  }
}
