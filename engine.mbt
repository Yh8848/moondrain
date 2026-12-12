///|
/// A single-writer streaming miner. Create a fresh engine for each log source.
struct Engine {
  groups : Map[Int32, Array[Cluster]]
  threshold : Double
  mut next_id : Int32
}

///|
priv struct Cluster {
  id : Int32
  tokens : Array[Token]
  mut count : Int32
}

///|
/// A detached view of the cluster after learning a line.
pub(all) struct ClusterInfo {
  id : Int32
  template : String
  count : Int32
}

///|
/// Create a miner. The similarity threshold must be in the range (0, 1].
pub fn Engine::new(threshold~ : Double = 0.7) -> Engine? {
  if threshold > 0.0 && threshold <= 1.0 {
    Some({ groups: {}, threshold, next_id: 1, })
  } else {
    None
  }
}

///|
fn Cluster::info(self : Cluster) -> ClusterInfo {
  let template = self.tokens
    .map(fn(token) {
      match token {
        Literal(word) => word
        Number | IPv4 | Any => "<*>"
      }
    })
    .join(" ")
  { id: self.id, template, count: self.count, }
}

///|
fn similarity(template : Array[Token], input : Array[Token]) -> Double {
  let mut equal = 0
  for index, token in template {
    if token != Any && token == input[index] {
      equal += 1
    }
  }
  equal.to_double() / input.length().to_double()
}

///|
fn choose_cluster(
  candidates : Array[Cluster],
  input : Array[Token],
  threshold : Double,
) -> Cluster? {
  let mut best = None
  let mut best_score = 0.0
  for candidate in candidates {
    let score = similarity(candidate.tokens, input)
    if score >= threshold && score > best_score {
      best = Some(candidate)
      best_score = score
    }
  }
  best
}

///|
/// Learn one line. Blank lines return None and consume no ID.
pub fn Engine::learn(self : Engine, line : String) -> ClusterInfo? {
  self
  .learn_tokens(tokenize(line).map(mask))
  .map(fn(cluster) { cluster.info() })
}

///|
fn Engine::learn_tokens(self : Engine, input : Array[Token]) -> Cluster? {
  if input.is_empty() {
    return None
  }
  let length = input.length()
  let candidates = match self.groups.get(length) {
    Some(group) => group
    None => {
      let group = []
      self.groups[length] = group
      group
    }
  }
  match choose_cluster(candidates, input, self.threshold) {
    Some(cluster) => {
      for index, token in input {
        if token != cluster.tokens[index] {
          cluster.tokens[index] = Any
        }
      }
      cluster.count += 1
      Some(cluster)
    }
    None => {
      let cluster = { id: self.next_id, tokens: input, count: 1, }
      self.next_id += 1
      candidates.push(cluster)
      Some(cluster)
    }
  }
}
