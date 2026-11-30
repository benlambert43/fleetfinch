import os
import shutil

import tools

NAME = "23-shell-cmds"
VERSION = "329"
TAG = "shell_cmds-" + VERSION
PAGE = "https://github.com/apple-oss-distributions/shell_cmds"
ARCHIVE = TAG + ".tar.gz"
URL = PAGE + "/archive/refs/tags/" + ARCHIVE
SHA256 = "aac04685b104840b72128ff0cc33bea690380bb27d99760aa5f0153467839713"
NEEDS = []
HERE = os.path.dirname(os.path.abspath(__file__))
STOCK = "118"
FOLDER = "/usr/bin/"
PROGRAMS = ["killall", "renice", "script", "time", "which"]
COMPILE = ["-std=gnu99", "-fno-common", "-D__FBSDID=__RCSID"]
LINK = ["-Wl,-dead_strip"]
CHECK = "programs.sh"
PASSED = "shell-cmds checks passed"


def stage(build):
  source = build.unpack(tools.fetch(URL, SHA256, ARCHIVE))
  build.patch(source, os.path.join(HERE, "patches", "ios9.diff"))
  objects = os.path.join(build.root, "objects")
  folder = os.path.join(build.stage, FOLDER.strip("/"))
  os.makedirs(objects)
  os.makedirs(folder)
  for name in PROGRAMS:
    made = os.path.join(objects, name + ".o")
    build.run(["ios-cc"] + build.cflags + COMPILE +
              ["-c", os.path.join(source, name, name + ".c"), "-o", made])
    build.run(["ios-cc"] + LINK + ["-o", os.path.join(folder, name), made])


def build(out, here):
  with tools.Tree(NAME) as stage:
    tools.take(stage, out, [FOLDER + name for name in PROGRAMS])
  tools.seal(out)
  tools.inspect(out)
  os.makedirs(os.path.join(out, "checks"))
  shutil.copyfile(os.path.join(here, CHECK), os.path.join(out, "checks", CHECK))
  tools.write_manifest(out, {
    "id": "shell-cmds",
    "title": "shell-cmds",
    "version": VERSION,
    "about": (
      "Apple's shell_cmds %s in place of shell_cmds %s: killall, renice, script, time and which "
      "in %s, the five programs the old package left on the device. killall keeps its options "
      "and exit statuses but prints signal names in lower case, as macOS does; time measures "
      "real time as Apple's CLOCK_MONOTONIC does, as the time of day less the time the system "
      "started, since iOS 9 has no clock_gettime, and its -l leaves out the instruction, cycle "
      "and peak memory counts that iOS 9 does not keep."
      % (VERSION, STOCK, FOLDER.rstrip("/"))
    ),
    "source": ARCHIVE + ", " + PAGE,
    "needs": [],
    "upgrades": ["shell-cmds"],
    "files": tools.listed(out),
    "links": [],
    "checks": [
      {"kind": "runs", "program": FOLDER + "which", "arguments": ["sh"], "prints": "/bin/sh",
       "status": 0},
      {"kind": "runs", "program": FOLDER + "killall", "arguments": ["-l"], "status": 0},
      {"kind": "script", "path": "checks/" + CHECK, "prints": PASSED},
    ],
  })
  print("  shell_cmds %s: %s" % (VERSION, ", ".join(FOLDER + name for name in PROGRAMS)))
