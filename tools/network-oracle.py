"""Generate deterministic network cases with Python's independent IP parser."""
import ipaddress
import json

cases = []
for value in range(64):
    ipv4 = str(ipaddress.IPv4Address(0xC0000200 + value))
    ipv6 = ipaddress.IPv6Address(0x20010DB8000000000000000000000000 + value)
    for text, kind in [
        (f"{ipv4}:{value * 1000}", "ipv4_endpoint"),
        (ipv6.exploded, "ipv6"),
        (f"::ffff:{ipv4}", "ipv6"),
        (f"[{ipv6.compressed}%eth-{value}]:443", "ipv6_endpoint"),
    ]:
        cases.append({"text": text, "kind": kind})
    cases.append({"text": f"{ipv4}:{65536 + value}", "kind": None})
    cases.append({"text": f"[{ipv6.compressed}]:-1", "kind": None})
print(json.dumps(cases))
