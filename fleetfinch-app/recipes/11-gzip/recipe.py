import os
import shutil

import tools

NAME = "11-gzip"
VERSION = "1.15"
PAGE = "https://www.gnu.org/software/gzip/"
ARCHIVE = "gzip-" + VERSION + ".tar.gz"
URL = "https://ftp.gnu.org/gnu/gzip/" + ARCHIVE
SHA256 = "545886cf57fa88a65e967fbf705903d7fcb2567c82c7342493e82e8d7b1a210b"
NEEDS = []
STOCK = "1.6"
GREP = "/bin/grep"
PROGRAM = "/bin/gzip"
SCRIPTS = [
  "gunzip", "uncompress", "zcat", "zcmp", "zdiff", "zegrep", "zfgrep", "zforce", "zgrep",
  "zless", "zmore", "znew", "gzexe",
]
SHIPPED = [PROGRAM] + ["/bin/" + name for name in SCRIPTS]
CHECK = "round-trip.sh"
PASSED = "gzip round trip passed"


def stage(build):
  source = build.unpack(tools.fetch(URL, SHA256, ARCHIVE))
  env = build.environment(ac_cv_prog_LESS="less", ac_cv_path_shell="/bin/sh")
  build.configure(source, "--prefix=/usr", "--bindir=/bin", env=env)
  settings = ["ARFLAGS=crS", "GREP=" + GREP]
  build.make(source, *settings, env=env)
  build.install(source, "install", *settings, env=env)


def program_first(entry):
  return (entry["path"] != PROGRAM, entry["path"])


def build(out, here):
  with tools.Tree(NAME) as stage:
    tools.take(stage, out, SHIPPED)
  tools.seal(out)
  tools.inspect(out)
  os.makedirs(os.path.join(out, "checks"))
  shutil.copyfile(os.path.join(here, CHECK), os.path.join(out, "checks", CHECK))
  tools.write_manifest(out, {
    "id": "gzip",
    "title": "gzip",
    "version": VERSION,
    "about": (
      "gzip %s in place of gzip %s: the gzip program in /bin and the scripts beside it, %s and "
      "%s, which find gzip on the PATH and grep at %s. A few uses call tools the device gained "
      "only with the coreutils and less upgrades: zless calls less, zmore calls more, programs "
      "packed by gzexe call tail and basename, and zdiff given one file and zgrep given options "
      "run together, such as -in, call expr."
      % (VERSION, STOCK, ", ".join(SCRIPTS[:-1]), SCRIPTS[-1], GREP)
    ),
    "source": ARCHIVE + ", " + PAGE,
    "needs": [],
    "upgrades": ["gzip"],
    "files": sorted(tools.listed(out), key=program_first),
    "links": [],
    "checks": [
      {"kind": "runs", "program": PROGRAM, "arguments": ["--version"],
       "prints": "gzip " + VERSION, "status": 0},
      {"kind": "script", "path": "checks/" + CHECK, "prints": PASSED},
    ],
  })
  print("  gzip %s: %s and %d scripts in /bin" % (VERSION, PROGRAM, len(SCRIPTS)))
