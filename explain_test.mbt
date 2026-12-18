///|
test "explanation agrees with normal matching and preserves model" {
  let engine = @moondrain.Engine::new().unwrap()
  ignore(engine.learn("User 10 connected"))
  let before = engine.snapshot().stringify()
  let explanation = engine.explain("User 20 connected")
  assert_eq(
    explanation.selected.unwrap().cluster.id,
    engine.match_line("User 20 connected").unwrap().cluster.id,
  )
  assert_eq(explanation.candidates.length(), 1)
  assert_eq(explanation.candidates[0].strict_specificity, 3)
  assert_eq(explanation.candidates[0].training_similarity, 1.0)
  assert_true(engine.explain("User admin connected").selected is None)
  assert_true(engine.explain("").candidates.is_empty())
  assert_eq(engine.snapshot().stringify(), before)
}

///|
test "detailed explanation distinguishes routing and token failures" {
  let settings = { ..@moondrain.Settings::default(), max_line_length: 24, }
  let engine = @moondrain.Engine::new(depth=1, threshold=0.9, settings~).unwrap()
  ignore(engine.learn("User 10 connected"))
  ignore(engine.learn("User 20 pending"))
  let before = engine.snapshot().stringify()
  let matched = engine.explain_detailed("User 30 connected")
  assert_eq(matched.reason, "matched")
  assert_eq(matched.prefix_depth, 1)
  assert_eq(matched.explanation.selected.unwrap().cluster.id, 1)
  assert_eq(matched.conflicts[0].index, 2)
  assert_eq(matched.conflicts[0].expected, "literal pending")
  assert_eq(matched.conflicts[0].actual, "literal connected")
  let failed = engine.explain_detailed("User admin connected")
  assert_eq(failed.reason, "token_conflict")
  assert_eq(failed.conflicts.length(), 2)
  assert_eq(failed.conflicts[0].index, 1)
  assert_eq(failed.conflicts[0].expected, "integer")
  assert_eq(failed.conflicts[0].actual, "literal admin")
  assert_eq(
    engine.explain_detailed("Other 30 connected").reason,
    "no_prefix_candidate",
  )
  assert_eq(engine.explain_detailed("User 30").reason, "no_length_group")
  assert_eq(engine.explain_detailed(" \t").reason, "blank")
  assert_eq(
    engine.explain_detailed("long line over the allowed limit").reason,
    "input_limit",
  )
  assert_eq(engine.snapshot().stringify(), before)
}
