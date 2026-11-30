import os

import tools

NAME = "03-zlib"
VERSION = "1.4"
PAGE = "https://github.com/madler/zlib"
ARCHIVE = "zlib-" + VERSION + ".tar.gz"
URL = PAGE + "/releases/download/v" + VERSION + "/" + ARCHIVE
SHA256 = "02dd159783677a749c04adbdd02b55b8a2bcc7e054f51b76b549199a916ad584"
LIBRARY = tools.LIBRARIES + "/libz.1.dylib"
BUILT = tools.LIBRARIES + "/libz." + VERSION + ".dylib"


def stage(build):
  source = build.unpack(tools.fetch(URL, SHA256, ARCHIVE))
  env = build.environment(CHOST=tools.HOST)
  build.run(
    ["./configure", "--prefix=/usr", "--libdir=" + tools.LIBRARIES, "--includedir=/usr/include"],
    cwd=source, env=env,
  )
  build.make(source, "libz.a", "libz." + VERSION + ".dylib", env=env)
  build.install(source, env=env)


def build(out, here):
  with tools.Tree(NAME) as stage:
    tools.take(stage, out, [BUILT], renames={BUILT: LIBRARY})
  tools.seal(out)
  tools.inspect(out)
  tools.write_manifest(out, {
    "id": "zlib",
    "title": "zlib",
    "version": VERSION,
    "about": (
      "Fleet Finch's own zlib %s, as a library of its own name in %s. iOS keeps its zlib %s "
      "inside the shared library cache, where a newer file cannot replace it, so Apple's "
      "programs go on using that one; the upgraded OpenSSH and dpkg link this one."
      % (VERSION, tools.LIBRARIES, "1.2.5")
    ),
    "source": ARCHIVE + ", " + PAGE,
    "needs": [],
    "upgrades": [],
    "files": tools.listed(out),
    "links": [],
    "checks": [
      {"kind": "loads", "library": LIBRARY, "symbol": "zlibVersion", "prints": VERSION},
    ],
  })
  print("  zlib %s: %s" % (VERSION, LIBRARY))
