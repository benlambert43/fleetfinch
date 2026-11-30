import os
import shutil

import tools

HERE = os.path.dirname(os.path.abspath(__file__))
NAME = "12-tar"
VERSION = "1.35"
PAGE = "https://www.gnu.org/software/tar/"
ARCHIVE = "tar-" + VERSION + ".tar.gz"
URL = "https://ftp.gnu.org/gnu/tar/" + ARCHIVE
SHA256 = "14d55e32063ea9526e057fbf35fcabd53378e769787eff7919c3755b02d2b57e"
NEEDS = []
PATCHES = ["link-iconv.patch"]
STOCK = "1.29"
PROGRAM = "/bin/tar"
RMT = "/usr/libexec/rmt"
REMOTE_SHELL = "/usr/bin/ssh"
SHIPPED = [PROGRAM, RMT]
CHECK = "round-trip.sh"
PASSED = "tar round trip passed"


def stage(build):
  source = build.unpack(tools.fetch(URL, SHA256, ARCHIVE))
  build.patch(source, *[os.path.join(HERE, "patches", each) for each in PATCHES])
  env = build.environment(RSH=REMOTE_SHELL)
  build.configure(
    source, "--prefix=/usr", "--bindir=/bin", "--libexecdir=" + os.path.dirname(RMT),
    "--disable-nls", "--disable-year2038", "--without-posix-acls", "--without-selinux",
    "--without-xattrs", env=env,
  )
  settings = ["ARFLAGS=crS", "rmt_PROGRAMS=rmt"]
  build.make(source, *settings, env=env)
  build.install(source, "install", *settings, env=env)


def build(out, here):
  with tools.Tree(NAME) as stage:
    tools.take(stage, out, SHIPPED)
  tools.seal(out)
  tools.inspect(out)
  os.makedirs(os.path.join(out, "checks"))
  shutil.copyfile(os.path.join(here, CHECK), os.path.join(out, "checks", CHECK))
  tools.write_manifest(out, {
    "id": "tar",
    "title": "tar",
    "version": VERSION,
    "about": (
      "GNU tar %s in place of tar %s: tar in /bin, where the link /usr/bin/tar still points, "
      "and rmt in /usr/libexec. It runs gzip, bzip2, xz and lzma from the PATH as before, and "
      "reaches an archive on another host through %s instead of /usr/bin/rsh, which the "
      "device does not have." % (VERSION, STOCK, REMOTE_SHELL)
    ),
    "source": ARCHIVE + ", " + PAGE,
    "needs": [],
    "upgrades": ["tar"],
    "files": tools.listed(out),
    "links": [],
    "checks": [
      {"kind": "runs", "program": PROGRAM, "arguments": ["--version"],
       "prints": "tar (GNU tar) " + VERSION, "status": 0},
      {"kind": "runs", "program": RMT, "arguments": ["--version"],
       "prints": "rmt (GNU tar) " + VERSION, "status": 0},
      {"kind": "script", "path": "checks/" + CHECK, "prints": PASSED},
    ],
  })
  print("  tar %s: %s and %s" % (VERSION, PROGRAM, RMT))
