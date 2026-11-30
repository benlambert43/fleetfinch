import os
import shutil

import tools

NAME = "18-debianutils"
VERSION = "5.24"
PAGE = "https://salsa.debian.org/debian/debianutils"
ARCHIVE = "debianutils_" + VERSION + ".tar.xz"
URL = "https://deb.debian.org/debian/pool/main/d/debianutils/" + ARCHIVE
SHA256 = "bf79c301ad48e82ddb09d8c0770f6d44294ee9529ae5e54164072f7bf5c57016"
NEEDS = []
STOCK = "3.3.3"
PROGRAM = "/bin/run-parts"
CHECK = "parts.sh"
PASSED = "run-parts passed"


def stage(build):
  source = build.unpack(tools.fetch(URL, SHA256, ARCHIVE))
  build.run(["autoreconf", "-f", "-i"], cwd=source)
  build.configure(source, "--prefix=/usr", "--bindir=/bin", "--disable-dependency-tracking")
  build.make(source, "run-parts")
  build.install(source, "install-binPROGRAMS", "bin_PROGRAMS=run-parts")


def build(out, here):
  with tools.Tree(NAME) as stage:
    tools.take(stage, out, [PROGRAM])
  tools.seal(out)
  tools.inspect(out)
  os.makedirs(os.path.join(out, "checks"))
  shutil.copyfile(os.path.join(here, CHECK), os.path.join(out, "checks", CHECK))
  tools.write_manifest(out, {
    "id": "debianutils",
    "title": "debianutils",
    "version": VERSION,
    "about": (
      "run-parts from debianutils %s in place of the one from debianutils %s at %s, the only "
      "file the old package left on the device; nothing else of debianutils is added. It runs "
      "a folder as the old one did, and it also takes several folders, passes over a missing "
      "folder or a broken link without an error, and ends with the exit status of the last part "
      "that failed instead of 1."
      % (VERSION, STOCK, PROGRAM)
    ),
    "source": ARCHIVE + ", " + PAGE,
    "needs": [],
    "upgrades": ["debianutils"],
    "files": tools.listed(out),
    "links": [],
    "checks": [
      {"kind": "runs", "program": PROGRAM, "arguments": ["--version"],
       "prints": "Debian run-parts program, version " + VERSION, "status": 0},
      {"kind": "script", "path": "checks/" + CHECK, "prints": PASSED},
    ],
  })
  print("  debianutils %s: %s" % (VERSION, PROGRAM))
