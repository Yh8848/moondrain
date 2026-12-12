///|
fn main {
  let engine = @moondrain.Engine::new().unwrap()
  let logs = [
    "User 1024 completed order 8301 in 125 ms", "User 2048 completed order 9302 in 238 ms",
    "User 4096 completed order 7612 in 162 ms",
  ]
  for line in logs {
    let event = engine.learn_event(line).unwrap()
    let info = event.cluster
    let values = event.parameters.map(fn(value) { value.value }).join(", ")
    println(
      "template #\{info.id} | count \{info.count} | \{info.template} | parameters [\{values}]",
    )
  }
  let incoming = [
    "User 5120 completed order 9910 in 131 ms", "Payment gateway timeout after 3000 ms",
  ]
  for line in incoming {
    match engine.match_line(line) {
      Some(event) => println("known #\{event.cluster.id} | \{line}")
      None => println("unknown | \{line}")
    }
  }
}
