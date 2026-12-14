///|
test "summary export escapes CSV quotes and limits output deterministically" {
  let engine = @moondrain.Engine::new().unwrap()
  ignore(engine.learn("alpha \"ready\""))
  ignore(engine.learn("beta ready"))
  assert_eq(
    engine.render("csv", top=1).unwrap(),
    "id,count,template\n1,1,\"alpha \"\"ready\"\"\"",
  )
  assert_eq(
    engine.render("table", top=1).unwrap(),
    "ID\tCOUNT\tTEMPLATE\n1\t1\talpha \"ready\"",
  )
  assert_true(engine.render("xml") is None)
  assert_true(engine.render("csv", top=0) is None)
  assert_eq(
    @moondrain.Engine::new().unwrap().render("csv").unwrap(),
    "id,count,template",
  )
}
