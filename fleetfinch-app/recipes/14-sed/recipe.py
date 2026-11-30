import os
import shutil

import tools

NAME = "14-sed"
VERSION = "4.10"
PAGE = "https://www.gnu.org/software/sed/"
ARCHIVE = "sed-" + VERSION + ".tar.gz"
URL = "https://ftp.gnu.org/gnu/sed/" + ARCHIVE
SHA256 = "4d179ffaf92ec4dcec541f7c032be1c3b9a1856f4970adb95a505221702f5277"
NEEDS = []
STOCK = "4.1.5"
PROGRAM = "/bin/sed"
SETTINGS = ["ARFLAGS=crS"]
CHECK = "in-place.sh"
PASSED = "sed in place passed"
SAMPLE = "printf 'one\\nfinch-fleet\\nthree\\n' | /bin/sed -n -E 's/^([a-z]+)-([a-z]+)$/\\2 \\1 passed/p'"


def stage(build):
  source = build.unpack(tools.fetch(URL, SHA256, ARCHIVE))
  build.configure(
    source, "--prefix=/usr", "--bindir=/bin", "--disable-nls", "--disable-acl",
    "--disable-xattr", "--without-selinux", "--disable-dependency-tracking",
  )
  build.make(source, *SETTINGS)
  build.install(source, "install", *SETTINGS)


def build(out, here):
  with tools.Tree(NAME) as stage:
    tools.take(stage, out, [PROGRAM])
  tools.seal(out)
  tools.inspect(out)
  os.makedirs(os.path.join(out, "checks"))
  shutil.copyfile(os.path.join(here, CHECK), os.path.join(out, "checks", CHECK))
  tools.write_manifest(out, {
    "id": "sed",
    "title": "sed",
    "version": VERSION,
    "about": (
      "GNU sed %s in place of GNU sed %s at %s, the only file the old package had. It is "
      "built without translations and without support for ACLs, extended attributes and "
      "SELinux, so that, as with the old one, sed -i keeps a file's owner and mode but not "
      "an ACL."
      % (VERSION, STOCK, PROGRAM)
    ),
    "source": ARCHIVE + ", " + PAGE,
    "needs": [],
    "upgrades": ["sed"],
    "files": tools.listed(out),
    "links": [],
    "checks": [
      {"kind": "runs", "program": PROGRAM, "arguments": ["--version"],
       "prints": "(GNU sed) " + VERSION, "status": 0},
      {"kind": "runs", "program": "/bin/sh", "arguments": ["-c", SAMPLE],
       "prints": "fleet finch passed", "status": 0},
      {"kind": "script", "path": "checks/" + CHECK, "prints": PASSED},
    ],
  })
  print("  sed %s: %s" % (VERSION, PROGRAM))
