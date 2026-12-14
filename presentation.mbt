///|
/// Render frequency-ordered summaries as JSON, CSV, or a plain text table.
pub fn Engine::render(
  self : Engine,
  format : String,
  top~ : Int32 = 2147483647,
) -> String? {
  if top < 1 {
    return None
  }
  let all = self.summaries()
  let length = if top < all.length() { top } else { all.length() }
  let items = all[:length].to_owned()
  match format {
    "json" => Some(@json.ToJson::to_json(items).stringify())
    "csv" => {
      let rows = ["id,count,template"]
      for item in items {
        let escaped = item.template.replace_all(old="\"", new="\"\"")
        rows.push("\{item.id},\{item.count},\"\{escaped}\"")
      }
      Some(rows.join("\n"))
    }
    "table" => {
      let rows = ["ID\tCOUNT\tTEMPLATE"]
      for item in items {
        rows.push("\{item.id}\t\{item.count}\t\{item.template}")
      }
      Some(rows.join("\n"))
    }
    _ => None
  }
}
