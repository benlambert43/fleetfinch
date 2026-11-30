import glob
import os
import shutil

import tools

NAME = "05-openssh"
VERSION = "10.6p2"
PAGE = "https://www.openssh.com/portable.html"
ARCHIVE = "openssh-" + VERSION + ".tar.gz"
URL = "https://cdn.openbsd.org/pub/OpenBSD/OpenSSH/portable/" + ARCHIVE
SHA256 = "9ae44872090cf2f06b3cf9ff147e7f16f309671340763ed2f99248398ae29d5b"
NEEDS = ["03-zlib", "04-openssl"]
HERE = os.path.dirname(os.path.abspath(__file__))
STOCK = "6.7p1"
SEARCH = "/usr/bin:/bin:/usr/sbin:/sbin"
OPTIONS = [
  "--prefix=/usr", "--sysconfdir=/etc/ssh", "--libexecdir=/usr/libexec",
  "--with-privsep-path=/var/empty", "--with-privsep-user=_sshd", "--with-pid-dir=/var/run",
  "--with-default-path=" + SEARCH, "--with-superuser-path=" + SEARCH, "--with-maildir=/var/mail",
  "--with-xauth=/usr/bin/xauth", "--with-sandbox=rlimit", "--without-pam", "--without-kerberos5",
  "--disable-security-key", "--disable-strip", "--disable-lastlog", "--disable-utmp",
  "--disable-wtmp", "--disable-wtmpx",
]
ARCHIVER = "#!/bin/sh\nflags=$1\nshift\nexec %s-ar \"${flags}S\" \"$@\"\n" % tools.HOST
DAEMON = "/usr/sbin/sshd"
CLIENT = "/usr/bin/ssh"
KEYSIGN = "/usr/libexec/ssh-keysign"
PROGRAMS = [
  "/usr/libexec/sshd-session", "/usr/libexec/sshd-auth", DAEMON, CLIENT, "/usr/bin/scp",
  "/usr/bin/sftp", "/usr/bin/ssh-add", "/usr/bin/ssh-agent", "/usr/bin/ssh-keygen",
  "/usr/bin/ssh-keyscan", "/usr/libexec/sftp-server", KEYSIGN, "/usr/libexec/ssh-pkcs11-helper",
]
SETTINGS = {"/etc/ssh/moduli": "/private/etc/ssh/moduli",
            "/etc/ssh/sshd_config": "/private/etc/ssh/sshd_config"}
ORDER = PROGRAMS + list(SETTINGS.values())
STOCK_CONFIG = "8d756882140c81fb14333bd87f9e20f526cc8966e5fd2900f564740e3ccdf203"
CHECK = "checks/login.sh"
PASSED = "ran a command and copied a file over sftp"


def stage(build):
  source = build.unpack(tools.fetch(URL, SHA256, ARCHIVE))
  build.patch(source, *sorted(glob.glob(os.path.join(HERE, "patches", "*.patch"))))
  archiver = os.path.join(build.bin, "ios-ar")
  with open(archiver, "w") as handle:
    handle.write(ARCHIVER)
  os.chmod(archiver, 0o755)
  build.cppflags.append("-DOPENSSL_API_COMPAT=0x10100000L")
  env = build.environment(ac_cv_func_nlist="no", ac_cv_lib_sandbox_sandbox_apply="no")
  build.configure(source, *OPTIONS, env=env)
  build.make(source, "AR=ios-ar", env=env)
  build.install(source, "install-nokeys", "AR=ios-ar", env=env)


def expecting(entry):
  if entry["path"] == SETTINGS["/etc/ssh/sshd_config"]:
    entry["expects"] = [STOCK_CONFIG]
  return entry


def build(out, here):
  with tools.Tree(NAME) as stage:
    tools.take(stage, out, PROGRAMS + list(SETTINGS), renames=SETTINGS)
  tools.seal(out)
  links = [{"path": "/usr/bin/slogin", "target": "./ssh"}]
  tools.inspect(out, needs=["03-zlib", "04-openssl"], links=links,
                forbid=["/usr/lib/libz.1.dylib", "/usr/lib/libcrypto.0.9.8.dylib",
                        "/usr/lib/libssl.0.9.8.dylib"])
  os.makedirs(os.path.join(out, os.path.dirname(CHECK)))
  shutil.copyfile(os.path.join(here, "login.sh"), os.path.join(out, CHECK))
  tools.write_manifest(out, {
    "id": "openssh",
    "title": "OpenSSH",
    "version": VERSION,
    "about": (
      "OpenSSH %s in place of %s, built on Fleet Finch's zlib and OpenSSL 4.1.0: its eleven "
      "programs at their old paths, sshd-session and sshd-auth, which sshd now runs for every "
      "connection, beside them in /usr/libexec, a current moduli, and an sshd_config that offers "
      "only the RSA host key the clients already know and still lets root log in with a password. "
      "The host keys, the launch service, sshd-keygen-wrapper, ssh_config and the 0.9.8 libraries "
      "stay as they are." % (VERSION, STOCK)
    ),
    "source": ARCHIVE + ", " + PAGE,
    "needs": ["zlib", "openssl"],
    "upgrades": ["openssh"],
    "files": [expecting(each) for each in sorted(tools.listed(out, modes={KEYSIGN: "4711"}),
                                                key=lambda each: ORDER.index(each["path"]))],
    "links": links,
    "checks": [
      {"kind": "runs", "program": CLIENT, "arguments": ["-V"], "prints": "OpenSSH_" + VERSION,
       "status": 0},
      {"kind": "runs", "program": DAEMON, "arguments": ["-t", "-f", "/etc/ssh/sshd_config"],
       "status": 0},
      {"kind": "script", "path": CHECK, "prints": PASSED},
    ],
  })
  print("  OpenSSH %s: %d programs, sshd_config and moduli" % (VERSION, len(PROGRAMS)))
