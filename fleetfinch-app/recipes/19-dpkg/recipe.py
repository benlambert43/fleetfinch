import bz2
import gzip
import hashlib
import io
import lzma
import os
import shutil
import tarfile

import tools

HERE = os.path.dirname(os.path.abspath(__file__))
NAME = "19-dpkg"
VERSION = "1.23.12"
PAGE = "https://wiki.debian.org/Teams/Dpkg"
ARCHIVE = "dpkg_" + VERSION + ".tar.xz"
URL = "https://deb.debian.org/debian/pool/main/d/dpkg/" + ARCHIVE
SHA256 = "829e7a454f61232b33372c1564b803ab16cfc98e08bd2ec1e2b94bdb1fb97502"
MD_VERSION = "1.3.0"
MD_PAGE = "https://www.hadrons.org/software/libmd/"
MD_ARCHIVE = "libmd-" + MD_VERSION + ".tar.xz"
MD_URL = "https://archive.hadrons.org/software/libmd/" + MD_ARCHIVE
MD_SHA256 = "fc0f1eb6b6766470326f2c014693809190e67dba84274a6fbae9d4912d066706"
NEEDS = ["03-zlib", "09-bzip2", "10-xz", "06-ncurses"]
PATCHES = [
  "iphoneos-arm.diff", "no-dyld-cache-check.diff", "extrainst.diff", "proc-pidpath.diff",
  "negative-ids.diff", "no-basename.diff", "no-realpath.diff", "unused-colours.diff",
]
STOCK = "1.18.10"
ARCHITECTURE = "iphoneos-arm"
FOLDERS = ["lib", "src", "utils", "dselect"]
PROGRAMS = [
  "dpkg", "dpkg-deb", "dpkg-divert", "dpkg-query", "dpkg-split", "dpkg-statoverride",
  "dpkg-trigger", "dselect", "update-alternatives",
]
HELPER = "/usr/bin/dpkg-maintscript-helper"
REALPATH = "/usr/bin/dpkg-realpath"
REPORTING = "/usr/share/dpkg/sh/dpkg-error.sh"
HELPER_NEEDS = [REALPATH, REPORTING]
SYSTEM_LIBRARIES = [
  "/usr/lib/libz.1.dylib", "/usr/lib/libbz2.1.0.dylib", "/usr/lib/liblzma.5.dylib",
  "/usr/lib/libncurses.5.4.dylib", "/usr/lib/libncursesw.5.dylib",
]
CHECK = "install.sh"
PASSED = "dpkg install check passed"
TRIAL = "com.fleetfinch.dpkg-check"
TRIALS = [("1.0", "gz", "xz"), ("2.0", "xz", "bz2")]
TRIAL_SCRIPTS = ["extrainst_", "postinst", "prerm", "postrm"]
CONFFILE = "/etc/fleetfinch-dpkg-check.conf"
SHARED = "/usr/share/fleetfinch-dpkg-check"


def unpacked(build, archive):
  target = os.path.join(build.root, "source")
  with tarfile.open(archive) as tar:
    wanted = [each for each in tar if each.isreg() or each.isdir() or each.issym()]
    tar.extractall(target, members=wanted, filter="data")
  return os.path.join(target, "dpkg-" + VERSION)


def stage(build):
  archiver = {"ARFLAGS": "crS", "am_cv_ar_interface": "ar"}
  md = build.unpack(tools.fetch(MD_URL, MD_SHA256, MD_ARCHIVE), os.path.join(build.root, "md"))
  env = build.environment(**archiver)
  build.configure(md, "--prefix=/usr", "--disable-shared", env=env)
  build.make(md, env=env)
  build.run(["make", "DESTDIR=" + build.deps, "install"], cwd=md, env=env)
  os.remove(os.path.join(build.deps, "usr", "lib", "libmd.la"))
  source = unpacked(build, tools.fetch(URL, SHA256, ARCHIVE))
  build.patch(source, *[os.path.join(HERE, "patches", each) for each in PATCHES])
  env = build.environment(
    TAR="tar", PATCH="patch", DPKG_SHELL="sh", DPKG_PAGER="pager",
    ac_cv_func___cxa_pure_virtual="yes", **archiver
  )
  build.configure(
    source, "--prefix=/usr", "--sysconfdir=/etc", "--localstatedir=/var",
    "--libexecdir=/usr/lib", "--disable-nls", "--disable-start-stop-daemon",
    "--disable-devel-docs", "--disable-compiler-warnings", "--with-libz", "--with-libbz2",
    "--with-liblzma", "--without-libz-ng", "--without-libzstd", "--without-libselinux", env=env,
  )
  for folder in FOLDERS:
    build.make(os.path.join(source, folder), env=env)
    build.install(os.path.join(source, folder), env=env)


def packed(data, kind):
  if kind == "gz":
    return gzip.compress(data, 9, mtime=0)
  if kind == "xz":
    return lzma.compress(data, format=lzma.FORMAT_XZ, check=lzma.CHECK_CRC64)
  return bz2.compress(data, 9)


def tarred(entries):
  buffer = io.BytesIO()
  with tarfile.open(fileobj=buffer, mode="w", format=tarfile.GNU_FORMAT) as tar:
    for name, mode, data in sorted(entries):
      info = tarfile.TarInfo(name)
      info.mode, info.mtime, info.uname, info.gname = mode, int(tools.EPOCH), "root", "root"
      if data is None:
        info.type = tarfile.DIRTYPE
      elif isinstance(data, str):
        info.type, info.linkname = tarfile.SYMTYPE, data
      else:
        info.size = len(data)
      tar.addfile(info, io.BytesIO(data) if isinstance(data, bytes) else None)
  return buffer.getvalue()


def archived(members):
  out = b"!<arch>\n"
  for name, data in members:
    head = "%-16s%-12s%-6s%-6s%-8s%-10s`\n" % (name, tools.EPOCH, 0, 0, 100644, len(data))
    out += head.encode() + data + b"\n" * (len(data) % 2)
  return out


def trial(here, version, control_kind, data_kind):
  with open(os.path.join(here, "trial-control")) as handle:
    control = handle.read().format(name=TRIAL, version=version, architecture=ARCHITECTURE)
  with open(os.path.join(here, "trial-script"), "rb") as handle:
    script = handle.read()
  noted = (version + "\n").encode()
  sums = "%s  %s/version\n" % (hashlib.md5(noted).hexdigest(), SHARED.lstrip("/"))
  shared = "." + SHARED
  data = [
    ("./", 0o755, None), ("./etc/", 0o755, None), ("." + CONFFILE, 0o644, b"checked = yes\n"),
    ("./usr/", 0o755, None), ("./usr/share/", 0o755, None), (shared + "/", 0o755, None),
    (shared + "/version", 0o644, noted), (shared + "/latest", 0o777, "version"),
  ]
  meta = [
    ("./", 0o755, None), ("./control", 0o644, control.encode()),
    ("./conffiles", 0o644, (CONFFILE + "\n").encode()), ("./md5sums", 0o644, sums.encode()),
  ]
  meta += [("./" + name, 0o755, script) for name in TRIAL_SCRIPTS]
  return archived([
    ("debian-binary", b"2.0\n"),
    ("control.tar." + control_kind, packed(tarred(meta), control_kind)),
    ("data.tar." + data_kind, packed(tarred(data), data_kind)),
  ])


def helper_first(entry):
  return entry["path"] not in HELPER_NEEDS


def build(out, here):
  programs = ["/usr/bin/" + name for name in PROGRAMS]
  with tools.Tree(NAME) as stage:
    links = tools.take(stage, out, programs + [HELPER] + HELPER_NEEDS)
  tools.seal(out)
  tools.inspect(out, needs=NEEDS, links=links, forbid=SYSTEM_LIBRARIES)
  checks = os.path.join(out, "checks")
  os.makedirs(checks)
  shutil.copyfile(os.path.join(here, CHECK), os.path.join(checks, CHECK))
  for version, control_kind, data_kind in TRIALS:
    name = "%s_%s_%s.deb" % (TRIAL, version, ARCHITECTURE)
    with open(os.path.join(checks, name), "wb") as handle:
      handle.write(trial(here, version, control_kind, data_kind))
  tools.write_manifest(out, {
    "id": "dpkg",
    "title": "dpkg",
    "version": VERSION,
    "about": (
      "dpkg %s in place of %s: dpkg, dpkg-deb, dpkg-query, dpkg-split, dpkg-divert, "
      "dpkg-statoverride, dpkg-trigger, update-alternatives, dselect and "
      "dpkg-maintscript-helper in /usr/bin, with %s and %s, which the new helper needs; it "
      "still names the architecture %s, still runs a package's extrainst_ script as Cydia's "
      "dpkg did, and links Fleet Finch's zlib, libbz2, liblzma and ncursesw. The package "
      "records in /var/lib/dpkg and the old tables in /usr/share/dpkg stay as they are."
      % (VERSION, STOCK, REALPATH, REPORTING, ARCHITECTURE)
    ),
    "source": "%s, %s; %s, %s" % (ARCHIVE, PAGE, MD_ARCHIVE, MD_PAGE),
    "needs": ["zlib", "bzip2", "xz", "ncurses"],
    "upgrades": ["dpkg"],
    "files": sorted(tools.listed(out), key=helper_first),
    "links": links,
    "checks": [
      {"kind": "runs", "program": program, "arguments": ["--version"], "prints": VERSION,
       "status": 0}
      for program in programs + [REALPATH, HELPER]
    ] + [
      {"kind": "runs", "program": programs[0], "arguments": ["--print-architecture"],
       "prints": ARCHITECTURE, "status": 0},
      {"kind": "script", "path": "checks/" + CHECK, "prints": PASSED},
    ],
  })
  print("  dpkg %s: %s" % (VERSION, ", ".join(programs + [HELPER] + HELPER_NEEDS)))
