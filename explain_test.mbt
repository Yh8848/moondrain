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
