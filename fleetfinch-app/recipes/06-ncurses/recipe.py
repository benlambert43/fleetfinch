import os

import tools

NAME = "06-ncurses"
VERSION = "6.6"
PAGE = "https://invisible-island.net/ncurses/"
ARCHIVE = "ncurses-" + VERSION + ".tar.gz"
URL = "https://ftp.gnu.org/gnu/ncurses/" + ARCHIVE
SHA256 = "355b4cbbed880b0381a04c46617b7656e362585d52e9cf84a67e2009b749ff11"
NEEDS = []
HERE = os.path.dirname(os.path.abspath(__file__))
STOCK = "5.7"
ABI = "6"
TERMINFO = "/usr/share/terminfo"
LIBRARIES = ["ncursesw", "formw", "menuw", "panelw"]
PROGRAMS = ["clear", "infocmp", "tic", "toe", "tput", "tset"]
LINKS = ["captoinfo", "infotocap", "reset"]
ALIASES = {
  "ncursesw": ["ncurses", "curses", "termcap", "tinfo", "tinfow"],
  "formw": ["form"],
  "menuw": ["menu"],
  "panelw": ["panel"],
}
CACHED = "/usr/lib/libncurses.5.4.dylib"


def library(name):
  return tools.LIBRARIES + "/lib" + name + "." + ABI + ".dylib"


def stage(build):
  source = build.unpack(tools.fetch(URL, SHA256, ARCHIVE))
  build.patch(source, os.path.join(HERE, "patches", "ttydev.diff"))
  env = build.environment(cf_cv_func_nanosleep="yes")
  build.configure(
    source, "--prefix=/usr", "--libdir=" + tools.LIBRARIES, "--with-shared", "--without-normal",
    "--without-debug", "--without-cxx", "--without-cxx-binding", "--without-ada",
    "--without-manpages", "--without-tests", "--disable-db-install", "--enable-widec",
    "--enable-pc-files", "--with-pkg-config-libdir=" + tools.LIBRARIES + "/pkgconfig",
    "--with-default-terminfo-dir=" + TERMINFO, "--with-terminfo-dirs=" + TERMINFO,
    "--disable-mixed-case", "--enable-symlinks", "--disable-stripping", "--disable-rpath-hack",
    env=env,
  )
  build.make(source, env=env)
  build.install(source, env=env)
  folder = os.path.join(build.stage, tools.LIBRARIES.lstrip("/"))
  for name, aliases in ALIASES.items():
    for alias in aliases:
      os.symlink(os.path.basename(library(name)), os.path.join(folder, "lib" + alias + ".dylib"))
      os.symlink(name + ".pc", os.path.join(folder, "pkgconfig", alias + ".pc"))
  os.symlink(".", os.path.join(build.stage, "usr", "include", "ncursesw"))


def order(entry):
  first = [library(name) for name in LIBRARIES]
  path = entry["path"]
  return (first.index(path) if path in first else len(first), path)


def build(out, here):
  wanted = [library(name) for name in LIBRARIES]
  wanted += ["/usr/bin/" + name for name in PROGRAMS + LINKS]
  with tools.Tree(NAME) as stage:
    links = tools.take(stage, out, wanted)
  tools.seal(out)
  tools.inspect(out, links=links, forbid=[CACHED])
  tools.write_manifest(out, {
    "id": "ncurses",
    "title": "ncurses",
    "version": VERSION,
    "about": (
      "ncurses %s: the wide-character libraries ncursesw, formw, menuw and panelw in %s, and "
      "clear, infocmp, tic, toe, tput and tset in /usr/bin in place of the %s ones. The %s "
      "libraries in /usr/lib, which dselect still links, and the terminal descriptions in %s "
      "stay as they are, since the old bash and readline read the same descriptions through "
      "iOS's own ncurses %s."
      % (VERSION, tools.LIBRARIES, STOCK, STOCK, TERMINFO, STOCK)
    ),
    "source": ARCHIVE + ", " + PAGE,
    "needs": [],
    "upgrades": ["ncurses"],
    "files": sorted(tools.listed(out), key=order),
    "links": links,
    "checks": [
      {"kind": "loads", "library": library("ncursesw"), "symbol": "curses_version",
       "prints": "ncurses " + VERSION},
      {"kind": "loads", "library": library("formw"), "symbol": "new_form", "call": False},
      {"kind": "loads", "library": library("menuw"), "symbol": "new_menu", "call": False},
      {"kind": "loads", "library": library("panelw"), "symbol": "new_panel", "call": False},
      {"kind": "runs", "program": "/usr/bin/infocmp", "arguments": ["-V"],
       "prints": "ncurses " + VERSION},
      {"kind": "runs", "program": "/usr/bin/tput", "arguments": ["-T", "xterm-256color", "colors"],
       "prints": "256"},
    ],
  })
  print("  ncurses %s: %s" % (VERSION, ", ".join(library(name) for name in LIBRARIES)))
