import os
import shutil

import tools

NAME = "22-system-cmds"
VERSION = "1042.120.1"
TAG = "system_cmds-" + VERSION
PAGE = "https://github.com/apple-oss-distributions/system_cmds"
ARCHIVE = TAG + ".tar.gz"
URL = PAGE + "/archive/refs/tags/" + ARCHIVE
SHA256 = "51ce29c1fa9cd6694503bf3c941a6ae82b8a227ecaef16db95daadf07ec204e3"
NEEDS = ["20-openpam"]
HERE = os.path.dirname(os.path.abspath(__file__))
STOCK = "433.8"
PATCHES = ["ios9.diff", "passwd-location.diff"]
COMPILE = [
  "-std=gnu99", "-fno-common", "-Werror=implicit-function-declaration", "-DTARGET_OS_OSX=0",
  "-I" + os.path.join(HERE, "include"),
]
LINK = ["-Wl,-dead_strip"]
ZONES = ["-Izic", "-include", "tzconfig.h"]
GPERF = ["confstr", "limits", "pathconf", "progenv", "sysconf", "unsigned_limits"]
PROGRAMS = [
  ("/bin/sync", ["sync/sync.c"], [], []),
  ("/sbin/dmesg", ["dmesg/dmesg.c"], [], []),
  ("/sbin/nologin", ["nologin/nologin.c"], [], []),
  ("/sbin/reboot", ["reboot/reboot.c"], [], []),
  ("/usr/bin/arch", ["arch/arch.c"], [], ["-framework", "CoreFoundation"]),
  ("/usr/bin/getconf", ["getconf/getconf.c"] + ["getconf/" + name + ".c" for name in GPERF],
   ["-Igetconf", "-DAPPLE_GETCONF_UNDERSCORE"], []),
  ("/usr/bin/getty", ["getty/" + name + ".c" for name in ("main", "init", "subr", "chat")],
   [], []),
  ("/usr/bin/hostinfo", ["hostinfo/hostinfo.c"], [], []),
  ("/usr/bin/login", ["login/login.c"], ["-DUSE_PAM"], ["-lpam"]),
  ("/usr/bin/passwd", ["passwd/passwd.c", "passwd/file_passwd.c"], [], []),
  ("/usr/sbin/ac", ["ac/ac.c"], [], []),
  ("/usr/sbin/accton", ["accton/accton.c"], [], []),
  ("/usr/sbin/iostat", ["iostat/iostat.c"], [],
   ["-framework", "IOKit", "-framework", "CoreFoundation"]),
  ("/usr/sbin/mkfile", ["mkfile/mkfile.c"], [], []),
  ("/usr/sbin/pwd_mkdb", ["pwd_mkdb/pw_scan.c", "pwd_mkdb/pwd_mkdb.c"],
   ["-D_PW_NAME_LEN=MAXLOGNAME", '-D_PW_YPTOKEN="__YP!"'], []),
  ("/usr/sbin/sysctl", ["sysctl/sysctl.c"], [], []),
  ("/usr/sbin/vifs", ["vifs/vifs.c"], [], []),
  ("/usr/sbin/vipw", ["vipw/vipw.c", "vipw/pw_util.c"], [], []),
  ("/usr/sbin/zdump", ["zdump/zdump.c"], ZONES, []),
  ("/usr/sbin/zic", ["zic/zic.c"], ZONES + ['-DZIC_BLOAT_DEFAULT="fat"'], []),
]
SCRIPTS = [("/usr/bin/pagesize", "pagesize/pagesize.sh")]
SETUID = ["/usr/bin/login", "/usr/bin/passwd"]
CHECK = "programs.sh"
PASSED = "system-cmds checks passed"


def staged_path(build, device):
  path = os.path.join(build.stage, device.lstrip("/"))
  os.makedirs(os.path.dirname(path), exist_ok=True)
  return path


def stage(build):
  source = build.unpack(tools.fetch(URL, SHA256, ARCHIVE))
  build.patch(source, *[os.path.join(HERE, "patches", name) for name in PATCHES])
  for name in GPERF:
    build.run("awk -f fake-gperf.awk %s.gperf > %s.c" % (name, name),
              cwd=os.path.join(source, "getconf"))
  objects = os.path.join(build.root, "objects")
  for device, sources, flags, libraries in PROGRAMS:
    made = []
    for each in sources:
      made.append(os.path.join(objects, each[:-2] + ".o"))
      os.makedirs(os.path.dirname(made[-1]), exist_ok=True)
      build.run(["ios-cc"] + build.cflags + COMPILE + build.cppflags + flags +
                ["-c", each, "-o", made[-1]], cwd=source)
    build.run(["ios-cc"] + LINK + build.ldflags + ["-o", staged_path(build, device)] + made +
              libraries, cwd=source)
  for device, script in SCRIPTS:
    path = staged_path(build, device)
    shutil.copyfile(os.path.join(source, script), path)
    os.chmod(path, 0o755)


def build(out, here):
  programs = [device for device, _, _, _ in PROGRAMS] + [device for device, _ in SCRIPTS]
  with tools.Tree(NAME) as stage:
    tools.take(stage, out, programs)
  tools.seal(out)
  tools.inspect(out, needs=["20-openpam"])
  os.makedirs(os.path.join(out, "checks"))
  shutil.copyfile(os.path.join(here, CHECK), os.path.join(out, "checks", CHECK))
  tools.write_manifest(out, {
    "id": "system-cmds",
    "title": "system-cmds",
    "version": VERSION,
    "about": (
      "Apple's system_cmds %s in place of system_cmds %s: %d of the old package's programs at "
      "the paths it left them, with login linking the OpenPAM of upgrade 20 and reading "
      "/etc/pam.d/login in the form upgrade 20 gives it, with the modules of upgrade 21. The old "
      "update and dynamic_pager stay, since the new release has no update and its dynamic_pager "
      "is another program, and so do the links halt, chfn and chsh."
      % (VERSION, STOCK, len(programs))
    ),
    "source": ARCHIVE + ", " + PAGE,
    "needs": ["openpam", "pam-modules"],
    "upgrades": ["system-cmds"],
    "files": tools.listed(out, modes={path: "4755" for path in SETUID}),
    "links": [],
    "checks": [
      {"kind": "runs", "program": "/usr/sbin/sysctl", "arguments": ["-n", "kern.ostype"],
       "prints": "Darwin", "status": 0},
      {"kind": "runs", "program": "/usr/sbin/sysctl", "arguments": ["-n", "kern.boottime"],
       "prints": "{ sec = ", "status": 0},
      {"kind": "runs", "program": "/usr/bin/arch", "arguments": [], "prints": "arm",
       "status": 0},
      {"kind": "runs", "program": "/usr/bin/login", "arguments": [], "prints": "login: ",
       "status": 0},
      {"kind": "runs", "program": "/usr/bin/passwd", "arguments": ["-i", "none"],
       "prints": "Unknown info system", "status": 1},
      {"kind": "script", "path": "checks/" + CHECK, "prints": PASSED},
    ],
  })
  print("  system_cmds %s: %s" % (VERSION, ", ".join(programs)))
