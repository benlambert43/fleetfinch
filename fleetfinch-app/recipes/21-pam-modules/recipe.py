import os
import shutil

import tools

NAME = "21-pam-modules"
VERSION = "217.100.6"
TAG = "pam_modules-" + VERSION
PAGE = "https://github.com/apple-oss-distributions/pam_modules"
ARCHIVE = TAG + ".tar.gz"
URL = PAGE + "/archive/refs/tags/" + ARCHIVE
SHA256 = "b05bd308494b4a851b3d949241ad1553eac4e2f9acefd71e5253c9983dd4b49c"
STOCK = "36.1"
STOCK_ARCHIVE = "pam_modules-" + STOCK + ".tar.gz"
STOCK_URL = PAGE + "/archive/refs/tags/" + STOCK_ARCHIVE
STOCK_SHA256 = "f333b2d6b59b02b57663d024ab32bdd0067deb9d0887c4331cad7c5275c8b730"
PAM = "32.1"
PAM_PAGE = "https://github.com/apple-oss-distributions/pam"
PAM_ARCHIVE = "pam-" + PAM + ".tar.gz"
PAM_URL = PAM_PAGE + "/archive/refs/tags/" + PAM_ARCHIVE
PAM_SHA256 = "8ddb14a7071b6df7a130971ead8d1b5d30fa5dd7d21fab809f268d922b6756c5"
NEEDS = ["20-openpam"]
HERE = os.path.dirname(os.path.abspath(__file__))
FOLDER = "/usr/lib/pam/"
SUFFIX = ".so.2"
SOURCES = {
  "new": (URL, SHA256, ARCHIVE, "pam_modules.diff"),
  "stock": (STOCK_URL, STOCK_SHA256, STOCK_ARCHIVE, "pam_unix.diff"),
  "pam": (PAM_URL, PAM_SHA256, PAM_ARCHIVE, "pam.diff"),
}
MODULES = [
  ("pam_launchd", "new", "modules/pam_launchd", "pam_sm_open_session"),
  ("pam_nologin", "new", "modules/pam_nologin", "pam_sm_authenticate"),
  ("pam_rootok", "new", "modules/pam_rootok", "pam_sm_authenticate"),
  ("pam_securetty", "pam", "pam/modules/pam_securetty", "pam_sm_authenticate"),
  ("pam_unix", "stock", "pam_unix", "pam_sm_authenticate"),
  ("pam_uwtmp", "new", "modules/pam_uwtmp", "pam_sm_open_session"),
  ("pam_wheel", "pam", "pam/modules/pam_wheel", "pam_sm_authenticate"),
]
COMMON = "common"
HEADER = "launchd.h"


def path_of(name):
  return FOLDER + name + SUFFIX


def stage(build):
  trees = {}
  for key, (url, sha256, archive, diff) in SOURCES.items():
    wanted = [folder + "/" + name + ".c" for name, tree, folder, _ in MODULES if tree == key]
    if key == "new":
      wanted.append(COMMON + "/Logging.h")
    trees[key] = os.path.join(build.root, key)
    tools.unpack(tools.fetch(url, sha256, archive), trees[key], wanted)
    build.patch(trees[key], os.path.join(HERE, "patches", diff))
  shutil.copyfile(os.path.join(HERE, HEADER),
                  os.path.join(trees["new"], "modules", "pam_launchd", HEADER))
  folder = os.path.join(build.stage, FOLDER.strip("/"))
  os.makedirs(folder)
  for name, tree, source, _ in MODULES:
    build.run(["ios-cc"] + build.cflags + build.cppflags +
              ["-I" + os.path.join(trees["new"], COMMON), "-dynamiclib",
               "-install_name", path_of(name), "-o", os.path.join(folder, name + SUFFIX),
               os.path.join(trees[tree], source, name + ".c")] + build.ldflags + ["-lpam"])


def build(out, here):
  with tools.Tree(NAME) as stage:
    tools.take(stage, out, [path_of(name) for name, _, _, _ in MODULES])
  tools.seal(out)
  tools.inspect(out, needs=NEEDS)
  tools.write_manifest(out, {
    "id": "pam-modules",
    "title": "pam-modules",
    "version": VERSION,
    "about": (
      "The old set of PAM modules built for OpenPAM's libpam.2 as %spam_x.so.2: pam_launchd, "
      "pam_nologin, pam_rootok and pam_uwtmp from Apple's pam_modules %s, and pam_unix, "
      "pam_wheel and pam_securetty, which that release no longer has, from pam_modules %s and "
      "pam %s, where the old ones came from; pam_deny and pam_permit come with OpenPAM. The old "
      "pam_x.so modules stay beside them for the old login, which links libpam.1."
      % (FOLDER, VERSION, STOCK, PAM)
    ),
    "source": "%s and %s, %s; %s, %s" % (ARCHIVE, STOCK_ARCHIVE, PAGE, PAM_ARCHIVE, PAM_PAGE),
    "needs": ["openpam"],
    "upgrades": ["pam-modules"],
    "files": tools.listed(out),
    "links": [],
    "checks": [
      {"kind": "loads", "library": path_of(name), "symbol": symbol, "call": False}
      for name, _, _, symbol in MODULES
    ],
  })
  print("  pam_modules %s: %s" % (VERSION, ", ".join(path_of(name) for name, _, _, _ in MODULES)))
