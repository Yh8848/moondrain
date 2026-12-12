///|
test "summaries rank across token lengths and keep stable tie ordering" {
  let engine = @moondrain.Engine::new().unwrap()
  assert_true(engine.summaries().is_empty())
  ignore(engine.learn("ready"))
  ignore(engine.learn("service failed"))
  ignore(engine.learn("request complete now"))
  ignore(engine.learn("service failed"))
  let report = engine.summaries()
  assert_eq(report.map(fn(info) { info.id }), [2, 1, 3])
  assert_eq(report.map(fn(info) { info.count }), [2, 1, 1])
  ignore(engine.learn("ready"))
  assert_eq(report[1].count, 1)
  assert_eq(engine.summaries()[0].id, 1)
}
