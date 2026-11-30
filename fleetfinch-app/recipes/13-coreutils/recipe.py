import os
import shutil

import tools

HERE = os.path.dirname(os.path.abspath(__file__))
NAME = "13-coreutils"
VERSION = "9.12"
PAGE = "https://www.gnu.org/software/coreutils/"
ARCHIVE = "coreutils-" + VERSION + ".tar.xz"
URL = "https://ftp.gnu.org/gnu/coreutils/" + ARCHIVE
SHA256 = "a480198559733e9b3da999e90543ac6f888a2caa544d8d664c5a1f17e528e210"
NEEDS = []
PATCHES = ["uname-hardware-platform.patch"]
STOCK = "8.12"
REPLACED = {
  "/bin": [
    "cat", "chgrp", "chmod", "chown", "cp", "date", "dd", "dir", "echo", "false", "kill", "ln",
    "ls", "mkdir", "mknod", "mktemp", "mv", "pwd", "readlink", "rm", "rmdir", "sleep", "stty",
    "touch", "true", "uname", "vdir",
  ],
  "/usr/bin": ["df", "dirname"],
}
ADDED = {
  "/bin": ["[", "expr", "hostname", "link", "test", "unlink"],
  "/usr/bin": [
    "b2sum", "base32", "base64", "basename", "basenc", "cksum", "comm", "csplit", "cut",
    "dircolors", "du", "env", "expand", "factor", "fmt", "fold", "groups", "head", "hostid", "id",
    "install", "join", "logname", "md5sum", "mkfifo", "nice", "nl", "nohup", "nproc", "numfmt",
    "od", "paste", "pathchk", "pinky", "pr", "printenv", "printf", "ptx", "realpath", "seq",
    "sha1sum", "sha224sum", "sha256sum", "sha384sum", "sha512sum", "shred", "shuf", "sort",
    "split", "stat", "sum", "tac", "tail", "tee", "timeout", "tr", "truncate", "tsort", "tty",
    "unexpand", "uniq", "uptime", "users", "wc", "who", "whoami", "yes",
  ],
}
OPTIONAL = ["hostname", "kill", "uptime"]
SKIPPED = ["arch", "chcon", "chroot", "coreutils", "libstdbuf.so", "runcon", "stdbuf", "sync"]
FOLDERS = {
  name: folder
  for programs in (REPLACED, ADDED) for folder, names in programs.items() for name in names
}
CHECKS = {"everyday.sh": "coreutils check passed", "scripting.sh": "coreutils scripting check passed"}


def stage(build):
  source = build.unpack(tools.fetch(URL, SHA256, ARCHIVE))
  build.patch(source, *[os.path.join(HERE, "patches", each) for each in PATCHES])
  env = build.environment(
    fu_cv_sys_stat_statfs2_bsize="yes", gl_cv_func_working_utimes="yes",
    gl_cv_header_working_fcntl_h="yes", gl_cv_func_getcwd_null="yes",
    gl_cv_func_getcwd_path_max="no, but it is partly working",
    gl_cv_func_getcwd_succeeds_beyond_4k="no", gl_cv_func_fchmodat_works="yes",
  )
  build.configure(
    source, "--prefix=/usr", "--bindir=/bin", "--disable-nls", "--disable-acl",
    "--disable-xattr", "--disable-libsmack", "--disable-libcap", "--without-selinux",
    "--without-openssl", "--without-libgmp", "--disable-year2038", "--disable-rpath",
    "--enable-install-program=" + ",".join(OPTIONAL),
    "--enable-no-install-program=" + ",".join(SKIPPED), env=env,
  )
  build.make(source, "ARFLAGS=crS", env=env)
  build.install(source, "install-exec", "ARFLAGS=crS", env=env)


def listing(names):
  return ", ".join(names[:-1]) + " and " + names[-1]


def build(out, here):
  with tools.Tree(NAME) as stage:
    tools.take(stage, out, ["/bin/" + name for name in FOLDERS], renames={
      "/bin/" + name: folder + "/" + name for name, folder in FOLDERS.items() if folder != "/bin"
    })
  tools.seal(out)
  tools.inspect(out)
  os.makedirs(os.path.join(out, "checks"))
  for each in CHECKS:
    shutil.copyfile(os.path.join(here, each), os.path.join(out, "checks", each))
  replaced = sum(len(names) for names in REPLACED.values())
  added = sum(len(names) for names in ADDED.values())
  tools.write_manifest(out, {
    "id": "coreutils",
    "title": "coreutils",
    "version": VERSION,
    "about": (
      "GNU coreutils %s, each program a program of its own. It replaces the %d programs the old "
      "coreutils-bin %s left on the device: %s in /bin and %s in /usr/bin. It adds the %d the "
      "device never had: %s in /bin and %s in /usr/bin. It leaves out chcon and runcon, which "
      "need SELinux, stdbuf, which works by loading a library into the program it runs, chroot, "
      "since iOS 9 cannot start a program in a changed root, where dyld cannot map the shared "
      "library cache, and arch and sync, which system-cmds has. The old /bin/su stays, since "
      "coreutils no longer has one."
      % (VERSION, replaced, STOCK, listing(REPLACED["/bin"]), listing(REPLACED["/usr/bin"]),
         added, listing(ADDED["/bin"]), listing(ADDED["/usr/bin"]))
    ),
    "source": ARCHIVE + ", " + PAGE,
    "needs": [],
    "upgrades": ["coreutils-bin"],
    "files": tools.listed(out),
    "links": [],
    "checks": [
      {"kind": "runs", "program": "/bin/ls", "arguments": ["--version"],
       "prints": "(GNU coreutils) " + VERSION, "status": 0},
    ] + [
      {"kind": "script", "path": "checks/" + each, "prints": passed}
      for each, passed in CHECKS.items()
    ],
  })
  print("  coreutils %s: %d programs replaced and %d added" % (VERSION, replaced, added))
