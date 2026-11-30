import os
import shutil

import tools

NAME = "08-bash"
RELEASE = "5.3"
PAGE = "https://www.gnu.org/software/bash/"
FOLDER = "https://ftp.gnu.org/gnu/bash/"
ARCHIVE = "bash-" + RELEASE + ".tar.gz"
URL = FOLDER + ARCHIVE
SHA256 = "0d5cd86965f869a26cf64f4b71be7b96f90a3ba8b3d74e27e8e9d9d5550f31ba"
PATCHES = FOLDER + "bash-" + RELEASE + "-patches/"
PATCH_SHA256 = {
  "bash53-001": "1f608434364af86b9b45c8b0ea3fb3b165fb830d27697e6cdfc7ac17dee3287f",
  "bash53-002": "e385548a00130765ec7938a56fbdca52447ab41fabc95a25f19ade527e282001",
  "bash53-003": "f245d9c7dc3f5a20d84b53d249334747940936f09dc97e1dcb89fc3ab37d60ed",
  "bash53-004": "9591d245045529f32f0812f94180b9d9ce9023f5a765c039b852e5dfc99747d0",
  "bash53-005": "cca1ef52dbbf433bc98e33269b64b2c814028efe2538be1e2c9a377da90bc99d",
  "bash53-006": "29119addefed8eff91ae37fd51822c31780ee30d4a28376e96002706c995ff10",
  "bash53-007": "c0976bbfffa1453c7cfdd62058f206a318568ff2d690f5d4fa048793fa3eb299",
  "bash53-008": "097cd723cbfb8907674ac32214063a3fd85282657ec5b4e544d2c0f719653fb4",
  "bash53-009": "eee30fe78a4b0cb2fe20e010e00308899cfc613e0774ebb3c8557a1552f24f8c",
  "bash53-010": "cf76f1cce2ea300c18bff9f002d21f280cc931acd17c28518110b93fe6e72569",
  "bash53-011": "0298df8f5ea2a31d3be43ed7d269c5b3c7c342dd5b570bea7f64d66dcbbe7531",
  "bash53-012": "d71379b39bebaedaf123414414e77fb458a0a43b9ad3116594c6df7ca6754573",
  "bash53-013": "042f9cda967e24bf4211944697441e93d06ff42b4b998629a98a1b249279f200",
  "bash53-014": "bd4360b401d38507e358783dcad8536a99c6789f0d3a5bd0cfb8c4a34144696c",
  "bash53-015": "55b79ceee2fc27f6767eed697e939a7eb2fe2a28c01556bd75f18d581014f46e",
  "bash53-016": "9ea29b266b7d24cb34d0ff3f1c4631e4d527bfe2d1ef15d17cdb924bf31ef767",
  "bash53-017": "443b927b45c1558ca72052410f8b8f6e5152b617ed707061a2781d4375b0d1c3",
  "bash53-018": "ae715d76c50341d7d7095e9a8d2eeed1ca9546152c2ac7289206f90cf30ac697",
  "bash53-019": "a25c581e4d0057dea3833918438a930e2e86ee4c6dc17fe15267b7f04cbc4e3d",
  "bash53-020": "df217ed3a9122aa2286d9b67bbe348661b6a9db262b580c29150dae55d532896",
}
VERSION = RELEASE + "." + str(len(PATCH_SHA256))
NEEDS = ["06-ncurses", "07-readline"]
HERE = os.path.dirname(os.path.abspath(__file__))
FIFO = "fifo-open.diff"
STOCK = "4.0"
SHELL = "/bin/bash"
BUILT = "/usr/bin/bash"
REPORTER = "/usr/bin/bashbug"
OLD = [
  "/usr/lib/libreadline.6.0.dylib", "/usr/lib/libhistory.6.0.dylib", "/usr/lib/libncurses.5.dylib",
  "/usr/lib/libncurses.5.4.dylib",
]
HEREDOC_PIPE = "65536"
DEVICE = {
  "ac_cv_rl_version": tools.load("07-readline").VERSION,
  "bash_cv_termcap_lib": "libncursesw",
  "bash_cv_dev_fd": "absent",
  "bash_cv_dev_stdin": "absent",
  "bash_cv_mail_dir": "/var/mail",
  "bash_cv_sys_named_pipes": "present",
  "bash_cv_wexitstatus_offset": "8",
  "bash_cv_getcwd_malloc": "yes",
  "bash_cv_func_sigsetjmp": "missing",
  "bash_cv_printf_a_format": "yes",
  "bash_cv_sys_siglist": "yes",
  "bash_cv_func_brk": "no",
  "bash_cv_unusable_rtsigs": "no",
  "ac_cv_func_strcoll_works": "yes",
  "ac_cv_func_working_mktime": "yes",
}
CHECK = "wrapper.sh"
PASSED = "bash runs the SSH wrapper"
POSIX = (
  'f() { echo $(( $1 * 2 )); }; set -- "$(f 21)" x; '
  'case "$1:$#:$BASH_VERSION:$SHELLOPTS" in "42:2:%s("*posix*) '
  'echo "sh is bash $BASH_VERSION in POSIX mode" ;; *) exit 1 ;; esac' % VERSION
)


def stage(build):
  source = build.unpack(tools.fetch(URL, SHA256, ARCHIVE))
  fixes = [tools.fetch(PATCHES + name, sha256, name) for name, sha256 in PATCH_SHA256.items()]
  build.patch(source, *fixes, strip=0)
  build.patch(source, os.path.join(HERE, "patches", FIFO))
  build.cppflags.append("-DHEREDOC_PIPESIZE=" + HEREDOC_PIPE)
  env = build.environment(ARFLAGS="crS", **DEVICE)
  build.configure(
    source, "--prefix=/usr", "--disable-nls", "--without-bash-malloc",
    "--with-installed-readline=" + os.path.join(build.deps, "usr"), env=env,
  )
  build.make(source, env=env)
  build.install(source, "install", "SHOBJ_STATUS=unsupported", env=env)


def build(out, here):
  with tools.Tree(NAME) as stage:
    tools.take(stage, out, [BUILT, REPORTER], renames={BUILT: SHELL})
  tools.seal(out)
  tools.inspect(out, needs=NEEDS, forbid=OLD)
  os.makedirs(os.path.join(out, "checks"))
  shutil.copyfile(os.path.join(here, CHECK), os.path.join(out, "checks", CHECK))
  patches = list(PATCH_SHA256)
  tools.write_manifest(out, {
    "id": "bash",
    "title": "bash",
    "version": VERSION,
    "about": (
      "GNU bash %s with its %d official patches as %s in place of bash %s, linked against the "
      "readline and ncursesw of the readline and ncurses upgrades, and bashbug %s in /usr/bin. "
      "/bin/sh stays the link to bash, so every shell script on the device runs on the new bash "
      "in POSIX mode; the old readline 6.0 libraries in /usr/lib stay as they are."
      % (VERSION, len(patches), SHELL, STOCK, VERSION)
    ),
    "source": "%s and %s to %s, %s" % (ARCHIVE, patches[0], patches[-1], PAGE),
    "needs": ["ncurses", "readline"],
    "upgrades": ["bash"],
    "files": tools.listed(out, modes={REPORTER: "0555"}),
    "links": [],
    "checks": [
      {"kind": "runs", "program": SHELL, "arguments": ["--version"],
       "prints": "version " + VERSION, "status": 0},
      {"kind": "runs", "program": "/bin/sh", "arguments": ["-c", POSIX],
       "prints": "sh is bash " + VERSION, "status": 0},
      {"kind": "script", "path": "checks/" + CHECK, "prints": PASSED},
    ],
  })
  print("  bash %s: %s and %s" % (VERSION, SHELL, REPORTER))
