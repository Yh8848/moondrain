///|
#derive(@json.ToJson, @json.FromJson)
priv struct Snapshot {
  version : Int32
  threshold : Double
  depth : Int32
  max_children : Int32
  capacity : Int32
  clock : Int64
  next_id : Int32
  clusters : Array[Cluster]
  settings : Settings
  mask_profile : Int32
}

///|
pub suberror ModelError {
  InvalidModel(String)
  UnsupportedVersion(Int32)
}

///|
/// Encode a versioned, deterministic model including its existing tree routes.
pub fn Engine::snapshot(self : Engine) -> Json {
  let clusters = []
  let mut version = 3
  for _, cluster in self.clusters {
    // A literal route is ":" + the same-position literal. Keep overflow
    // routes explicit and never mutate a live path while encoding.
    if cluster.path.any(fn(key) { key.length() > 1024 }) {
      version = 4
      let path = cluster.path.map(fn(key) {
        if key.length() > 1024 {
          ":"
        } else {
          key
        }
      })
      clusters.push({ ..cluster, path, })
    } else {
      clusters.push(cluster)
    }
  }
  clusters.sort_by(fn(a, b) { a.id.compare(b.id) })
  let snapshot : Snapshot = {
    version,
    threshold: self.threshold,
    depth: self.depth,
    max_children: self.max_children,
    capacity: self.capacity,
    clock: self.clock,
    next_id: self.next_id,
    clusters,
    settings: self.settings,
    mask_profile: self.mask_profile,
  }
  @json.ToJson::to_json(snapshot)
}

///|
/// Decode a model. A failed restore yields no partially initialized engine.
pub fn Engine::restore(value : Json) -> Engine raise {
  let normalized = match value {
    Object(fields) => {
      let fields = fields.copy()
      let version : Int32 = @json.from_json(
        fields.get("version").unwrap_or(@json.null),
      )
      if version < 1 || version > 4 {
        raise UnsupportedVersion(version)
      }
      if version < 3 {
        fields["mask_profile"] = @json.ToJson::to_json(
          if version == 1 {
            0
          } else {
            1
          },
        )
      }
      if fields.get("version") is Some(version) &&
        version.stringify() == "1" &&
        !fields.contains("settings") {
        fields["settings"] = @json.ToJson::to_json(Settings::default())
      }
      @json.ToJson::to_json(fields)
    }
    _ => value
  }
  let model : Snapshot = @json.from_json(normalized)
  if model.version < 1 || model.version > 4 {
    raise UnsupportedVersion(model.version)
  }
  guard Engine::new(
      threshold=model.threshold,
      depth=model.depth,
      max_children=model.max_children,
      capacity=model.capacity,
      settings=model.settings,
      mask_profile=model.mask_profile,
    )
    is Some(engine) else {
    raise InvalidModel("invalid engine settings")
  }
  // IDs start at one. Each creation beyond capacity evicts exactly one
  // cluster, so even a syntactically complete file can be missing entries.
  if model.next_id < 1 ||
    model.clock < 0L ||
    (model.next_id - 1).to_int64() > model.clock ||
    model.clusters.length() != (model.next_id - 1).min(model.capacity) {
    raise InvalidModel("invalid counters or capacity")
  }
  let timestamps = Map([])
  let mut total_count = 0L
  for cluster in model.clusters {
    let length = cluster.tokens.length()
    if length == 0 ||
      cluster.id < 1 ||
      cluster.id >= model.next_id ||
      engine.clusters.contains(cluster.id) ||
      cluster.count < 1 ||
      cluster.touched < cluster.id.to_int64() + cluster.count.to_int64() - 1L ||
      cluster.touched > model.clock ||
      cluster.path.length() != engine.route_depth(length) ||
      timestamps.contains(cluster.touched) {
      raise InvalidModel("invalid or duplicate cluster metadata")
    }
    timestamps[cluster.touched] = true
    total_count += cluster.count.to_int64()
    if total_count > model.clock || length > model.settings.max_tokens {
      raise InvalidModel("cluster counts or token limits exceed model bounds")
    }
    for index, token in cluster.tokens {
      if !engine.supports_token(token) {
        raise InvalidModel(
          "token conflicts with mask profile or configured rules",
        )
      }
      match token {
        Literal(word) =>
          if word.is_empty() ||
            word.length() > model.settings.max_token_length ||
            engine.mask_word(index, word) != token {
            raise InvalidModel("invalid literal token")
          }
        _ =>
          if model.settings.protected_positions.contains(index) {
            raise InvalidModel("protected position contains a variable")
          }
      }
    }
    let mut node = match engine.roots.get(length) {
      Some(root) => root
      None => {
        let root = Route::new()
        engine.roots[length] = root
        root
      }
    }
    for index, stored in cluster.path {
      let key = if stored == ":" {
        if model.version != 4 {
          raise InvalidModel("literal route reference requires version 4")
        }
        guard cluster.tokens[index] is Literal(word) else {
          raise InvalidModel("literal route reference requires a literal token")
        }
        let expanded = ":" + word
        cluster.path[index] = expanded
        expanded
      } else {
        if stored != "" && stored != route_key(cluster.tokens[index]) {
          raise InvalidModel("route conflicts with template")
        }
        stored
      }
      node = match node.children.get(key) {
        Some(child) => child
        None => {
          let literal_limit = if node.children.contains("") {
            model.max_children
          } else {
            model.max_children - 1
          }
          if key != "" && node.children.length() >= literal_limit {
            raise InvalidModel("route exceeds branch limit")
          }
          let child = Route::new()
          node.children[key] = child
          child
        }
      }
    }
    node.clusters[cluster.id] = cluster
    engine.clusters[cluster.id] = cluster
  }
  // The last observed cluster is still active. Each evicted cluster
  // accounts for at least one observation absent from the active counts.
  let evicted = model.next_id - 1 - model.clusters.length()
  if (model.clock > 0L && !timestamps.contains(model.clock)) ||
    (model.next_id > 1 && !engine.clusters.contains(model.next_id - 1)) ||
    model.clock - total_count < evicted.to_int64() ||
    (evicted == 0 && total_count != model.clock) {
    raise InvalidModel("inconsistent training history")
  }
  engine.clock = model.clock
  engine.next_id = model.next_id
  let ordered = model.clusters.copy()
  ordered.sort_by(fn(a, b) { a.touched.compare(b.touched) })
  for cluster in ordered {
    engine.refresh(cluster.id)
  }
  engine
}

///|
fn Engine::supports_token(self : Engine, token : Token) -> Bool {
  match token {
    Literal(_) | Any => true
    Custom("ipv4_endpoint") | Custom("ipv6_endpoint") =>
      self.settings.builtin_masks && self.mask_profile == 2
    Custom("scientific")
    | Custom("hex")
    | Custom("mac")
    | Custom("timestamp") =>
      self.settings.builtin_masks && self.mask_profile >= 1
    Custom(name) => self.settings.rules.any(fn(rule) { rule.name == name })
    Number | Decimal | IPv4 | IPv6 | Uuid => self.settings.builtin_masks
  }
}
