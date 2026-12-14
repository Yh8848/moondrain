///|
/// List active templates in descending count order, breaking ties by ID.
pub fn Engine::summaries(self : Engine) -> Array[ClusterInfo] {
  let summaries = []
  for _, cluster in self.clusters {
    summaries.push(cluster.info())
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
