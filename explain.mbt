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
fn Explanation::json_fields(self : Explanation) -> Map[String, Json] {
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
pub impl @json.ToJson for Explanation with fn to_json(self) {
  @json.to_json(self.json_fields())
}

///|
/// Explain strict matching using the same routing and selection as match_line.
pub fn Engine::explain(self : Engine, line : String) -> Explanation {
  self.explain_detailed(line).explanation
}

///|
/// An explanation that includes the routing outcome and first conflicting token.
pub(all) struct MatchTrace {
  explanation : Explanation
  reason : String
  prefix_depth : Int32
  conflicts : Array[CandidateConflict]
}

///|
#derive(@json.ToJson)
pub(all) struct CandidateConflict {
  id : Int32
  index : Int32
  expected : String
  actual : String
}

///|
pub impl @json.ToJson for MatchTrace with fn to_json(self) {
  let result = self.explanation.json_fields()
  result["reason"] = @json.to_json(self.reason)
  result["prefix_depth"] = @json.to_json(self.prefix_depth)
  result["conflicts"] = @json.to_json(self.conflicts)
  @json.to_json(result)
}

///|
fn Token::description(self : Token) -> String {
  match self {
    Literal(value) => "literal " + value
    Number => "integer"
    Decimal => "decimal"
    IPv4 => "ipv4"
    IPv6 => "ipv6"
    Uuid => "uuid"
    Any => "wildcard"
    Custom(name) => name
  }
}

///|
/// Explain a strict match without changing the model. Conflicts contain
/// the first differing token for each candidate rejected by strict matching.
pub fn Engine::explain_detailed(self : Engine, line : String) -> MatchTrace {
  let words = self.words(line)
  let tokens = words.unwrap_or([])
  let input = self.masked(tokens)
  let routed = self.candidates(input)
  let conflicts = []
  routed.sort_by(fn(a, b) { a.id.compare(b.id) })
  let candidates = routed.map(fn(cluster) {
    let score = strict_score(cluster.tokens, input)
    if score < 0 {
      let index = -score - 1
      conflicts.push({
        id: cluster.id,
        index,
        expected: cluster.tokens[index].description(),
        actual: input[index].description(),
      })
    }
    {
      id: cluster.id,
      training_similarity: similarity(cluster.tokens, input),
      strict_specificity: score.max(-1),
    }
  })
  let selected = pick_strict(routed, input).map(fn(cluster) {
    cluster.event(tokens)
  })
  let length = input.length()
  let reason = if words is None {
    "input_limit"
  } else if length == 0 {
    "blank"
  } else if selected is Some(_) {
    "matched"
  } else if !self.roots.contains(length) {
    "no_length_group"
  } else if routed.is_empty() {
    "no_prefix_candidate"
  } else {
    "token_conflict"
  }
  {
    explanation: { tokens, candidates, selected, threshold: self.threshold, },
    reason,
    prefix_depth: if length == 0 {
      0
    } else {
      self.route_depth(length)
    },
    conflicts,
  }
}
