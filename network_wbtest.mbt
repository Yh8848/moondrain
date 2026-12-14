///|
test "extended address profile recognizes scoped mixed and endpoint forms" {
  for text in ["192.0.2.1:0", "203.0.113.255:65535"] {
    assert_true(mask_network(text) == Custom("ipv4_endpoint"))
  }
  for
    text in [
      "::ffff:192.0.2.1", "1:2:3:4:5:6:192.0.2.1", "::192.0.2.1", "2001:db8::192.0.2.1",
      "fe80::1%eth0", "fe80::2%12", "[::1]", "[fe80::1%en0]",
    ] {
    assert_true(mask_network(text) == IPv6)
  }
  for
    text in [
      "[::1]:80", "[2001:db8::1]:65535", "[fe80::2%eth0]:443", "[::ffff:192.0.2.1]:8080",
    ] {
    assert_true(mask_network(text) == Custom("ipv6_endpoint"))
  }
}

///|
test "reject malformed network tokens instead of masking them" {
  for
    text in [
      "192.0.2.1:", "192.0.2.1:-1", "192.0.2.1:65536", "192.0.2.1:1e3", "192.0.2.1:１２",
      "256.0.2.1:80", "[::1]:", "[::1]:65536", "[::1]:+80", "[::1]:8O", "[::1", "[::1]]",
      "[[::1]:80", "[192.0.2.1]:80", "::ffff:192.0.2.999", "192.0.2.1::", "::ffff:192.0.2.1:1",
      "1:2:3:4:5:6:7:192.0.2.1", "1:2:3:4:5:6::192.0.2.1", "fe80::1%", "fe80::1%a%b",
      "fe80::1%eth/0", "fe80::1%🚀", "2001:::1", "::1::2",
    ] {
    assert_true(mask_network(text) == Literal(text), msg=text)
  }
}

///|
test "legacy profile behavior and real version two snapshot remain compatible" {
  let fixture =
    #|{"version":2,"threshold":0.7,"depth":2,"max_children":32,"capacity":1024,"clock":"1","next_id":2,"clusters":[{"id":1,"tokens":[["Literal","peer"],["Literal","192.0.2.1:443"],["Literal","ready"]],"path":[":peer",":192.0.2.1:443"],"touched":"1","count":1}],"settings":{"rules":[],"protected_positions":[],"delimiters":"","max_line_length":1048576,"max_tokens":4096,"max_token_length":65536,"builtin_masks":true}}
  let restored = Engine::restore(@json.parse(fixture))
  assert_eq(restored.mask_profile, 1)
  assert_true(restored.match_line("peer 192.0.2.1:443 ready") is Some(_))
  assert_true(restored.match_line("peer 192.0.2.2:443 ready") is None)
  let upgraded = Engine::restore(restored.snapshot())
  assert_eq(upgraded.mask_profile, 1)
  assert_true(upgraded.match_line("peer 192.0.2.1:443 ready") is Some(_))
  assert_true(Engine::new(mask_profile=3) is None)
}

///|
test "version one model restores original numeric masking" {
  let original = Engine::new(mask_profile=0).unwrap()
  ignore(original.learn("value 0xff ready"))
  guard original.snapshot() is Object(fields) else { abort("expected object") }
  let legacy = fields.copy()
  legacy["version"] = @json.ToJson::to_json(1)
  legacy.remove("settings")
  legacy.remove("mask_profile")
  let restored = Engine::restore(@json.ToJson::to_json(legacy))
  assert_eq(restored.mask_profile, 0)
  assert_true(restored.match_line("value 0xff ready") is Some(_))
  assert_true(restored.match_line("value 0x10 ready") is None)
}
