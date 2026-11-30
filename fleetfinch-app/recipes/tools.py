import fcntl
import fnmatch
import hashlib
import importlib.util
import os
import plistlib
import shlex
import shutil
import struct
import subprocess
import sys
import tarfile
import tempfile
import urllib.request

HERE = os.path.dirname(os.path.abspath(__file__))
HOME = os.path.expanduser("~")
ROOT = os.path.join(HOME, ".fleetfinch")
CACHE = os.path.join(ROOT, "sources")
BUILDS = os.path.join(ROOT, "build")
STAGES = os.path.join(BUILDS, "stages")
THEOS = os.path.join(ROOT, "theos")
TOOLCHAIN = os.path.join(THEOS, "toolchain", "linux", "iphone", "bin")
SDK = os.path.join(THEOS, "sdks", "iPhoneOS9.3.sdk")
TARGET = "armv7-apple-ios9.0"
HOST = "arm-apple-darwin"
LIBRARIES = "/usr/lib/fleetfinch"
MAPPED = "/fleetfinch"
EPOCH = "1767225600"
SEARCH = "/usr/local/bin:/usr/bin:/bin"
JOBS = str(os.cpu_count() or 2)
BLOCK = 1 << 20
PATIENCE = 120
TAIL = 80
FRESH = set()
REBUILT = set()
PREFIXED = [
  "ar", "as", "ld", "lipo", "nm", "nmedit", "otool", "ranlib", "strip", "libtool",
  "install_name_tool", "codesign_allocate", "dsymutil", "size", "strings",
]
INTERPRETERS = ["/bin/sh", "/bin/bash"]
WRAPPER = """#!/bin/sh
exec %s -target %s -isysroot %s -ffile-prefix-map=%s=%s -Qunused-arguments \
-Wno-builtin-macro-redefined '-D__DATE__="Jan  1 1970"' '-D__TIME__="00:00:00"' \
'-D__TIMESTAMP__="Thu Jan  1 00:00:00 1970"' "$@"
"""
MH_MAGIC = 0xFEEDFACE
MH_EXECUTE = 2
MH_DYLIB = 6
MH_BUNDLE = 8
CPU_TYPE_ARM = 12
CPU_SUBTYPE_ARM_V7 = 9
LC_LOAD_DYLIB = 0xC
LC_ID_DYLIB = 0xD
LC_LOAD_WEAK_DYLIB = 0x80000018
LC_REEXPORT_DYLIB = 0x8000001F
LC_LAZY_LOAD_DYLIB = 0x20
LC_LOAD_UPWARD_DYLIB = 0x80000023
LC_RPATH = 0x8000001C
LC_CODE_SIGNATURE = 0x1D
LC_VERSION_MIN_IPHONEOS = 0x25
LINKED = (LC_LOAD_DYLIB, LC_LOAD_WEAK_DYLIB, LC_REEXPORT_DYLIB, LC_LAZY_LOAD_DYLIB,
          LC_LOAD_UPWARD_DYLIB)
IOS_9 = 9 << 16
_system_libraries = None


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
    part = path + ".part." + str(os.getpid())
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


def listed(folder, modes=None, owners=None):
  root = os.path.join(folder, "files")
  modes = modes or {}
  owners = owners or {}
  files = []
  for base, _, names in os.walk(root):
    for name in names:
      path = os.path.join(base, name)
      device = "/" + os.path.relpath(path, root)
      if os.path.islink(path):
        raise SystemExit(device + " is a link; links belong in the manifest's links")
      entry = {
        "path": device,
        "mode": modes.get(device) or ("0755" if os.stat(path).st_mode & 0o111 else "0644"),
        "size": os.path.getsize(path),
        "sha256": digest(path),
      }
      if device in owners:
        entry["owner"], entry["group"] = owners[device]
      files.append(entry)
  return sorted(files, key=lambda each: each["path"])


def write_manifest(folder, manifest):
  with open(os.path.join(folder, "patch.plist"), "wb") as handle:
    plistlib.dump(manifest, handle, sort_keys=False)


def recipe_names():
  return sorted(
    name for name in os.listdir(HERE) if os.path.isfile(os.path.join(HERE, name, "recipe.py"))
  )


def load(name):
  label = "recipe_" + name.replace("-", "_")
  if label in sys.modules:
    return sys.modules[label]
  spec = importlib.util.spec_from_file_location(label, os.path.join(HERE, name, "recipe.py"))
  module = importlib.util.module_from_spec(spec)
  sys.modules[label] = module
  spec.loader.exec_module(module)
  return module


def key_of(name, seen=()):
  if name in seen:
    raise SystemExit("the recipes " + " and ".join(seen + (name,)) + " need each other")
  found = hashlib.sha256()
  found.update(open(__file__, "rb").read())
  found.update(TARGET.encode() + SDK.encode() + TOOLCHAIN.encode())
  folder = os.path.join(HERE, name)
  for base, folders, names in os.walk(folder):
    folders[:] = sorted(each for each in folders if each != "__pycache__")
    for each in sorted(names):
      path = os.path.join(base, each)
      found.update(os.path.relpath(path, folder).encode() + b"\0")
      found.update(open(path, "rb").read() + b"\0")
  for need in getattr(load(name), "NEEDS", []):
    found.update(key_of(need, seen + (name,)).encode())
  return found.hexdigest()


def staged(name, into):
  module = load(name)
  if not hasattr(module, "stage"):
    raise SystemExit(name + " has no stage() to build from")
  os.makedirs(STAGES, exist_ok=True)
  folder = os.path.join(STAGES, name + "-" + key_of(name)[:16])
  with open(os.path.join(STAGES, name + ".lock"), "w") as lock:
    fcntl.flock(lock, fcntl.LOCK_EX)
    done = os.path.join(folder, "complete")
    again = name in FRESH and name not in REBUILT
    if again or not os.path.exists(done):
      shutil.rmtree(folder, ignore_errors=True)
      for old in os.listdir(STAGES):
        if old.startswith(name + "-") and len(old) == len(name) + 17:
          shutil.rmtree(os.path.join(STAGES, old), ignore_errors=True)
      with Build(name) as build:
        for need in getattr(module, "NEEDS", []):
          build.use(need)
        module.stage(build)
        os.makedirs(folder)
        shutil.move(build.stage, os.path.join(folder, "stage"))
      with open(done, "w") as handle:
        handle.write(name + "\n")
      REBUILT.add(name)
    os.makedirs(into, exist_ok=True)
    shutil.copytree(os.path.join(folder, "stage"), into, symlinks=True, dirs_exist_ok=True)
  return into


class Tree:
  def __init__(self, name):
    self.name = name
    self.path = None

  def __enter__(self):
    os.makedirs(BUILDS, exist_ok=True)
    self.path = tempfile.mkdtemp(prefix=self.name + ".tree.", dir=BUILDS)
    return staged(self.name, self.path)

  def __exit__(self, kind, value, trace):
    shutil.rmtree(self.path, ignore_errors=True)
    return False


class Build:
  def __init__(self, name):
    os.makedirs(BUILDS, exist_ok=True)
    self.name = name
    self.root = tempfile.mkdtemp(prefix=name + ".", dir=BUILDS)
    self.bin = os.path.join(self.root, "bin")
    self.stage = os.path.join(self.root, "stage")
    self.deps = os.path.join(self.root, "deps")
    self.home = os.path.join(self.root, "home")
    self.tmp = os.path.join(self.root, "tmp")
    self.log = os.path.join(self.root, "log.txt")
    for each in (self.bin, self.stage, self.deps, self.home, self.tmp):
      os.makedirs(each)
    self.cflags = ["-O2"]
    self.cppflags = []
    self.ldflags = []
    self.used = []
    self.wrap()

  def __enter__(self):
    return self

  def __exit__(self, kind, value, trace):
    if kind is None:
      shutil.rmtree(self.root, ignore_errors=True)
    else:
      print("  the build folder is kept at " + self.root + " and its log at " + self.log)
    return False

  def wrap(self):
    mapped = MAPPED + "/" + self.name
    for name, compiler in (("ios-cc", "clang"), ("ios-c++", "clang++")):
      path = os.path.join(self.bin, name)
      with open(path, "w") as handle:
        handle.write(WRAPPER % (
          shlex.quote(os.path.join(TOOLCHAIN, compiler)), TARGET, shlex.quote(SDK),
          shlex.quote(self.root), mapped,
        ))
      os.chmod(path, 0o755)
    for tool in PREFIXED:
      os.symlink(os.path.join(TOOLCHAIN, tool), os.path.join(self.bin, HOST + "-" + tool))
    for name in ("cc", "gcc", "clang"):
      os.symlink("ios-cc", os.path.join(self.bin, HOST + "-" + name))
    for name in ("c++", "g++", "clang++"):
      os.symlink("ios-c++", os.path.join(self.bin, HOST + "-" + name))

  @property
  def env(self):
    flags = " ".join(self.cflags)
    tools = {key: HOST + "-" + tool for key, tool in (
      ("AR", "ar"), ("RANLIB", "ranlib"), ("STRIP", "strip"), ("NM", "nm"), ("LD", "ld"),
      ("LIPO", "lipo"), ("OTOOL", "otool"), ("INSTALL_NAME_TOOL", "install_name_tool"),
      ("NMEDIT", "nmedit"), ("DSYMUTIL", "dsymutil"),
    )}
    pkgconfig = [os.path.join(self.deps, each) for each in (
      LIBRARIES.lstrip("/") + "/pkgconfig", "usr/lib/pkgconfig", "usr/share/pkgconfig",
    )]
    found = {
      "PATH": self.bin + ":" + SEARCH,
      "HOME": self.home,
      "TMPDIR": self.tmp,
      "LANG": "C",
      "LC_ALL": "C",
      "TZ": "UTC0",
      "SOURCE_DATE_EPOCH": EPOCH,
      "ZERO_AR_DATE": "1",
      "CC": "ios-cc",
      "CXX": "ios-c++",
      "CPP": "ios-cc -E",
      "CXXCPP": "ios-c++ -E",
      "CC_FOR_BUILD": "cc",
      "CXX_FOR_BUILD": "c++",
      "BUILD_CC": "cc",
      "HOSTCC": "cc",
      "CFLAGS": flags,
      "CXXFLAGS": flags,
      "CPPFLAGS": " ".join(self.cppflags),
      "LDFLAGS": " ".join(self.ldflags),
      "PKG_CONFIG": "pkg-config",
      "PKG_CONFIG_PATH": "",
      "PKG_CONFIG_LIBDIR": ":".join(pkgconfig),
      "PKG_CONFIG_SYSROOT_DIR": self.deps,
    }
    found.update(tools)
    return found

  def environment(self, **changes):
    found = self.env
    found.update(changes)
    return found

  def use(self, *names):
    for name in names:
      if name in self.used:
        continue
      staged(name, self.deps)
      self.used.append(name)
    include = "-I" + os.path.join(self.deps, "usr", "include")
    if include not in self.cppflags:
      self.cppflags.append(include)
    for folder in (LIBRARIES, "/usr/lib"):
      flag = "-L" + os.path.join(self.deps, folder.lstrip("/"))
      if flag not in self.ldflags:
        self.ldflags.append(flag)

  def run(self, command, cwd=None, env=None, input=None):
    words = ["/bin/sh", "-c", command] if isinstance(command, str) else list(command)
    with open(self.log, "ab") as log:
      log.write(("\n$ " + " ".join(shlex.quote(word) for word in words) + "\n").encode())
      log.flush()
      done = subprocess.run(
        words, cwd=cwd or self.root, env=env or self.env, stdout=log, stderr=subprocess.STDOUT,
        input=input, stdin=None if input is not None else subprocess.DEVNULL,
      )
    if done.returncode != 0:
      with open(self.log, "rb") as log:
        lines = log.read().decode("utf-8", "replace").splitlines()
      print("\n".join("  | " + line for line in lines[-TAIL:]))
      raise SystemExit(self.name + ": " + words[-1 if isinstance(command, str) else 0] +
                       " failed with " + str(done.returncode))

  def output(self, command, cwd=None, env=None):
    words = ["/bin/sh", "-c", command] if isinstance(command, str) else list(command)
    done = subprocess.run(words, cwd=cwd or self.root, env=env or self.env,
                          stdout=subprocess.PIPE, stderr=subprocess.PIPE, stdin=subprocess.DEVNULL)
    if done.returncode != 0:
      raise SystemExit(self.name + ": " + " ".join(words) + " failed: " +
                       done.stderr.decode("utf-8", "replace")[-2000:])
    return done.stdout.decode("utf-8", "replace")

  def unpack(self, archive, folder=None):
    target = folder or os.path.join(self.root, "source")
    os.makedirs(target, exist_ok=True)
    with tarfile.open(archive) as tar:
      tar.extractall(target, filter="data")
    entries = os.listdir(target)
    return os.path.join(target, entries[0]) if len(entries) == 1 else target

  def patch(self, source, *patches, strip=1):
    for each in patches:
      self.run(["patch", "-p" + str(strip), "-N", "-s", "--no-backup-if-mismatch", "-i", each],
               cwd=source)

  def configure(self, source, *arguments, script="./configure", env=None):
    machine = subprocess.check_output(["cc", "-dumpmachine"]).decode().strip()
    self.run([script, "--host=" + HOST, "--build=" + machine, *arguments], cwd=source, env=env)

  def make(self, source, *targets, env=None, jobs=True):
    self.run(["make"] + (["-j" + JOBS] if jobs else []) + list(targets), cwd=source, env=env)

  def install(self, source, *targets, env=None):
    self.run(["make", "DESTDIR=" + self.stage] + list(targets or ["install"]), cwd=source,
             env=env)


def kind_of(path):
  if os.path.islink(path) or not os.path.isfile(path):
    return None
  with open(path, "rb") as handle:
    head = handle.read(28)
  if len(head) < 28:
    return None
  magic, cpu, sub, filetype = struct.unpack("<IiiI", head[:16])
  if head[:4] == b"\xca\xfe\xba\xbe":
    return "universal"
  if magic != MH_MAGIC:
    return "64-bit" if magic == MH_MAGIC + 1 else None
  return {MH_EXECUTE: "program", MH_DYLIB: "library", MH_BUNDLE: "module"}.get(filetype, "other")


def commands_of(path):
  with open(path, "rb") as handle:
    data = handle.read()
  magic, cpu, sub, filetype, count, size, flags = struct.unpack("<IiiIIII", data[:28])
  found, at = [], 28
  for _ in range(count):
    command, length = struct.unpack("<II", data[at:at + 8])
    body = data[at:at + length]
    if command in LINKED or command == LC_ID_DYLIB or command == LC_RPATH:
      offset = struct.unpack("<I", body[8:12])[0]
      found.append((command, body[offset:].split(b"\0")[0].decode()))
    elif command == LC_VERSION_MIN_IPHONEOS:
      found.append((command, struct.unpack("<I", body[8:12])[0]))
    else:
      found.append((command, None))
    at += length
  return cpu, sub, filetype, found


def seal(out, entitlements=None):
  entitlements = entitlements or {}
  root = os.path.join(out, "files")
  sealed = []
  for base, _, names in os.walk(root):
    for name in sorted(names):
      path = os.path.join(base, name)
      kind = kind_of(path)
      if kind is None or kind in ("universal", "64-bit"):
        continue
      device = "/" + os.path.relpath(path, root)
      words = [os.path.join(TOOLCHAIN, "strip")] + ([] if kind == "program" else ["-x"])
      subprocess.run(words + [path], check=True)
      signing = "-S" + entitlements[device] if device in entitlements else "-S"
      subprocess.run([os.path.join(TOOLCHAIN, "ldid"), signing, path], check=True)
      sealed.append(device)
  return sealed


def system_libraries():
  global _system_libraries
  if _system_libraries is None:
    found = set()
    for base, _, names in os.walk(SDK):
      for name in names:
        if name.endswith(".tbd"):
          with open(os.path.join(base, name), errors="replace") as handle:
            for line in handle:
              if line.strip().startswith("install-name:"):
                found.add(line.split(":", 1)[1].strip().strip("'\""))
    _system_libraries = found
  return _system_libraries


def provided_by(*names):
  found = set()
  for name in names:
    folder = os.path.join(HERE, "..", "app", "Resources", "Patches", name, "files")
    for base, _, files in os.walk(folder):
      for each in files:
        found.add("/" + os.path.relpath(os.path.join(base, each), folder))
  return found


def inspect(out, needs=(), allow=(), links=(), forbid=()):
  root = os.path.join(out, "files")
  own = set()
  for base, _, names in os.walk(root):
    for name in names:
      own.add("/" + os.path.relpath(os.path.join(base, name), root))
  for each in links:
    own.add(each["path"])
  reachable = own | provided_by(*needs) | set(allow)
  system = system_libraries()
  problems = []
  forbidden = [each.encode() for each in (BUILDS, HOME, TOOLCHAIN, SDK)]
  for device in sorted(own - {each["path"] for each in links}):
    path = os.path.join(root, device.lstrip("/"))
    with open(path, "rb") as handle:
      data = handle.read()
    for word in forbidden:
      if word in data:
        problems.append(device + " holds the build machine's path " + word.decode())
    if data.startswith(b"#!"):
      line = data.split(b"\n")[0][2:].decode("utf-8", "replace").strip()
      interpreter = line.split()[0] if line else ""
      if interpreter not in INTERPRETERS:
        problems.append(device + " is a script for " + interpreter + ", which the device lacks")
    kind = kind_of(path)
    if kind is None:
      continue
    if kind in ("universal", "64-bit"):
      problems.append(device + " is a " + kind + " Mach-O file; only armv7 is wanted")
      continue
    cpu, sub, filetype, commands = commands_of(path)
    if cpu != CPU_TYPE_ARM or sub != CPU_SUBTYPE_ARM_V7:
      problems.append(device + " is not built for armv7")
    kinds = [command for command, _ in commands]
    if LC_CODE_SIGNATURE not in kinds:
      problems.append(device + " is not signed")
    for command, value in commands:
      if command == LC_VERSION_MIN_IPHONEOS and value > IOS_9:
        problems.append(device + " asks for iOS %d.%d" % (value >> 16, (value >> 8) & 0xFF))
      elif command == LC_RPATH:
        problems.append(device + " has a search path " + value)
      elif command == LC_ID_DYLIB and value != device:
        problems.append(device + " calls itself " + value)
      elif command in LINKED and value in forbid:
        problems.append(device + " links " + value + ", which it must not use")
      elif command in LINKED and value not in system and value not in reachable:
        problems.append(device + " links " + value + ", which neither iOS nor these upgrades have")
    if LC_VERSION_MIN_IPHONEOS not in kinds:
      problems.append(device + " does not say which iOS it needs")
  for each in links:
    target = each["target"]
    resolved = os.path.normpath(os.path.join(os.path.dirname(each["path"]), target))
    if not target or "\0" in target:
      problems.append(each["path"] + " is a link without a target")
    elif resolved not in reachable:
      problems.append(each["path"] + " points at " + target + ", which these upgrades do not have")
  if problems:
    raise SystemExit("\n".join(["  " + each for each in problems]))


def take(stage, out, patterns, renames=None):
  renames = renames or {}
  root = os.path.join(out, "files")
  links, matched = [], set()
  everything = []
  for base, folders, names in os.walk(stage):
    for name in folders + names:
      path = os.path.join(base, name)
      if os.path.isdir(path) and not os.path.islink(path):
        continue
      everything.append("/" + os.path.relpath(path, stage))
  for device in sorted(everything):
    hits = [pattern for pattern in patterns if fnmatch.fnmatchcase(device, pattern)]
    if not hits:
      continue
    matched.update(hits)
    source = os.path.join(stage, device.lstrip("/"))
    target = renames.get(device, device)
    if os.path.islink(source):
      links.append({"path": target, "target": os.readlink(source)})
      continue
    copy = os.path.join(root, target.lstrip("/"))
    os.makedirs(os.path.dirname(copy), exist_ok=True)
    shutil.copyfile(source, copy)
    os.chmod(copy, 0o755 if os.stat(source).st_mode & 0o111 else 0o644)
  missing = [pattern for pattern in patterns if pattern not in matched]
  if missing:
    raise SystemExit("nothing in the build matches " + ", ".join(missing))
  return links
