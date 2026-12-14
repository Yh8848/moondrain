///|
#derive(@json.ToJson)
pub(all) struct CandidateScore {
  id : Int32
  training_similarity : Double
  strict_specificity : Int32
}

///|
pub(all) struct Explanation {
  tokens : Array[String]
  candidates : Array[CandidateScore]
  selected : Event?
  threshold : Double
}

///|
pub impl @json.ToJson for Explanation with fn to_json(self) {
  let selected = match self.selected {
    Some(event) => @json.ToJson::to_json(event)
    None => @json.null
  }
  {
    "tokens": @json.ToJson::to_json(self.tokens),
    "candidates": @json.ToJson::to_json(self.candidates),
    "selected": selected,
    "threshold": self.threshold,
  }
}

///|
/// Explain strict matching using the same routing and selection as match_line.
pub fn Engine::explain(self : Engine, line : String) -> Explanation {
  let tokens = self.words(line).unwrap_or([])
  let input = self.masked(tokens)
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
