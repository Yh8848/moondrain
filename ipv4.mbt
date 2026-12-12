///|
fn is_ipv4(word : String) -> Bool {
  let mut separators = 0
  let mut digits = 0
  let mut octet = 0
  for ch in word {
    if ch == '.' {
      if digits == 0 || separators == 3 {
        return false
      }
      separators += 1
      digits = 0
      octet = 0
    } else if ch >= '0' && ch <= '9' {
      if digits == 3 || (digits == 1 && octet == 0) {
        return false
      }
      digits += 1
      octet = octet * 10 + ch.to_int() - '0'.to_int()
      if octet > 255 {
        return false
      }
    } else {
      return false
    }
  }
  separators == 3 && digits > 0
}
