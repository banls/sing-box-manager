"""Offline tests for the shared sing-box downloader. Requires Bash and coreutils."""

import hashlib
import io
import os
from pathlib import Path
import re
import shutil
import subprocess
import tarfile
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[1]
BASH = shutil.which("bash")
if os.name == "nt":
    # WSL's bash.exe does not share the native temporary directory or environment.
    git = shutil.which("git")
    BASH = shutil.which("bash", path=str(Path(git).parents[1] / "bin")) if git else None
RELEASES = "https://github.com/banls/sing-box-manager/releases/download"
DEFAULT = "1.14.11"
ARCHES = {
    "amd64": ("x86_64", "amd64", "x64"),
    "386": ("i386", "i486", "i586", "i686", "386", "x86"),
    "arm64": ("aarch64", "arm64"),
    "armv5": ("armv5tel", "armv5tejl", "armv5l", "armv5"),
    "armv6": ("armv6l", "armv6"),
    "armv7": ("armv7l", "armv8l", "armv7"),
}


def downloader(script):
    lines = (ROOT / script).read_text(encoding="utf-8").splitlines()
    start = lines.index("# BEGIN SING_BOX_DOWNLOAD") + 1
    end = lines.index("# END SING_BOX_DOWNLOAD", start)
    return "\n".join(lines[start:end])


# Block external commands by default. Only the test archive is ever unpacked.
HARNESS = r"""
set -euo pipefail
readonly sandbox="$PWD"
export TMPDIR="$sandbox" PATH="$sandbox/no-commands"
info() { :; }
ok() { :; }
err() { echo "$*" >&2; }
uname() { [[ "$1" == -m ]] && echo "$MACHINE"; }
mktemp() { /usr/bin/mktemp -d; }
rm() { :; }  # TemporaryDirectory removes everything after each run.
gh() { echo gh >> "$sandbox/events"; return 1; }
wget() { echo wget >> "$sandbox/events"; return 1; }
curl() {
    local out=""
    while (( $# )); do
        case "$1" in
            -o) shift; out="$1" ;;
            http*) echo "$1" >> "$sandbox/events" ;;
        esac
        shift
    done
    [[ "$CASE" != offline ]] || return 22
    [[ "$out" != */* || "$out" == "$sandbox"/* ]] || return 1
    /usr/bin/cp "$sandbox/fixture.tar.gz" "$out"
}
sha256sum() {
    echo verify >> "$sandbox/events"
    /usr/bin/sha256sum "$@"
}
tar() {
    echo extract >> "$sandbox/events"
    PATH=/usr/bin:/bin /usr/bin/tar "$@"
}
install() {
    echo install >> "$sandbox/events"
    [[ $# == 4 && "$1" == -m && "$2" == 0755 && "$4" == /usr/bin/sing-box &&
       -f "$3" && "$(<"$3")" == fixture ]]
}
"""


@unittest.skipUnless(BASH, "requires Bash (Git Bash on Windows)")
class DownloadTests(unittest.TestCase):
    def test_entry_points_share_downloader(self):
        self.assertEqual(downloader("install.sh"), downloader("sb"))

    def check_download(self, script, machine, arch, version=None, case="success"):
        release = version or DEFAULT
        asset = f"sing-box-{release}-linux-{arch}"
        env = {"MACHINE": machine, "CASE": case, "LC_ALL": "C"}
        if os.name == "nt":
            env["SystemRoot"] = os.environ["SystemRoot"]
        if version:
            env["SB_SING_BOX_VERSION"] = version
        with tempfile.TemporaryDirectory() as folder:
            archive = Path(folder) / "fixture.tar.gz"
            with tarfile.open(archive, "w:gz") as package:
                binary = tarfile.TarInfo(f"{asset}/sing-box")
                binary.mode = 0o755
                binary.size = len(b"fixture")
                package.addfile(binary, io.BytesIO(b"fixture"))
            source = downloader(script)
            if case == "success":
                # Only the in-memory copy trusts the synthetic archive.
                digest = hashlib.sha256(archive.read_bytes()).hexdigest()
                prefix = re.escape(f"{release}/{arch})")
                source, count = re.subn(
                    rf"({prefix}\s+expected=)[0-9a-f]{{64}}", rf"\g<1>{digest}", source,
                )
                self.assertEqual(count, 1, "missing or duplicate checksum entry")
            events = Path(folder) / "events"
            events.touch()
            result = subprocess.run(
                [BASH, "--noprofile", "--norc"], cwd=folder, env=env,
                input=HARNESS + source + "\ndownload_sing_box\n",
                stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                encoding="utf-8", timeout=10,
            )
            expected = [] if case == "unsupported" else [
                f"{RELEASES}/v{release}/{asset}.tar.gz"
            ]
            if case in ("success", "mismatch"):
                expected.append("verify")
            if case == "success":
                expected.extend(["extract", "install"])
                self.assertEqual(result.returncode, 0, result.stdout)
            else:
                self.assertGreater(result.returncode, 0, result.stdout)
            self.assertEqual(events.read_text().splitlines(), expected, result.stdout)

    def test_supported_architectures(self):
        for script in ("install.sh", "sb"):
            for arch, machines in ARCHES.items():
                for machine in machines:
                    with self.subTest(script=script, machine=machine):
                        self.check_download(script, machine, arch)

    def test_previous_release(self):
        for script in ("install.sh", "sb"):
            for arch, machines in ARCHES.items():
                with self.subTest(script=script, arch=arch):
                    self.check_download(script, machines[0], arch, "1.13.12")

    def test_failure_stops_without_fallback_or_install(self):
        for script in ("install.sh", "sb"):
            for case in ("offline", "mismatch"):
                with self.subTest(script=script, case=case):
                    self.check_download(script, "x86_64", "amd64", case=case)

    def test_unsupported_inputs_never_download(self):
        for script in ("install.sh", "sb"):
            for machine, version in (("unknown", None), ("x86_64", "9.9.9")):
                with self.subTest(script=script, machine=machine, version=version):
                    self.check_download(script, machine, None, version, "unsupported")


if __name__ == "__main__":
    unittest.main()
