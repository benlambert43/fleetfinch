import os
import shutil

import tools

HERE = os.path.dirname(os.path.abspath(__file__))
NAME = "25-less"
VERSION = "710"
PAGE = "https://www.greenwoodsoftware.com/less/"
ARCHIVE = "less-" + VERSION + ".tar.gz"
URL = PAGE + ARCHIVE
SHA256 = "d1008fb78dcae1323ddab664bcb352a61f022b1b131bd8018548e021d975ec7a"
NEEDS = ["06-ncurses"]
PATCHES = ["padding-with-xon.diff"]
CACHED = "/usr/lib/libncurses.5.4.dylib"
TERMINFO = "/usr/share/terminfo"
PROGRAM = "/usr/bin/less"
HELPERS = "/usr/libexec"
SHIPPED = [PROGRAM, HELPERS + "/lessecho", HELPERS + "/less-osc8-open"]
PAGER = {"path": "/usr/bin/more", "target": "less"}
CHECK = "pipes.sh"
PASSED = "less pipes passed"


def stage(build):
  source = build.unpack(tools.fetch(URL, SHA256, ARCHIVE))
  build.patch(source, *[os.path.join(HERE, "patches", each) for each in PATCHES])
  build.configure(
    source, "--prefix=/usr", "--sysconfdir=/etc", "--libexecdir=" + HELPERS,
    "--with-regex=posix",
  )
  build.make(source)
  build.install(source)


def build(out, here):
  with tools.Tree(NAME) as stage:
    tools.take(stage, out, SHIPPED)
  links = [PAGER]
  tools.seal(out)
  tools.inspect(out, needs=NEEDS, links=links, forbid=[CACHED])
  os.makedirs(os.path.join(out, "checks"))
  shutil.copyfile(os.path.join(here, CHECK), os.path.join(out, "checks", CHECK))
  tools.write_manifest(out, {
    "id": "less",
    "title": "less",
    "version": VERSION,
    "about": (
      "less %s, the pager the device did not have, so that zless, zmore, xzmore and lzless can "
      "page: less in /usr/bin, with more beside it as a link to less, as on macOS, and in %s "
      "the helpers lessecho and less-osc8-open, which less runs to expand file names and to "
      "open links. It draws through the ncursesw of the ncurses upgrade, which reads the "
      "terminal descriptions in %s. One change to it: on a terminal with XON/XOFF flow "
      "control, such as vt100, it skips the padding waits that the terminal's description asks "
      "for, as ncurses itself does, since iOS 9 lets each wait of a few milliseconds run to "
      "between 50 and 100 milliseconds. Nothing on the device is replaced, and there is no "
      "lesskey program, since less %s reads lesskey files itself."
      % (VERSION, HELPERS, TERMINFO, VERSION)
    ),
    "source": ARCHIVE + ", " + PAGE,
    "needs": ["ncurses"],
    "upgrades": [],
    "files": tools.listed(out),
    "links": links,
    "checks": [
      {"kind": "runs", "program": PROGRAM, "arguments": ["-V"], "prints": "less " + VERSION,
       "status": 0},
      {"kind": "script", "path": "checks/" + CHECK, "prints": PASSED},
    ],
  })
  print("  less %s: %s, %s, %s and %s" % (VERSION, PROGRAM, PAGER["path"], *SHIPPED[1:]))
