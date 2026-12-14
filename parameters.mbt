///|
/// An original token at a variable position, with a zero-based token index.
#derive(@json.ToJson)
pub(all) struct Parameter {
  index : Int32
  value : String
  kind : String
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
    let kind = match token {
      Literal(_) => continue
      Number => "integer"
      Decimal => "decimal"
      IPv4 => "ipv4"
      IPv6 => "ipv6"
      Uuid => "uuid"
      Any => "wildcard"
      Custom(name) => name
    }
    parameters.push({ index, value: words[index], kind, })
  }
  { cluster: self.info(), parameters, }
}

///|
/// Learn a line and extract its original variable tokens in input order.
pub fn Engine::learn_event(self : Engine, line : String) -> Event? {
  guard self.words(line) is Some(words) else { return None }
  self
  .learn_tokens(self.masked(words))
  .map(fn(cluster) { cluster.event(words) })
}
