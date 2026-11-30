import os
import shutil

import tools

NAME = "20-openpam"
VERSION = "35"
TAG = "OpenPAM-" + VERSION
PAGE = "https://github.com/apple-oss-distributions/OpenPAM"
ARCHIVE = TAG + ".tar.gz"
URL = PAGE + "/archive/refs/tags/" + ARCHIVE
SHA256 = "d7d940b10160870b44f4e7de58962150ff0fb1b4ac26a92752abe68ff7cbbc3b"
NEEDS = []
HERE = os.path.dirname(os.path.abspath(__file__))
MAJOR = "2"
LIBRARY = tools.LIBRARIES + "/libpam." + MAJOR + ".dylib"
FOLDER = "/usr/lib/pam/"
SEARCH = FOLDER + ";/usr/local/lib/pam/"
MODULES = [FOLDER + name + ".so." + MAJOR for name in ("pam_deny", "pam_permit")]
POLICY = "/private/etc/pam.d/login"
STOCK_POLICY = "1697632ee3824927af4381a258b572b7417a2772996640bdb30b9885876a9756"
LIBRARY_VERSION = "3.0.0"
SOURCES = [
  "openpam_borrow_cred", "openpam_configure", "openpam_dispatch", "openpam_dynamic",
  "openpam_findenv", "openpam_free_data", "openpam_free_envlist", "openpam_get_option",
  "openpam_load", "openpam_log", "openpam_nullconv", "openpam_readline", "openpam_restore_cred",
  "openpam_set_option", "openpam_static", "openpam_ttyconv", "pam_acct_mgmt", "pam_authenticate",
  "pam_chauthtok", "pam_close_session", "pam_end", "pam_error", "pam_get_authtok", "pam_get_data",
  "pam_get_item", "pam_get_user", "pam_getenv", "pam_getenvlist", "pam_info", "pam_open_session",
  "pam_prompt", "pam_putenv", "pam_set_data", "pam_set_item", "pam_setcred", "pam_setenv",
  "pam_start", "pam_strerror", "pam_unsetenv", "pam_verror", "pam_vinfo", "pam_vprompt",
]
HEADERS = [
  "openpam.h", "openpam_attr.h", "openpam_version.h", "pam_appl.h", "pam_constants.h",
  "pam_modules.h", "pam_types.h",
]


def staged_path(build, device):
  path = os.path.join(build.stage, device.lstrip("/"))
  os.makedirs(os.path.dirname(path), exist_ok=True)
  return path


def stage(build):
  source = build.unpack(tools.fetch(URL, SHA256, ARCHIVE))
  build.patch(source, os.path.join(HERE, "patches", "ios9.diff"))
  top = os.path.join(source, "openpam")
  flags = build.cflags + [
    "-DLIB_MAJ=" + MAJOR, '-DOPENPAM_MODULES_DIR="' + SEARCH + '"', "-D_GNU_SOURCE",
    "-I" + os.path.join(top, "include"),
  ]
  objects = os.path.join(build.root, "objects")
  os.makedirs(objects)
  made = []
  for name in SOURCES:
    made.append(os.path.join(objects, name + ".o"))
    build.run(["ios-cc"] + flags + ["-c", os.path.join(top, "lib", name + ".c"), "-o", made[-1]])
  library = staged_path(build, LIBRARY)
  build.run(["ios-cc", "-dynamiclib", "-install_name", LIBRARY,
             "-compatibility_version", LIBRARY_VERSION, "-current_version", LIBRARY_VERSION,
             "-o", library] + made)
  os.symlink(os.path.basename(LIBRARY), os.path.join(os.path.dirname(library), "libpam.dylib"))
  for module in MODULES:
    name = os.path.basename(module).split(".")[0]
    build.run(["ios-cc"] + flags + ["-dynamiclib", "-install_name", module,
               "-o", staged_path(build, module), os.path.join(top, "modules", name, name + ".c")])
  for header in HEADERS:
    shutil.copyfile(os.path.join(top, "include", "security", header),
                    staged_path(build, "/usr/include/security/" + header))


def expecting(entry):
  if entry["path"] == POLICY:
    entry["expects"] = [STOCK_POLICY]
  return entry


def build(out, here):
  with tools.Tree(NAME) as stage:
    tools.take(stage, out, [LIBRARY] + MODULES)
  policy = os.path.join(out, "files", POLICY.lstrip("/"))
  os.makedirs(os.path.dirname(policy))
  shutil.copyfile(os.path.join(here, "login"), policy)
  os.chmod(policy, 0o644)
  tools.seal(out)
  tools.inspect(out)
  checks = [{"kind": "loads", "library": LIBRARY, "symbol": "pam_start", "call": False}]
  for module in MODULES:
    checks.append({"kind": "loads", "library": module, "symbol": "pam_sm_authenticate",
                   "call": False})
  tools.write_manifest(out, {
    "id": "openpam",
    "title": "OpenPAM",
    "version": VERSION,
    "about": (
      "Apple's OpenPAM %s as the library %s, which reads the policies in /etc/pam.d and loads "
      "a module they name pam_x.so as %spam_x.so.%s, never the old pam_x.so, with OpenPAM's own "
      "pam_deny and pam_permit modules in that form, and %s rewritten in the form OpenPAM reads: "
      "the old one let pam_unix succeed alone and then required pam_deny, which OpenPAM also runs "
      "when it sets credentials, so every login with the right password would fail there. The "
      "new policy works with the old library as well. The old libpam.1 of pam 32.1, its modules "
      "and the other policies stay as they are for the old login, which links them."
      % (VERSION, LIBRARY, FOLDER, MAJOR, POLICY)
    ),
    "source": ARCHIVE + ", " + PAGE,
    "needs": [],
    "upgrades": ["pam"],
    "files": [expecting(each) for each in tools.listed(out)],
    "links": [],
    "checks": checks,
  })
  print("  OpenPAM %s: %s, %s" % (VERSION, LIBRARY, ", ".join(MODULES)))
