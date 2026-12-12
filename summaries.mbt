///|
/// List active templates in descending count order, breaking ties by ID.
pub fn Engine::summaries(self : Engine) -> Array[ClusterInfo] {
  let summaries = []
  for _, group in self.groups {
    for cluster in group {
      summaries.push(cluster.info())
    }
  }
  summaries.sort_by(fn(left, right) {
    if left.count == right.count {
      left.id.compare(right.id)
    } else {
      right.count.compare(left.count)
    }
  })
  summaries
}
