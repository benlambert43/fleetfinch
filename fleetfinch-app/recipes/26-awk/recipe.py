import os
import shutil

import tools

HERE = os.path.dirname(os.path.abspath(__file__))
NAME = "26-awk"
VERSION = "20261106"
PAGE = "https://github.com/onetrueawk/awk"
ARCHIVE = "awk-" + VERSION + ".tar.gz"
URL = PAGE + "/archive/refs/tags/" + VERSION + ".tar.gz"
SHA256 = "1b354fe6fa0089a959ef912085e7a064236d15a7d3c9e6ce86456c3b87d3f464"
YACC = "byacc-20260126"
YACC_PAGE = "https://invisible-island.net/byacc/"
YACC_ARCHIVE = YACC + ".tgz"
YACC_URL = "https://invisible-island.net/archives/byacc/" + YACC_ARCHIVE
YACC_SHA256 = "b618c5fb44c2f5f048843db90f7d1b24f78f47b07913c8c7ba8c942d3eb24b00"
NEEDS = []
PATCHES = ["integer-conversions.patch", "math-errors.patch", "ieee-arithmetic.patch"]
STACK = "-Wl,-stack_size,0x800000"
PROGRAM = "/usr/bin/awk"
CHECK = "one-liners.sh"
PASSED = "awk one-liners passed"


def stage(build):
  source = build.unpack(tools.fetch(URL, SHA256, ARCHIVE))
  build.patch(source, *[os.path.join(HERE, "patches", each) for each in PATCHES])
  yacc = build.unpack(tools.fetch(YACC_URL, YACC_SHA256, YACC_ARCHIVE),
                      os.path.join(build.root, "yacc"))
  host = build.environment(CC="cc", CPP="cc -E")
  build.run(["./configure", "--disable-btyacc"], cwd=yacc, env=host)
  build.make(yacc, env=host)
  build.make(
    source, "CC=ios-cc", "HOSTCC=cc", "CFLAGS=" + " ".join(build.cflags),
    "YACC=" + os.path.join(yacc, "yacc") + " -d -b awkgram", "ALLOC=" + STACK, jobs=False,
  )
  folder = os.path.join(build.stage, os.path.dirname(PROGRAM).lstrip("/"))
  os.makedirs(folder)
  shutil.copy(os.path.join(source, "a.out"), os.path.join(folder, os.path.basename(PROGRAM)))


def build(out, here):
  with tools.Tree(NAME) as stage:
    tools.take(stage, out, [PROGRAM])
  tools.seal(out)
  tools.inspect(out)
  os.makedirs(os.path.join(out, "checks"))
  shutil.copyfile(os.path.join(here, CHECK), os.path.join(out, "checks", CHECK))
  tools.write_manifest(out, {
    "id": "awk",
    "title": "awk",
    "version": VERSION,
    "about": (
      "The One True Awk, release %s, as %s, where macOS keeps its awk. The device had no awk "
      "before, and nothing else is added. iOS has no locale data, so awk works a byte at a "
      "time, as in the C locale: length counts bytes, and toupper and tolower change only "
      "ASCII letters. system(), getline from a command and printing to a command run the "
      "command with /bin/sh. Three small changes make it answer as awk does elsewhere: "
      "printf's integer conversions and srand turn a number into a 64-bit integer first, "
      "taking the nearest one for a number beyond that range and, where an unsigned value is "
      "wanted, the two's complement of a negative number, where the armv7 processor would "
      "make other values of them; log, exp and ^ warn of results out of range, which iOS's "
      "maths library does not signal; and arithmetic keeps numbers below the normal range "
      "and the sign of NaN. Its main thread has 8 MB of stack, as on macOS, rather than "
      "iOS's 1 MB, so that functions can recurse as deeply as they can there."
      % (VERSION, PROGRAM)
    ),
    "source": "%s, %s; its grammar made with %s, %s" % (ARCHIVE, PAGE, YACC_ARCHIVE, YACC_PAGE),
    "needs": [],
    "upgrades": [],
    "files": tools.listed(out),
    "links": [],
    "checks": [
      {"kind": "runs", "program": PROGRAM, "arguments": ["--version"],
       "prints": "awk version " + VERSION, "status": 0},
      {"kind": "script", "path": "checks/" + CHECK, "prints": PASSED},
    ],
  })
  print("  awk %s: %s" % (VERSION, PROGRAM))
