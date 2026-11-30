import os
import shutil

import tools

HERE = os.path.dirname(os.path.abspath(__file__))
NAME = "15-grep"
VERSION = "3.12"
PAGE = "https://www.gnu.org/software/grep/"
ARCHIVE = "grep-" + VERSION + ".tar.xz"
URL = "https://ftp.gnu.org/gnu/grep/" + ARCHIVE
SHA256 = "2649b27c0e90e632eadcd757be06c6e9a4f48d941de51e7c0f83ff76408a07b9"
NEEDS = []
PATCHES = ["egrep-without-warning.patch", "stackvma-without-macos-headers.patch"]
STOCK = "2.5.4"
PROGRAM = "/bin/grep"
SCRIPTS = ["/bin/egrep", "/bin/fgrep"]
SETTINGS = ["ARFLAGS=crS"]
CHECK = "options.sh"
PASSED = "grep options passed"
SAMPLE = "printf 'fleet\\nfinch-fleet passed\\n' | /bin/egrep '^(finch|fleet)-[a-z]+ passed$'"


def stage(build):
  source = build.unpack(tools.fetch(URL, SHA256, ARCHIVE))
  build.patch(source, *[os.path.join(HERE, "patches", each) for each in PATCHES])
  build.configure(
    source, "--prefix=/usr", "--bindir=/bin", "--disable-nls", "--disable-perl-regexp",
    "--disable-year2038", "--disable-dependency-tracking",
  )
  build.make(source, *SETTINGS)
  build.install(source, "install", *SETTINGS)


def program_first(entry):
  return (entry["path"] != PROGRAM, entry["path"])


def build(out, here):
  with tools.Tree(NAME) as stage:
    tools.take(stage, out, [PROGRAM] + SCRIPTS)
  tools.seal(out)
  tools.inspect(out)
  os.makedirs(os.path.join(out, "checks"))
  shutil.copyfile(os.path.join(here, CHECK), os.path.join(out, "checks", CHECK))
  tools.write_manifest(out, {
    "id": "grep",
    "title": "grep",
    "version": VERSION,
    "about": (
      "GNU grep %s in place of GNU grep %s: grep in /bin, and egrep and fgrep, which were "
      "programs of their own, as scripts that run %s -E and %s -F without the warning grep's "
      "own scripts print. Like the old one it has no Perl regular expressions and no "
      "translations, and it links only iOS's libSystem, where the old programs also linked "
      "libiconv and libgcc_s."
      % (VERSION, STOCK, PROGRAM, PROGRAM)
    ),
    "source": ARCHIVE + ", " + PAGE,
    "needs": [],
    "upgrades": ["grep"],
    "files": sorted(tools.listed(out), key=program_first),
    "links": [],
    "checks": [
      {"kind": "runs", "program": PROGRAM, "arguments": ["--version"],
       "prints": "(GNU grep) " + VERSION, "status": 0},
      {"kind": "runs", "program": "/bin/sh", "arguments": ["-c", SAMPLE],
       "prints": "finch-fleet passed", "status": 0},
      {"kind": "script", "path": "checks/" + CHECK, "prints": PASSED},
    ],
  })
  print("  grep %s: %s, %s and %s" % (VERSION, PROGRAM, SCRIPTS[0], SCRIPTS[1]))
