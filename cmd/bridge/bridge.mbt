///|
#export_name("create")
pub fn create(
  threshold : Double,
  depth : Int32,
  children : Int32,
  capacity : Int32,
) -> @moondrain.Engine? {
  @moondrain.Engine::new(threshold~, depth~, max_children=children, capacity~)
}

///|
#export_name("restore")
pub fn restore(text : String) -> @moondrain.Engine? {
  Some(
    @moondrain.Engine::restore(@json.parse(text, reject_duplicate_keys=true)),
  ) catch {
    _ => None
  }
}

///|
#export_name("learn")
pub fn learn(engine : @moondrain.Engine, line : String) -> String {
  match engine.learn_event(line) {
    Some(event) => @json.ToJson::to_json(event).stringify()
    None => ""
  }
}

///|
#export_name("match_line")
pub fn match_line(engine : @moondrain.Engine, line : String) -> String {
  match engine.match_line(line) {
    Some(event) => @json.ToJson::to_json(event).stringify()
    None => ""
  }
}

///|
#export_name("summary")
pub fn summary(engine : @moondrain.Engine) -> String {
  @json.ToJson::to_json(engine.summaries()).stringify()
}

///|
#export_name("snapshot")
pub fn snapshot(engine : @moondrain.Engine) -> String {
  engine.snapshot().stringify()
}
