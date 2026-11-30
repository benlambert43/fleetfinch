import tools

NAME = "07-readline"
VERSION = "8.3"
PAGE = "https://tiswww.case.edu/php/chet/readline/rltop.html"
FOLDER = "https://ftp.gnu.org/gnu/readline/"
ARCHIVE = "readline-" + VERSION + ".tar.gz"
URL = FOLDER + ARCHIVE
SHA256 = "fe5383204467828cd495ee8d1d3c037a7eba1389c22bc6a041f627976f9061cc"
PATCHES = FOLDER + "readline-" + VERSION + "-patches/"
PATCH_SHA256 = {
  "readline83-001": "21f0a03106dbe697337cd25c70eb0edbaa2bdb6d595b45f83285cdd35bac84de",
  "readline83-002": "e27364396ba9f6debf7cbaaf1a669e2b2854241ae07f7eca74ca8a8ba0c97472",
  "readline83-003": "72dee13601ce38f6746eb15239999a7c56f8e1ff5eb1ec8153a1f213e4acdb29",
  "readline83-004": "1f189c4566aa35950964647b9ec3be1a821e42b86048129c63eb7f9d4d2f5a74",
  "readline83-005": "5481adbe161c9f6ba972c74db9e18c7aa351d3df3035cc4a673a1aa06247d1c6",
  "readline83-006": "4ebd261a608287796e171af0ea9af5a1e3122e46672accda2484b6698c47c1a4",
}
NEEDS = ["06-ncurses"]
STOCK = "6.0"
ABI = "8"
LIBRARIES = ["history", "readline"]
TERMINAL = "ncursesw"
CACHED = "/usr/lib/libncurses.5.4.dylib"
SETTINGS = ["SHLIB_LIBS=-l" + TERMINAL, "SHOBJ_LDFLAGS=-dynamiclib -dynamic"]


def library(name):
  return tools.LIBRARIES + "/lib" + name + "." + ABI + ".dylib"


def built(name):
  return tools.LIBRARIES + "/lib" + name + "." + VERSION + ".dylib"


def stage(build):
  source = build.unpack(tools.fetch(URL, SHA256, ARCHIVE))
  fixes = [tools.fetch(PATCHES + name, sha256, name) for name, sha256 in PATCH_SHA256.items()]
  build.patch(source, *fixes, strip=0)
  env = build.environment(
    bash_cv_termcap_lib="lib" + TERMINAL, ac_cv_func_chown_works="yes",
    ac_cv_func_strcoll_works="yes", bash_cv_func_sigsetjmp="missing",
    bash_cv_wcwidth_broken="yes",
  )
  build.configure(
    source, "--prefix=/usr", "--libdir=" + tools.LIBRARIES, "--disable-static",
    "--disable-install-examples", env=env,
  )
  build.make(source, *SETTINGS, env=env)
  build.install(source, "install", *SETTINGS, env=env)


def build(out, here):
  renames = {built(name): library(name) for name in LIBRARIES}
  with tools.Tree(NAME) as stage:
    tools.take(stage, out, list(renames), renames=renames)
  tools.seal(out)
  tools.inspect(out, needs=NEEDS, forbid=[CACHED])
  patches = list(PATCH_SHA256)
  tools.write_manifest(out, {
    "id": "readline",
    "title": "readline",
    "version": VERSION,
    "about": (
      "GNU readline %s with its %d official patches: libreadline and libhistory in %s, linked "
      "against the %s of the ncurses upgrade. The %s libraries in /usr/lib and their links stay "
      "as they are, since the old bash links them until its own upgrade."
      % (VERSION, len(patches), tools.LIBRARIES, TERMINAL, STOCK)
    ),
    "source": "%s and %s to %s, %s" % (ARCHIVE, patches[0], patches[-1], PAGE),
    "needs": ["ncurses"],
    "upgrades": ["readline"],
    "files": tools.listed(out),
    "links": [],
    "checks": [
      {"kind": "loads", "library": library("readline"), "symbol": "rl_library_version",
       "prints": VERSION, "variable": True},
      {"kind": "loads", "library": library("history"), "symbol": "add_history", "call": False},
      {"kind": "loads", "library": library("history"), "symbol": "read_history", "call": False},
      {"kind": "loads", "library": library("history"), "symbol": "write_history", "call": False},
    ],
  })
  print("  readline %s: %s" % (VERSION, ", ".join(library(name) for name in LIBRARIES)))
