///|
fn strict_specificity(template : Array[Token], input : Array[Token]) -> Int32 {
  let mut exact = 0
  for index, token in template {
    if token == Any {
      continue
    }
    if token != input[index] {
      return -1
    }
    exact += 1
  }
  exact
}

///|
/// Return the most specific matching template without changing training state.
pub fn Engine::match_line(self : Engine, line : String) -> Event? {
  let words = tokenize(line)
  let input = words.map(mask)
  guard self.groups.get(input.length()) is Some(candidates) else { return None }
  let mut best = None
  let mut best_score = -1
  for candidate in candidates {
    let score = strict_specificity(candidate.tokens, input)
    if score > best_score {
      best = Some(candidate)
      best_score = score
    }
  }
  best.map(fn(cluster) { cluster.event(words) })
}
