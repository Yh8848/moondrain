///|
/// A bounded training event returned directly to the caller.
#derive(@json.ToJson)
pub(all) struct TrainingChange {
  kind : String
  previous_template : String
  evicted_id : Int32
  event : Event
}

///|
/// Learn with transition details. evicted_id is zero when no template is evicted.
pub fn Engine::update(self : Engine, line : String) -> TrainingChange? {
  guard self.words(line) is Some(words) else { return None }
  if words.is_empty() {
    return None
  }
  let input = self.masked(words)
  let previous = self.select(input)
  let previous_template = previous
    .map(fn(cluster) { cluster.info().template })
    .unwrap_or("")
  let evicted_id = if previous is None &&
    self.clusters.length() == self.capacity {
    self.oldest.unwrap_or(0)
  } else {
    0
  }
  // Masked tokens and Any both render as <*>. Keep the constraints before
  // learning mutates the selected cluster in place.
  let before = previous.map(fn(cluster) { cluster.tokens.copy() })
  guard self.learn_tokens(input) is Some(cluster) else { return None }
  let event = cluster.event(words)
  let kind = match before {
    None => "created"
    Some(tokens) if tokens == cluster.tokens => "matched"
    Some(_) => "updated"
  }
  Some({ kind, previous_template, evicted_id, event, })
}
