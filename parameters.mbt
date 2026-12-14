///|
/// An original token at a variable position, with a zero-based token index.
#derive(@json.ToJson)
pub(all) struct Parameter {
  index : Int32
  value : String
}

///|
/// A cluster summary and the variable values extracted from one input line.
#derive(@json.ToJson)
pub(all) struct Event {
  cluster : ClusterInfo
  parameters : Array[Parameter]
}

///|
fn Cluster::event(self : Cluster, words : Array[String]) -> Event {
  let parameters = []
  for index, token in self.tokens {
    match token {
      Number | IPv4 | Any => parameters.push({ index, value: words[index], })
      Literal(_) => ()
    }
  }
  { cluster: self.info(), parameters, }
}

///|
/// Learn a line and extract its original variable tokens in input order.
pub fn Engine::learn_event(self : Engine, line : String) -> Event? {
  let words = tokenize(line)
  self.learn_tokens(words.map(mask)).map(fn(cluster) { cluster.event(words) })
}
