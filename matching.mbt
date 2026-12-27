///|
// Negative values encode the first conflicting token as -(index + 1).
fn strict_score(template : Array[Token], input : Array[Token]) -> Int32 {
  let mut exact = 0
  for index, token in template {
    if token == Any {
      continue
    }
    if token != input[index] {
      return -index - 1
    }
    exact += 1
  }
  exact
}

///|
/// Return the most specific matching template without changing training state.
pub fn Engine::match_line(self : Engine, line : String) -> Event? {
  self.match_checked(line).unwrap_or(None)
}

///|
/// Distinguish rejected inputs from valid misses without changing the model.
pub fn Engine::match_checked(
  self : Engine,
  line : String,
) -> Result[Event?, String] {
  guard self.words(line) is Some(words) else { return Err("input_limit") }
  if words.is_empty() {
    return Err("blank")
  }
  let input = self.masked(words)
  Ok(self.find_match(input).map(fn(cluster) { cluster.event(words) }))
}

///|
/// Check membership without materializing parameters. Does not update state.
pub fn Engine::contains(self : Engine, line : String) -> Bool {
  guard self.words(line) is Some(words) else { return false }
  self.find_match(self.masked(words)) is Some(_)
}

///|
fn Engine::find_match(self : Engine, input : Array[Token]) -> Cluster? {
  pick_strict(self.candidates(input), input)
}

///|
fn pick_strict(candidates : Array[Cluster], input : Array[Token]) -> Cluster? {
  let mut best : Cluster? = None
  let mut best_score = -1
  for candidate in candidates {
    let score = strict_score(candidate.tokens, input)
    if score >= 0 &&
      (
        score > best_score ||
        (
          score == best_score &&
          best is Some(previous) &&
          candidate.id < previous.id
        )
      ) {
      best = Some(candidate)
      best_score = score
    }
  }
  best
}
