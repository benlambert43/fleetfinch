import os
import shutil

import tools

HERE = os.path.dirname(os.path.abspath(__file__))
NAME = "09-bzip2"
VERSION = "1.0.8"
PAGE = "https://sourceware.org/bzip2"
ARCHIVE = "bzip2-" + VERSION + ".tar.gz"
URL = "https://sourceware.org/pub/bzip2/" + ARCHIVE
SHA256 = "ab5a03176ee106d3f0fa90e381da478ddae405918153cca248e682cd0c4a2269"
NEEDS = []
PATCHES = ["bzip2recover-format.patch"]
LIBRARY = tools.LIBRARIES + "/libbz2.1.0.dylib"
COMPATIBLE = "1.0.0"
STOCK = "1.0.6"
SYSTEM_LIBRARY = "/usr/lib/libbz2.1.0.dylib"
PARTS = ["blocksort", "huffman", "crctable", "randtable", "compress", "decompress", "bzlib"]
MADE = {
  "libbz2.1.0.dylib": LIBRARY,
  "bzip2": "/bin/bzip2",
  "bzip2recover": "/bin/bzip2recover",
  "bzlib.h": "/usr/include/bzlib.h",
}
LINKS = {
  "/bin/bunzip2": "bzip2",
  "/bin/bzcat": "bzip2",
  tools.LIBRARIES + "/libbz2.dylib": "libbz2.1.0.dylib",
}
SHIPPED = [LIBRARY, "/bin/bzip2", "/bin/bunzip2", "/bin/bzcat", "/bin/bzip2recover"]
CHECK = "round-trip.sh"
PASSED = "bzip2 round trip passed"


def stage(build):
  source = build.unpack(tools.fetch(URL, SHA256, ARCHIVE))
  build.patch(source, *[os.path.join(HERE, "patches", each) for each in PATCHES])
  objects = [part + ".o" for part in PARTS]
  build.make(source, "CC=ios-cc", "CFLAGS=" + " ".join(build.cflags), *objects, "bzip2.o",
             "bzip2recover.o")
  build.run(["ios-cc", "-dynamiclib", "-install_name", LIBRARY, "-compatibility_version",
             COMPATIBLE, "-current_version", VERSION, "-o", "libbz2.1.0.dylib", *objects],
            cwd=source)
  build.run(["ios-cc", "-o", "bzip2", "bzip2.o", "libbz2.1.0.dylib"], cwd=source)
  build.run(["ios-cc", "-o", "bzip2recover", "bzip2recover.o"], cwd=source)
  for made, device in MADE.items():
    target = os.path.join(build.stage, device.lstrip("/"))
    os.makedirs(os.path.dirname(target), exist_ok=True)
    shutil.copy(os.path.join(source, made), target)
  for device, target in LINKS.items():
    os.symlink(target, os.path.join(build.stage, device.lstrip("/")))


def libraries_first(entry):
  return not entry["path"].startswith(tools.LIBRARIES + "/")


def build(out, here):
  with tools.Tree(NAME) as stage:
    links = tools.take(stage, out, SHIPPED)
  tools.seal(out)
  tools.inspect(out, links=links, forbid=[SYSTEM_LIBRARY])
  os.makedirs(os.path.join(out, "checks"))
  shutil.copyfile(os.path.join(here, CHECK), os.path.join(out, "checks", CHECK))
  tools.write_manifest(out, {
    "id": "bzip2",
    "title": "bzip2",
    "version": VERSION,
    "about": (
      "bzip2 %s: the bzip2 and bzip2recover programs in /bin, with bunzip2 and bzcat as links "
      "to bzip2, and libbz2 %s as a library of its own name in %s, which the new bzip2 and the "
      "upgraded dpkg link. iOS keeps its libbz2 %s inside the shared library cache, where "
      "Apple's programs and the old dpkg-deb go on using it, and the old links to it in /usr/lib "
      "stay as they are." % (VERSION, VERSION, tools.LIBRARIES, STOCK)
    ),
    "source": ARCHIVE + ", " + PAGE,
    "needs": [],
    "upgrades": ["bzip2"],
    "files": sorted(tools.listed(out), key=libraries_first),
    "links": links,
    "checks": [
      {"kind": "loads", "library": LIBRARY, "symbol": "BZ2_bzlibVersion", "prints": VERSION},
      {"kind": "runs", "program": "/bin/bzip2", "arguments": ["--help"],
       "prints": "Version " + VERSION, "status": 0},
      {"kind": "runs", "program": "/bin/bzip2recover", "arguments": [],
       "prints": "bzip2recover " + VERSION, "status": 1},
      {"kind": "script", "path": "checks/" + CHECK, "prints": PASSED},
    ],
  })
  print("  bzip2 %s: /bin/bzip2, /bin/bzip2recover, %s" % (VERSION, LIBRARY))
