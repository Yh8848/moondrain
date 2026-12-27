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
#export_name("observe")
pub fn observe(engine : @moondrain.Engine, line : String) -> Bool {
  engine.observe(line)
}

///|
#export_name("contains")
pub fn contains(engine : @moondrain.Engine, line : String) -> Bool {
  engine.contains(line)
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
  match engine.match_checked(line) {
    Ok(Some(event)) => @json.ToJson::to_json(event).stringify()
    Ok(None) => ""
    Err(reason) => reason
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

///|
#export_name("explain")
pub fn explain(engine : @moondrain.Engine, line : String) -> String {
  @json.ToJson::to_json(engine.explain_detailed(line)).stringify()
}

///|
#export_name("configure")
pub fn configure(
  threshold : Double,
  depth : Int32,
  children : Int32,
  capacity : Int32,
  text : String,
) -> @moondrain.Engine? {
  try {
    let settings : @moondrain.Settings = @json.from_json(
      @json.parse(text, reject_duplicate_keys=true),
    )
    @moondrain.Engine::new(
      threshold~,
      depth~,
      max_children=children,
      capacity~,
      settings~,
    )
  } catch {
    _ => None
  }
}

///|
#export_name("diff")
pub fn diff(left : @moondrain.Engine, right : @moondrain.Engine) -> String {
  @json.ToJson::to_json(left.diff(right)).stringify()
}

///|
#export_name("stats")
pub fn stats(engine : @moondrain.Engine) -> String {
  @json.ToJson::to_json(engine.stats()).stringify()
}

///|
#export_name("render")
pub fn render(
  engine : @moondrain.Engine,
  format : String,
  top : Int32,
) -> String? {
  engine.render(format, top~)
}

///|
#export_name("create_profile")
pub fn create_profile(
  threshold : Double,
  depth : Int32,
  children : Int32,
  capacity : Int32,
  profile : Int32,
) -> @moondrain.Engine? {
  @moondrain.Engine::new(
    threshold~,
    depth~,
    max_children=children,
    capacity~,
    mask_profile=profile,
  )
}

///|
#export_name("configure_profile")
pub fn configure_profile(
  threshold : Double,
  depth : Int32,
  children : Int32,
  capacity : Int32,
  profile : Int32,
  text : String,
) -> @moondrain.Engine? {
  try {
    let settings : @moondrain.Settings = @json.from_json(
      @json.parse(text, reject_duplicate_keys=true),
    )
    @moondrain.Engine::new(
      threshold~,
      depth~,
      max_children=children,
      capacity~,
      mask_profile=profile,
      settings~,
    )
  } catch {
    _ => None
  }
}
