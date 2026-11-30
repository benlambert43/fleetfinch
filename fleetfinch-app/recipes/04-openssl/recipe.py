import glob
import os
import shutil

import tools

NAME = "04-openssl"
VERSION = "4.1.0"
PAGE = "https://github.com/openssl/openssl"
ARCHIVE = "openssl-" + VERSION + ".tar.gz"
URL = PAGE + "/releases/download/openssl-" + VERSION + "/" + ARCHIVE
SHA256 = "50c17baf54cb008f6ce42d50deb4b28050a1aad711636cabd4b241c7e90cc2fd"
NEEDS = []
HERE = os.path.dirname(os.path.abspath(__file__))
TARGET = "fleetfinch-ios-armv7"
OPENSSLDIR = "/private/etc/ssl"
OPTIONS = ["no-docs", "no-tests", "no-module", "--with-rand-seed=devrandom", "ARFLAGS=qcS"]
CRYPTO = tools.LIBRARIES + "/libcrypto.4.dylib"
SSL = tools.LIBRARIES + "/libssl.4.dylib"
PROGRAM = "/usr/bin/openssl"
CONFIG = OPENSSLDIR + "/openssl.cnf"
STOCK_CONFIG = "87d46eaa3376f42435f09976bd866461d4661753470423aa785f0942916db3fa"
CHECK = "checks/openssl.sh"
OLD = "0.9.8zg"


def stage(build):
  source = build.unpack(tools.fetch(URL, SHA256, ARCHIVE))
  build.patch(source, *sorted(glob.glob(os.path.join(HERE, "patches", "*.patch"))))
  build.run(
    ["perl", "Configure", TARGET, "--config=" + os.path.join(HERE, "targets.conf"),
     "--prefix=/usr", "--libdir=" + tools.LIBRARIES, "--openssldir=" + OPENSSLDIR] + OPTIONS,
    cwd=source,
  )
  build.make(source)
  build.install(source, "install_sw")
  target = os.path.join(build.stage, CONFIG.lstrip("/"))
  os.makedirs(os.path.dirname(target), exist_ok=True)
  shutil.copyfile(os.path.join(source, "apps", "openssl.cnf"), target)


def expecting(entry):
  if entry["path"] == CONFIG:
    entry["expects"] = [STOCK_CONFIG]
  return entry


def build(out, here):
  with tools.Tree(NAME) as stage:
    tools.take(stage, out, [CRYPTO, SSL, PROGRAM, CONFIG])
  tools.seal(out)
  tools.inspect(out)
  os.makedirs(os.path.join(out, os.path.dirname(CHECK)))
  shutil.copyfile(os.path.join(here, "check.sh"), os.path.join(out, CHECK))
  tools.write_manifest(out, {
    "id": "openssl",
    "title": "OpenSSL",
    "version": VERSION,
    "about": (
      "OpenSSL %s as %s, with Fleet Finch's own libcrypto and libssl in %s, which find the root "
      "certificates of the first upgrade in %s/cert.pem with no options and seed their random "
      "numbers from /dev/urandom, since iOS 9's CommonCrypto source hangs in a process forked "
      "after it was used, and OpenSSL's own %s in "
      "place of the %s one, which made 1024-bit keys and signed with SHA-1 by default. The %s "
      "libraries, their engines and /usr/lib/ssl stay for OpenSSH 6.7, which links them until its "
      "own upgrade."
      % (VERSION, PROGRAM, tools.LIBRARIES, OPENSSLDIR, CONFIG, OLD, OLD)
    ),
    "source": ARCHIVE + ", " + PAGE,
    "needs": ["root-certificates"],
    "upgrades": ["openssl"],
    "files": [expecting(each) for each in
              sorted(tools.listed(out), key=lambda each: each["path"] == PROGRAM)],
    "links": [],
    "checks": [
      {"kind": "runs", "program": PROGRAM, "arguments": ["version"], "prints": "OpenSSL " + VERSION,
       "status": 0},
      {"kind": "loads", "library": CRYPTO, "symbol": "OpenSSL_version", "prints": "OpenSSL " + VERSION},
      {"kind": "script", "path": CHECK, "prints": "R13 verified with the default trust store"},
    ],
  })
  print("  OpenSSL %s: %s, %s, %s" % (VERSION, PROGRAM, CRYPTO, SSL))
