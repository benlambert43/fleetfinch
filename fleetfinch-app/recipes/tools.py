import hashlib
import os
import plistlib
import shutil
import tarfile
import urllib.request

CACHE = os.path.join(os.path.expanduser("~"), ".fleetfinch", "sources")
BLOCK = 1 << 20
PATIENCE = 120


def digest(path):
  found = hashlib.sha256()
  with open(path, "rb") as handle:
    for block in iter(lambda: handle.read(BLOCK), b""):
      found.update(block)
  return found.hexdigest()


def fetch(url, sha256, name):
  os.makedirs(CACHE, exist_ok=True)
  path = os.path.join(CACHE, name)
  if not os.path.exists(path):
    part = path + ".part"
    print("  downloading " + url)
    with urllib.request.urlopen(url, timeout=PATIENCE) as answer, open(part, "wb") as handle:
      shutil.copyfileobj(answer, handle)
    os.replace(part, path)
  found = digest(path)
  if found != sha256:
    raise SystemExit(
      path + " has the checksum " + found + ", and its recipe expects " + sha256 + ". "
      "Delete the file to download it again. If it still differs, the source has changed "
      "and the recipe has to be looked at before anything made from it is trusted."
    )
  return path


def unpack(archive, folder, wanted):
  with tarfile.open(archive) as tar:
    for member in tar:
      parts = member.name.split("/")[1:]
      inner = "/".join(parts)
      plain = parts and all(part not in ("", ".", "..") for part in parts)
      asked = any(inner == each or inner.startswith(each + "/") for each in wanted)
      if not member.isfile() or not plain or not asked:
        continue
      target = os.path.join(folder, *parts)
      os.makedirs(os.path.dirname(target), exist_ok=True)
      with tar.extractfile(member) as source, open(target, "wb") as handle:
        shutil.copyfileobj(source, handle)


def listed(folder):
  root = os.path.join(folder, "files")
  files = []
  for base, _, names in os.walk(root):
    for name in names:
      path = os.path.join(base, name)
      files.append({
        "path": "/" + os.path.relpath(path, root),
        "mode": "0644",
        "size": os.path.getsize(path),
        "sha256": digest(path),
      })
  return sorted(files, key=lambda each: each["path"])


def write_manifest(folder, manifest):
  with open(os.path.join(folder, "patch.plist"), "wb") as handle:
    plistlib.dump(manifest, handle, sort_keys=False)
