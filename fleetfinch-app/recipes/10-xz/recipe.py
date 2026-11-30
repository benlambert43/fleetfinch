import os
import shutil

import tools

HERE = os.path.dirname(os.path.abspath(__file__))
NAME = "10-xz"
VERSION = "5.8.4"
PAGE = "https://github.com/tukaani-project/xz"
ARCHIVE = "xz-" + VERSION + ".tar.gz"
URL = PAGE + "/releases/download/v" + VERSION + "/" + ARCHIVE
SHA256 = "0014c7886930454fe8bd4228665b51af55eeae560ea135c9c4cd33f55b2591d9"
NEEDS = []
PATCHES = ["scripts-without-expr.patch"]
LIBRARY = tools.LIBRARIES + "/liblzma.5.dylib"
SYSTEM_LIBRARY = "/usr/lib/liblzma.5.dylib"
SYSTEM_VERSION = "5.0.5"
STOCK = "4.32.7"
PROGRAMS = ["xz", "xzdec", "lzmadec", "lzmainfo", "xzdiff", "xzgrep", "xzmore"]
LINKS = [
  "unxz", "xzcat", "lzma", "unlzma", "lzcat", "xzcmp", "lzdiff", "lzcmp", "xzegrep", "xzfgrep",
  "lzgrep", "lzegrep", "lzfgrep", "lzmore",
]
PAGER = {"path": "/usr/bin/lzless", "target": "xzmore"}
CHECK = "round-trip.sh"
PASSED = "xz round trip passed"


def stage(build):
  source = build.unpack(tools.fetch(URL, SHA256, ARCHIVE))
  build.patch(source, *[os.path.join(HERE, "patches", each) for each in PATCHES])
  env = build.environment(gl_cv_posix_shell="/bin/sh")
  build.configure(
    source, "--prefix=/usr", "--libdir=" + tools.LIBRARIES, "--disable-static", "--disable-nls",
    "--disable-doc", "--enable-threads=posix", env=env,
  )
  build.make(source, env=env)
  build.install(source, env=env)
  os.remove(os.path.join(build.stage, tools.LIBRARIES.lstrip("/"), "liblzma.la"))


def libraries_first(entry):
  return (entry["path"] != LIBRARY, entry["path"])


def build(out, here):
  wanted = [LIBRARY] + ["/usr/bin/" + name for name in PROGRAMS + LINKS]
  with tools.Tree(NAME) as stage:
    links = tools.take(stage, out, wanted)
  links = sorted(links + [PAGER], key=lambda each: each["path"])
  tools.seal(out)
  tools.inspect(out, links=links, forbid=[SYSTEM_LIBRARY])
  os.makedirs(os.path.join(out, "checks"))
  shutil.copyfile(os.path.join(here, CHECK), os.path.join(out, "checks", CHECK))
  tools.write_manifest(out, {
    "id": "xz",
    "title": "XZ Utils",
    "version": VERSION,
    "about": (
      "XZ Utils %s in place of LZMA Utils %s: xz, xzdec, lzmadec, lzmainfo and the scripts "
      "xzdiff, xzgrep and xzmore in /usr/bin, where lzma, unlzma and lzcat become links to xz "
      "and the old lz scripts links to the new ones, and liblzma %s as a library of its own "
      "name in %s, which these programs and the upgraded dpkg link. The old liblzmadec stays "
      "in /usr/lib, and iOS keeps its liblzma %s inside the shared library cache, where "
      "Apple's programs go on using it."
      % (VERSION, STOCK, VERSION, tools.LIBRARIES, SYSTEM_VERSION)
    ),
    "source": ARCHIVE + ", " + PAGE,
    "needs": [],
    "upgrades": ["lzma"],
    "files": sorted(tools.listed(out), key=libraries_first),
    "links": links,
    "checks": [
      {"kind": "loads", "library": LIBRARY, "symbol": "lzma_version_string", "prints": VERSION},
      {"kind": "runs", "program": "/usr/bin/xz", "arguments": ["--version"],
       "prints": "xz (XZ Utils) " + VERSION, "status": 0},
      {"kind": "script", "path": "checks/" + CHECK, "prints": PASSED},
    ],
  })
  print("  XZ Utils %s: /usr/bin/xz, /usr/bin/xzdec, /usr/bin/lzmadec, /usr/bin/lzmainfo, %s"
        % (VERSION, LIBRARY))
