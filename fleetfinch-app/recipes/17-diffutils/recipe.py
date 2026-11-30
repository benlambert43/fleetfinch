import os
import shutil

import tools

HERE = os.path.dirname(os.path.abspath(__file__))
NAME = "17-diffutils"
VERSION = "3.12"
PAGE = "https://www.gnu.org/software/diffutils/"
ARCHIVE = "diffutils-" + VERSION + ".tar.xz"
URL = "https://ftp.gnu.org/gnu/diffutils/" + ARCHIVE
SHA256 = "7c8b7f9fc8609141fdea9cece85249d308624391ff61dedaf528fcb337727dfd"
NEEDS = []
PATCHES = [
  "stackvma-without-macos-headers.patch", "cmp-l-exit-status.patch",
  "diff-n-missing-first-file.patch", "diff3-x-brackets.patch",
]
MANUALS = ["man/cmp.1", "man/diff.1", "man/diff3.1", "man/sdiff.1"]
STOCK = "2.8.1"
CMP = "/usr/bin/cmp"
DIFF = "/usr/bin/diff"
PR = "/usr/bin/pr"
GUESSES = {"ac_cv_path_PR_PROGRAM": PR, "gl_cv_func_strcasecmp_works": "guessing yes"}
PROGRAMS = [CMP, DIFF, "/usr/bin/diff3", "/usr/bin/sdiff"]
SETTINGS = ["ARFLAGS=crS", "gdiff=" + DIFF]
CHECK = "compare.sh"
PASSED = "diffutils check passed"


def stage(build):
  source = build.unpack(tools.fetch(URL, SHA256, ARCHIVE))
  build.patch(source, *[os.path.join(HERE, "patches", each) for each in PATCHES])
  build.run(["touch"] + MANUALS, cwd=source)
  env = build.environment(**GUESSES)
  build.configure(
    source, "--prefix=/usr", "--disable-nls", "--disable-year2038",
    "--disable-dependency-tracking", env=env,
  )
  build.make(source, *SETTINGS, env=env)
  build.install(source, "install", *SETTINGS, env=env)


def build(out, here):
  with tools.Tree(NAME) as stage:
    tools.take(stage, out, PROGRAMS)
  tools.seal(out)
  tools.inspect(out)
  os.makedirs(os.path.join(out, "checks"))
  shutil.copyfile(os.path.join(here, CHECK), os.path.join(out, "checks", CHECK))
  tools.write_manifest(out, {
    "id": "diffutils",
    "title": "diffutils",
    "version": VERSION,
    "about": (
      "GNU diffutils %s in place of diffutils %s: cmp, diff, diff3 and sdiff in /usr/bin, the "
      "four programs the old package had, built without translations. diff3 and sdiff run %s "
      "by its path, where the old ones took the first diff on the PATH, and as before diff -l "
      "needs %s and sdiff's e command needs ed or EDITOR, which the device does not have."
      % (VERSION, STOCK, DIFF, PR)
    ),
    "source": ARCHIVE + ", " + PAGE,
    "needs": [],
    "upgrades": ["diffutils"],
    "files": tools.listed(out),
    "links": [],
    "checks": [
      {"kind": "runs", "program": DIFF, "arguments": ["--version"],
       "prints": "(GNU diffutils) " + VERSION, "status": 0},
      {"kind": "runs", "program": CMP, "arguments": [CMP, CMP], "status": 0},
      {"kind": "script", "path": "checks/" + CHECK, "prints": PASSED},
    ],
  })
  print("  diffutils %s: %s" % (VERSION, ", ".join(PROGRAMS)))
