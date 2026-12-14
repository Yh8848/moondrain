///|
fn valid_port(port : StringView) -> Bool {
  if port.is_empty() || port.length() > 5 {
    return false
  }
  let mut value = 0
  for ch in port {
    if ch < '0' || ch > '9' {
      return false
    }
    value = value * 10 + ch.to_int() - '0'.to_int()
  }
  value <= 65535
}

///|
fn ipv6_group_count(part : StringView, allow_ipv4 : Bool) -> Int32 {
  if part.is_empty() {
    return 0
  }
  let groups = part.split(":").to_array()
  let mut count = 0
  for index, group in groups {
    if group.contains(".") {
      if !allow_ipv4 ||
        index != groups.length() - 1 ||
        !is_ipv4(group.to_owned()) {
        return -1
      }
      count += 2
    } else {
      if group.is_empty() || group.length() > 4 {
        return -1
      }
      for ch in group {
        if !is_hex_digit(ch) {
          return -1
        }
      }
      count += 1
    }
  }
  count
}

///|
fn valid_ipv6_body(address : StringView) -> Bool {
  if !address.contains(":") {
    return false
  }
  if address.split_once("::") is Some((left, right)) {
    let a = ipv6_group_count(left, false)
    let b = ipv6_group_count(right, true)
    a >= 0 && b >= 0 && a + b < 8
  } else {
    ipv6_group_count(address, true) == 8
  }
}

///|
fn valid_ipv6_host(address : StringView) -> Bool {
  if address.split_once("%") is Some((body, zone)) {
    if zone.is_empty() {
      return false
    }
    for ch in zone {
      if !((ch >= 'a' && ch <= 'z') ||
        (ch >= 'A' && ch <= 'Z') ||
        (ch >= '0' && ch <= '9') ||
        ch == '_' ||
        ch == '-' ||
        ch == '.') {
        return false
      }
    }
    valid_ipv6_body(body)
  } else {
    valid_ipv6_body(address)
  }
}

///|
fn mask_network(word : String) -> Token {
  if word.has_prefix("[") {
    if word.has_suffix("]") && valid_ipv6_host(word[1:word.length() - 1]) {
      return IPv6
    }
    if word[1:].split_once("]:") is Some((host, port)) &&
      valid_ipv6_host(host) &&
      valid_port(port) {
      return Custom("ipv6_endpoint")
    }
  } else {
    if word.split_once(":") is Some((host, port)) &&
      is_ipv4(host.to_owned()) &&
      valid_port(port) {
      return Custom("ipv4_endpoint")
    }
    if valid_ipv6_host(word[:]) {
      return IPv6
    }
  }
  mask(word)
}
