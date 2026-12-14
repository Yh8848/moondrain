///|
#derive(@json.ToJson)
pub(all) struct CandidateScore {
  id : Int32
  training_similarity : Double
  strict_specificity : Int32
}

///|
#derive(@json.ToJson)
pub(all) struct Explanation {
  tokens : Array[String]
  candidates : Array[CandidateScore]
  selected : Event?
  threshold : Double
}

///|
/// Explain strict matching using the same routing and selection as match_line.
pub fn Engine::explain(self : Engine, line : String) -> Explanation {
  let tokens = tokenize(line)
  let input = tokens.map(mask)
  let candidates = self
    .candidates(input)
    .map(fn(cluster) {
      {
        id: cluster.id,
        training_similarity: similarity(cluster.tokens, input),
        strict_specificity: strict_specificity(cluster.tokens, input),
      }
    })
  candidates.sort_by(fn(a, b) { a.id.compare(b.id) })
  {
    tokens,
    candidates,
    selected: self.match_line(line),
    threshold: self.threshold,
  }
}
