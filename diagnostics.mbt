///|
#derive(@json.ToJson)
pub(all) struct EngineStats {
  processed : Int64
  created : Int32
  evicted : Int32
  active : Int32
  tree_nodes : Int32
}

///|
fn Route::node_count(self : Route) -> Int32 {
  let mut count = 1
  for _, child in self.children {
    count += child.node_count()
  }
  count
}

///|
/// Training counters include previously evicted clusters and survive restore.
pub fn Engine::stats(self : Engine) -> EngineStats {
  let mut nodes = 0
  for _, root in self.roots {
    nodes += root.node_count()
  }
  {
    processed: self.clock,
    created: self.next_id - 1,
    evicted: self.next_id - 1 - self.clusters.length(),
    active: self.clusters.length(),
    tree_nodes: nodes,
  }
}

///|
#derive(@json.ToJson)
pub(all) struct ModelDiff {
  added : Array[String]
  removed : Array[String]
  unchanged : Array[String]
}

///|
/// Compare distinct rendered template texts, ignoring IDs and frequencies.
/// Token type differences that render identically are intentionally collapsed.
pub fn Engine::diff(self : Engine, other : Engine) -> ModelDiff {
  let left = Map([])
  let right = Map([])
  for cluster in self.summaries() {
    left[cluster.template] = true
  }
  for cluster in other.summaries() {
    right[cluster.template] = true
  }
  let added = []
  let removed = []
  let unchanged = []
  for template, _ in right {
    if left.contains(template) {
      unchanged.push(template)
    } else {
      added.push(template)
    }
  }
  for template, _ in left {
    if !right.contains(template) {
      removed.push(template)
    }
  }
  added.sort()
  removed.sort()
  unchanged.sort()
  { added, removed, unchanged, }
}
