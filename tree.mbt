///|
priv struct Route {
  children : Map[String, Route]
  clusters : Map[Int32, Cluster]
}

///|
fn Route::new() -> Route {
  { children: {}, clusters: {}, }
}

///|
fn route_key(token : Token) -> String {
  match token {
    Literal(word) => ":" + word
    _ => ""
  }
}

///|
fn Route::insert(
  self : Route,
  cluster : Cluster,
  depth : Int32,
  max_children : Int32,
) -> Unit {
  let mut node = self
  cluster.path.clear()
  for index in 0..<depth {
    let preferred = route_key(cluster.tokens[index])
    // Reserve one child for wildcard and overflow routing.
    let literals = node.children.length() -
      (if node.children.contains("") { 1 } else { 0 })
    let key = if node.children.contains(preferred) ||
      literals < max_children - 1 {
      preferred
    } else {
      ""
    }
    let child = match node.children.get(key) {
      Some(child) => child
      None => {
        let child = Route::new()
        node.children[key] = child
        child
      }
    }
    cluster.path.push(key)
    node = child
  }
  node.clusters[cluster.id] = cluster
}

///|
fn Route::remove(self : Route, cluster : Cluster, index : Int32) -> Bool {
  if index == cluster.path.length() {
    self.clusters.remove(cluster.id)
  } else {
    let key = cluster.path[index]
    if self.children.get(key) is Some(child) && child.remove(cluster, index + 1) {
      self.children.remove(key)
    }
  }
  self.children.is_empty() && self.clusters.is_empty()
}

///|
fn Route::collect(
  self : Route,
  input : Array[Token],
  index : Int32,
  depth : Int32,
  result : Array[Cluster],
) -> Unit {
  if index == depth {
    for _, cluster in self.clusters {
      result.push(cluster)
    }
    return
  }
  let key = route_key(input[index])
  if key != "" && self.children.get(key) is Some(child) {
    child.collect(input, index + 1, depth, result)
  }
  if self.children.get("") is Some(child) {
    child.collect(input, index + 1, depth, result)
  }
}

///|
fn Engine::route_depth(self : Engine, length : Int32) -> Int32 {
  // Keep at least one token available for generalization outside the prefix.
  if self.depth < length - 1 {
    self.depth
  } else {
    length - 1
  }
}

///|
fn Engine::candidates(self : Engine, input : Array[Token]) -> Array[Cluster] {
  let result = []
  if self.roots.get(input.length()) is Some(root) {
    root.collect(input, 0, self.route_depth(input.length()), result)
  }
  result
}

///|
fn Engine::index(self : Engine, cluster : Cluster) -> Unit {
  let length = cluster.tokens.length()
  let root = match self.roots.get(length) {
    Some(root) => root
    None => {
      let root = Route::new()
      self.roots[length] = root
      root
    }
  }
  root.insert(cluster, self.route_depth(length), self.max_children)
}

///|
fn Engine::unindex(self : Engine, cluster : Cluster) -> Unit {
  let length = cluster.tokens.length()
  if self.roots.get(length) is Some(root) && root.remove(cluster, 0) {
    self.roots.remove(length)
  }
}
