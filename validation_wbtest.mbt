///|
fn rejects(model : Snapshot) -> Bool {
  try {
    ignore(Engine::restore(@json.ToJson::to_json(model)))
    false
  } catch {
    _ => true
  }
}

///|
test "restore checks masks against profile and configured names" {
  let engine = Engine::new(mask_profile=2).unwrap()
  ignore(engine.learn("peer [::1]:80 ready"))
  let model : Snapshot = @json.from_json(engine.snapshot())
  assert_false(rejects(model))
  assert_true(rejects({ ..model, mask_profile: 1, }))
  assert_true(rejects({ ..model, version: 2, }))
  let disabled = { ..model.settings, builtin_masks: false, }
  assert_true(rejects({ ..model, settings: disabled, }))
  let cluster = model.clusters[0]
  for token in [Number, Decimal, IPv4, IPv6, Uuid, Custom("hex")] {
    let changed = {
      ..cluster,
      tokens: [Literal("peer"), token, Literal("ready")],
    }
    let sample = { ..model, clusters: [changed], }
    assert_false(rejects(sample))
    assert_true(rejects({ ..sample, settings: disabled, }))
  }
  let plain = Engine::new(mask_profile=1).unwrap()
  ignore(plain.learn("peer [::1]:80 ready"))
  let old : Snapshot = @json.from_json(plain.snapshot())
  assert_false(rejects(old))
  assert_true(rejects({ ..old, mask_profile: 2, }))
}

///|
test "custom rules need distinct names and survive with builtins disabled" {
  let settings = {
    ..Settings::default(),
    builtin_masks: false,
    rules: [{ name: "order_id", prefix: "ID-", suffix: "", }],
  }
  for
    name in [
      "integer", "decimal", "ipv4", "ipv6", "uuid", "wildcard", "hex", "scientific",
      "mac", "timestamp", "ipv4_endpoint", "ipv6_endpoint",
    ] {
    let invalid = { ..settings, rules: [{ ..settings.rules[0], name, }], }
    assert_true(Engine::new(settings=invalid) is None)
  }
  let engine = Engine::new(settings~, mask_profile=0).unwrap()
  ignore(engine.learn("job ID-AA started"))
  let saved : Snapshot = @json.from_json(engine.snapshot())
  assert_false(rejects(saved))
  assert_true(rejects({ ..saved, settings: { ..settings, rules: [], }, }))
  let restored = Engine::restore(engine.snapshot())
  assert_eq(restored.learn("job ID-BB started").unwrap().count, 2)
}

///|
test "model validator rejects invalid metadata settings and routes" {
  let engine = Engine::new().unwrap()
  ignore(engine.learn("alpha server ready"))
  let original : Snapshot = @json.from_json(engine.snapshot())
  let cluster = original.clusters[0]
  for
    model in [
      { ..original, next_id: 0, },
      { ..original, clusters: [], },
      { ..original, clock: 2L, },
      { ..original, clock: 2L, clusters: [{ ..cluster, touched: 2L, }], },
      {
        ..original,
        capacity: 1,
        next_id: 3,
        clock: 2L,
        clusters: [{ ..cluster, id: 2, count: 2, touched: 2L, }],
      },
      { ..original, clock: -1L, },
      { ..original, threshold: 0.0, },
      { ..original, clusters: [cluster, cluster], },
      { ..original, clusters: [{ ..cluster, id: 0, }], },
      { ..original, clusters: [{ ..cluster, id: original.next_id, }], },
      { ..original, clusters: [{ ..cluster, count: 0, }], },
      { ..original, clusters: [{ ..cluster, touched: original.clock + 1L, }], },
      { ..original, clusters: [{ ..cluster, tokens: [], }], },
      { ..original, clusters: [{ ..cluster, path: [], }], },
      { ..original, clusters: [{ ..cluster, path: [":wrong", ":server"], }], },
    ] {
    assert_true(rejects(model))
  }
  let second = { ..cluster, id: 2, }
  assert_true(rejects({ ..original, next_id: 3, clusters: [cluster, second], }))
  assert_true(
    rejects({
      ..original,
      capacity: 1,
      next_id: 3,
      clusters: [cluster, second],
    }),
  )
  let limited = { ..original, max_children: 1, }
  assert_true(rejects(limited))
  assert_true(
    rejects({
      ..original,
      next_id: 3,
      clock: 3L,
      clusters: [
        { ..cluster, count: 2, touched: 2L, },
        { ..cluster, id: 2, count: 2, touched: 3L, },
      ],
    }),
  )
  assert_true(
    rejects({ ..original, settings: { ..original.settings, max_tokens: 1, }, }),
  )
  assert_true(
    rejects({
      ..original,
      settings: { ..original.settings, max_token_length: 2, },
    }),
  )
  assert_true(
    rejects({
      ..original,
      settings: { ..original.settings, protected_positions: [2], },
      clusters: [
        { ..cluster, tokens: [Literal("alpha"), Literal("server"), Any], },
      ],
    }),
  )
  let frozen = original.clusters[0]
  frozen.count = 2147483647
  engine.clock = 2147483647L
  // Cluster count exhaustion must be handled before touching the training clock.
  engine.clusters[1].count = 2147483647
  let before = engine.snapshot().stringify()
  assert_true(engine.learn("alpha server ready") is None)
  assert_eq(engine.snapshot().stringify(), before)
}

///|
test "legacy version one models load with default preprocessing" {
  let engine = Engine::new().unwrap()
  ignore(engine.learn("User 10 ready"))
  guard engine.snapshot() is Object(fields) else { abort("expected object") }
  let legacy = fields.copy()
  legacy.remove("settings")
  legacy["version"] = @json.ToJson::to_json(1)
  let restored = Engine::restore(@json.ToJson::to_json(legacy))
  assert_eq(restored.learn("User 20 ready").unwrap().count, 2)
}

///|
test "invalid custom rules and resource limits fail at construction" {
  let base = Settings::default()
  for
    settings in [
      { ..base, max_line_length: 0, },
      { ..base, max_tokens: 0, },
      { ..base, max_token_length: 0, },
      { ..base, rules: [{ name: "", prefix: "REQ-", suffix: "", }], },
      { ..base, rules: [{ name: "request", prefix: "", suffix: "", }], },
      { ..base, protected_positions: [-1], },
      { ..base, protected_positions: [4096], },
      {
        ..base,
        rules: [
          { name: "request", prefix: "REQ-", suffix: "", },
          { name: "request", prefix: "OTHER-", suffix: "", },
        ],
      },
    ] {
    assert_true(Engine::new(settings~) is None)
  }
  assert_true(Engine::new(depth=17) is None)
  assert_true(Engine::new(max_children=0) is None)
  assert_true(Engine::new(capacity=0) is None)
}

///|
test "type extraction and explanation JSON include known and unknown decisions" {
  let engine = Engine::new(depth=0).unwrap()
  for
    (line, kind) in [
      ("value -0.25", "decimal"),
      ("value 550e8400-e29b-41d4-a716-446655440000", "uuid"),
      ("value 2001:db8::3", "ipv6"),
    ] {
    assert_eq(engine.learn_event(line).unwrap().parameters[0].kind, kind)
  }
  let known = @json.ToJson::to_json(engine.explain("value -0.25")).stringify()
  assert_true(known.contains("selected"))
  let unknown = @json.ToJson::to_json(engine.explain("other event")).stringify()
  assert_true(unknown.contains("\"selected\":null"))
  assert_true(!is_uuid("550e8400-e29b-41d4-a716-44665544000x"))
  assert_true(!is_uuid("550e8400xe29b-41d4-a716-446655440000"))
  assert_true(!is_decimal("1.5a"))
}
