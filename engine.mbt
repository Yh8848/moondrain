///|
/// A single-writer streaming miner. Create a fresh engine for each log source.
struct Engine {
  roots : Map[Int32, Route]
  clusters : Map[Int32, Cluster]
  threshold : Double
  depth : Int32
  max_children : Int32
  capacity : Int32
  settings : Settings
  mask_profile : Int32
  mut clock : Int64
  mut next_id : Int32
  lru : Map[Int32, Links]
  mut oldest : Int32?
  mut newest : Int32?
}

///|
#derive(@json.ToJson, @json.FromJson)
priv struct Cluster {
  id : Int32
  tokens : Array[Token]
  path : Array[String]
  mut touched : Int64
  mut count : Int32
}

///|
/// A detached view of the cluster after learning a line.
#derive(@json.ToJson)
pub(all) struct ClusterInfo {
  id : Int32
  template : String
  count : Int32
}

///|
/// Create a miner. The similarity threshold must be in the range (0, 1].
pub fn Engine::new(
  threshold~ : Double = 0.7,
  depth~ : Int32 = 2,
  max_children~ : Int32 = 32,
  capacity~ : Int32 = 1024,
  settings~ : Settings = Settings::default(),
  mask_profile~ : Int32 = 1,
) -> Engine? {
  if threshold > 0.0 &&
    threshold <= 1.0 &&
    depth >= 0 &&
    depth <= 16 &&
    max_children > 0 &&
    capacity > 0 &&
    settings.valid() &&
    mask_profile >= 0 &&
    mask_profile <= 2 {
    Some({
      roots: {},
      clusters: {},
      threshold,
      depth,
      max_children,
      capacity,
      mask_profile,
      settings: {
        ..settings,
        rules: settings.rules.copy(),
        protected_positions: settings.protected_positions.copy(),
      },
      clock: 0L,
      next_id: 1,
      lru: {},
      oldest: None,
      newest: None,
    })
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
        _ => "<*>"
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
  let mut best : Cluster? = None
  let mut best_score = 0.0
  for candidate in candidates {
    let score = similarity(candidate.tokens, input)
    if score >= threshold &&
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

///|
/// Learn one line. Blank lines return None and consume no ID.
pub fn Engine::learn(self : Engine, line : String) -> ClusterInfo? {
  guard self.words(line) is Some(words) else { return None }
  self.learn_tokens(self.masked(words)).map(fn(cluster) { cluster.info() })
}

///|
/// Learn without materializing a template or parameter result.
/// Returns false for blank, over-limit, or exhausted inputs.
pub fn Engine::observe(self : Engine, line : String) -> Bool {
  guard self.words(line) is Some(words) else { return false }
  self.learn_tokens(self.masked(words)) is Some(_)
}

///|
fn Engine::learn_tokens(self : Engine, input : Array[Token]) -> Cluster? {
  if input.is_empty() {
    return None
  }
  if self.clock == 9223372036854775807L || self.next_id == 2147483647 {
    return None
  }
  let selected = self.select(input)
  if selected is Some(cluster) && cluster.count == 2147483647 {
    return None
  }
  self.clock += 1L
  match selected {
    Some(cluster) => {
      let mut reroute = false
      for index, token in input {
        if token != cluster.tokens[index] && cluster.tokens[index] != Any {
          if index < self.route_depth(input.length()) {
            reroute = true
          }
          cluster.tokens[index] = Any
        }
      }
      if reroute {
        self.unindex(cluster)
        self.index(cluster)
      }
      cluster.touched = self.clock
      self.refresh(cluster.id)
      cluster.count += 1
      Some(cluster)
    }
    None => {
      if self.clusters.length() == self.capacity {
        if self.oldest is Some(id) && self.clusters.get(id) is Some(cluster) {
          self.detach(id)
          self.unindex(cluster)
          self.clusters.remove(cluster.id)
        }
      }
      let cluster = {
        id: self.next_id,
        tokens: input,
        count: 1,
        touched: self.clock,
        path: [],
      }
      self.next_id += 1
      self.clusters[cluster.id] = cluster
      self.refresh(cluster.id)
      self.index(cluster)
      Some(cluster)
    }
  }
}

///|
fn Engine::select(self : Engine, input : Array[Token]) -> Cluster? {
  let candidates = self
    .candidates(input)
    .filter(fn(cluster) {
      self.settings.protected_positions.all(fn(index) {
        index >= input.length() || cluster.tokens[index] == input[index]
      })
    })
  choose_cluster(candidates, input, self.threshold)
}
