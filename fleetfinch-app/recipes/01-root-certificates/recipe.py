import base64
import datetime
import hashlib
import json
import os
import plistlib
import struct
import tempfile

import tools

TAG = "security_certificates-55349.120.10"
PAGE = "https://github.com/apple-oss-distributions/security_certificates"
URL = PAGE + "/archive/refs/tags/" + TAG + ".tar.gz"
SHA256 = "604029289989823a2b9b017d45bfa7c3ec07b5fedb78edffd33d759eebc430ea"
WANTED = [
  "certificates/roots",
  "certificates/platform",
  "certificates/EVRoots.json",
  "certificate_transparency/log_list.json",
  "config/AssetVersion.plist",
]
BUNDLE = "System/Library/Security/Certificates.bundle"
OPENSSL_BUNDLE = "private/etc/ssl/cert.pem"
STOCK_VERSION = "2015111600"
EVERY_EV_POLICY = "2.23.140.1.1"
LOG_SCHEMA = "log_list_schema_v5.json"
SEQUENCE = 0x30
SET = 0x31
VERSION = 0xA0
PRINTABLE = 0x13
RECORD_HEAD = 8
ALIGNMENT = 8
PADDING = b"\xff"
LINE = 64

SHORT_NAMES = {
  "2.5.4.3": "CN",
  "2.5.4.4": "SN",
  "2.5.4.5": "serialNumber",
  "2.5.4.6": "C",
  "2.5.4.7": "L",
  "2.5.4.8": "ST",
  "2.5.4.9": "street",
  "2.5.4.10": "O",
  "2.5.4.11": "OU",
  "2.5.4.12": "title",
  "2.5.4.13": "description",
  "2.5.4.15": "businessCategory",
  "2.5.4.17": "postalCode",
  "2.5.4.41": "name",
  "2.5.4.42": "GN",
  "2.5.4.43": "initials",
  "2.5.4.46": "dnQualifier",
  "2.5.4.97": "organizationIdentifier",
  "1.2.840.113549.1.9.1": "emailAddress",
  "0.9.2342.19200300.100.1.25": "DC",
  "0.9.2342.19200300.100.1.1": "UID",
  "1.3.6.1.4.1.311.60.2.1.3": "jurisdictionC",
  "1.3.6.1.4.1.311.60.2.1.2": "jurisdictionST",
  "1.3.6.1.4.1.311.60.2.1.1": "jurisdictionL",
}
BYTES_PER_CHARACTER = {0x0C: 0, 0x12: 1, 0x13: 1, 0x14: 1, 0x16: 1, 0x1A: 1, 0x1E: 2, 0x1C: 4}


def tlv(data, at):
  tag = data[at]
  first = data[at + 1]
  if first < 0x80:
    length, head = first, 2
  else:
    count = first & 0x7F
    length, head = int.from_bytes(data[at + 2 : at + 2 + count], "big"), 2 + count
  return tag, at + head, at + head + length


def encode(tag, content):
  size = len(content)
  if size < 0x80:
    head = bytes([size])
  else:
    raw = size.to_bytes((size.bit_length() + 7) // 8, "big")
    head = bytes([0x80 | len(raw)]) + raw
  return bytes([tag]) + head + content


def children(data):
  found, at = [], 0
  while at < len(data):
    tag, start, end = tlv(data, at)
    found.append((tag, data[start:end], data[at:end]))
    at = end
  return found


def names_of(der):
  tag, start, end = tlv(der, 0)
  assert tag == SEQUENCE and end == len(der)
  parts = children(children(der[start:end])[0][1])
  if parts[0][0] == VERSION:
    parts = parts[1:]
  return parts[2][1], parts[4][1]


def without_extra_blanks(value):
  out, last_blank = bytearray(), False
  for byte in value:
    if byte in (0x20, 0x09):
      if last_blank:
        continue
      if out:
        out.append(0x20)
      last_blank = True
    else:
      last_blank = False
      out.append(byte - 32 if 0x61 <= byte <= 0x7A else byte)
  if last_blank and out:
    out.pop()
  return bytes(out)


def normalized(name):
  out = b""
  for rdn_tag, rdn_content, rdn_whole in children(name):
    assert rdn_tag == SET
    fresh_rdn = b""
    for pair_tag, pair_content, pair_whole in children(rdn_content):
      assert pair_tag == SEQUENCE
      (_, _, kind_whole), (value_tag, value_content, _) = children(pair_content)
      if value_tag == PRINTABLE:
        fresh = without_extra_blanks(value_content)
        if fresh != value_content:
          pair_whole = encode(SEQUENCE, kind_whole + encode(PRINTABLE, fresh))
      fresh_rdn += pair_whole
    out += rdn_whole if fresh_rdn == rdn_content else encode(SET, fresh_rdn)
  return out


def subject_hash(der):
  return hashlib.sha1(normalized(names_of(der)[1])).digest()


def dotted(content):
  parts, value = [], 0
  for byte in content:
    value = value << 7 | byte & 0x7F
    if not byte & 0x80:
      if not parts:
        first = min(value // 40, 2)
        parts += [first, value - 40 * first]
      else:
        parts.append(value)
      value = 0
  return ".".join(str(part) for part in parts)


def escaped(value):
  out = []
  for index, character in enumerate(value):
    code = ord(character)
    first_or_last = (index == 0 and character in "# ") or (
      index == len(value) - 1 and character == " "
    )
    if character in ',+"\\<>;' or first_or_last:
      out.append("\\" + character)
    elif code < 0x20 or code == 0x7F:
      out.append("\\%02X" % code)
    else:
      out.append(character)
  return "".join(out)


def written_out(name):
  rdns = []
  for _, rdn_content, _ in children(name):
    pairs = []
    for _, pair_content, _ in children(rdn_content):
      (_, kind_content, _), (value_tag, value_content, value_whole) = children(pair_content)
      kind = dotted(kind_content)
      width = BYTES_PER_CHARACTER.get(value_tag)
      if kind in SHORT_NAMES and width is not None:
        coding = ("utf-8", "latin-1", "utf-16-be", None, "utf-32-be")[width]
        pairs.append(SHORT_NAMES[kind] + "=" + escaped(value_content.decode(coding)))
      else:
        pairs.append(SHORT_NAMES.get(kind, kind) + "=#" + value_whole.hex().upper())
    rdns.append("+".join(pairs))
  return ",".join(reversed(rdns))


def certificates(folder):
  found = {}
  for name in sorted(os.listdir(folder)):
    with open(os.path.join(folder, name), "rb") as handle:
      der = handle.read()
    digest = hashlib.sha256(der).hexdigest().upper()
    assert name.upper().startswith(digest), name
    names_of(der)
    found[digest] = der
  return found


def table_of(ders):
  groups, order = {}, []
  for der in ders:
    key = subject_hash(der)
    if key not in groups:
      groups[key] = []
      order.append(key)
    groups[key].append(der)
  index, table = b"", b""
  for key in sorted(order):
    for der in groups[key]:
      record = RECORD_HEAD + len(der)
      aligned = (record + ALIGNMENT - 1) // ALIGNMENT * ALIGNMENT
      index += key + struct.pack("<I", len(table))
      table += struct.pack("<ii", aligned, len(der)) + der + PADDING * (aligned - record)
  return index, table


def ev_policies(config):
  policies, every = {}, []
  for sha256, oids in config["EV_config"].items():
    sha1 = bytes.fromhex(config["fingerprint_map"][sha256])
    assert len(sha1) == hashlib.sha1().digest_size
    if sha1 not in every:
      every.append(sha1)
    for oid in oids:
      policies.setdefault(oid, []).append(sha1)
  policies[EVERY_EV_POLICY] = every
  return policies, every


def moment(text):
  return datetime.datetime.strptime(text, "%Y-%m-%dT%H:%M:%SZ")


def trusted_logs(listing):
  assert listing["$schema"].endswith(LOG_SCHEMA)
  logs = []
  for operator in listing["operators"]:
    for log in operator["logs"] + operator["tiled_logs"]:
      state = log["state"]
      if "pending" in state or "rejected" in state:
        continue
      entry = {
        "operator": operator["name"],
        "key": base64.b64decode(log["key"]),
        "log_id": base64.b64decode(log["log_id"]),
      }
      assert hashlib.sha256(entry["key"]).digest() == entry["log_id"]
      if "readonly" in state:
        entry["frozen"] = moment(state["readonly"]["timestamp"])
      elif "retired" in state:
        entry["expiry"] = moment(state["retired"]["timestamp"])
      else:
        assert "qualified" in state or "usable" in state
      if "temporal_interval" in log:
        entry["start_inclusive"] = moment(log["temporal_interval"]["start_inclusive"])
        entry["end_exclusive"] = moment(log["temporal_interval"]["end_exclusive"])
      logs.append(entry)
  return logs


def write_binary(path, value, sort_keys=True):
  with open(path, "wb") as handle:
    plistlib.dump(value, handle, fmt=plistlib.FMT_BINARY, sort_keys=sort_keys)


def order_of_files(entry):
  path = entry["path"]
  last = path.endswith("AssetVersion.plist") or path.endswith("Info.plist")
  return (not path.endswith("cert.pem"), last, path)


def build(out, here):
  archive = tools.fetch(URL, SHA256, TAG + ".tar.gz")
  bundle = os.path.join(out, "files", BUNDLE)
  os.makedirs(bundle)
  os.makedirs(os.path.dirname(os.path.join(out, "files", OPENSSL_BUNDLE)))
  with tempfile.TemporaryDirectory() as source:
    tools.unpack(archive, source, WANTED)
    with open(os.path.join(source, "config", "AssetVersion.plist"), "rb") as handle:
      version = plistlib.load(handle)["VersionNumber"]
    roots = certificates(os.path.join(source, "certificates", "roots"))
    platform = certificates(os.path.join(source, "certificates", "platform"))
    with open(os.path.join(source, "certificates", "EVRoots.json")) as handle:
      policies, ev_roots = ev_policies(json.load(handle))
    with open(os.path.join(source, "certificate_transparency", "log_list.json")) as handle:
      logs = trusted_logs(json.load(handle))
  assert set(platform) <= set(roots)

  index, table = table_of([roots[digest] for digest in sorted(roots)])
  with open(os.path.join(bundle, "certsIndex.data"), "wb") as handle:
    handle.write(index)
  with open(os.path.join(bundle, "certsTable.data"), "wb") as handle:
    handle.write(table)

  known = {hashlib.sha1(der).digest() for der in roots.values()}
  assert all(sha1 in known for sha1 in ev_roots)
  write_binary(os.path.join(bundle, "EVRoots.plist"), policies)
  write_binary(os.path.join(bundle, "TrustedCTLogs.plist"), logs)
  write_binary(os.path.join(bundle, "AssetVersion.plist"), {"VersionNumber": float(version)})

  with open(os.path.join(here, "bundle-info.plist"), "rb") as handle:
    info = plistlib.load(handle)
  stamped = [key for key, value in info.items() if value == STOCK_VERSION]
  assert sorted(stamped) == ["CFBundleShortVersionString", "CFBundleVersion"], stamped
  for key in stamped:
    info[key] = str(version)
  write_binary(os.path.join(bundle, "Info.plist"), info, sort_keys=False)

  lines = [
    "# Root certificates of Apple trust store %d (%s), without the %d roots Apple limits to "
    "its own services." % (version, TAG, len(platform)),
    "",
  ]
  for_openssl = 0
  for digest in sorted(roots, key=lambda each: written_out(names_of(roots[each])[1]).lower()):
    issuer, subject = (written_out(name) for name in names_of(roots[digest]))
    if digest in platform or subject != issuer:
      continue
    text = base64.b64encode(roots[digest]).decode()
    lines += ["# " + subject, "-----BEGIN CERTIFICATE-----"]
    lines += [text[at : at + LINE] for at in range(0, len(text), LINE)]
    lines += ["-----END CERTIFICATE-----", ""]
    for_openssl += 1
  with open(os.path.join(out, "files", OPENSSL_BUNDLE), "w") as handle:
    handle.write("\n".join(lines))

  about = (
    "Apple's trust store %d: the %d roots iOS trusts, the roots that may anchor an extended "
    "validation certificate and the certificate transparency logs, written the way iOS 9 reads "
    "them, and %d of the same roots as a bundle for OpenSSL." % (version, len(roots), for_openssl)
  )
  tools.write_manifest(out, {
    "id": "root-certificates",
    "title": "Root certificates",
    "version": str(version),
    "about": about,
    "source": TAG + ", " + PAGE,
    "files": sorted(tools.listed(out), key=order_of_files),
    "restarts": ["/usr/libexec/securityd"],
    "checks": [{"kind": "trust-store", "version": version}],
  })
  print(
    "  trust store %d: %d roots, %d policies over %d roots, %d logs, %d roots for OpenSSL"
    % (version, len(roots), len(policies), len(ev_roots), len(logs), for_openssl)
  )
