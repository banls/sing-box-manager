"""Linux CLI regression tests. Run with python3 -m unittest discover -s tests."""

import json
from pathlib import Path
import stat
import subprocess
import sys
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[1]
UUID = "123e4567-e89b-42d3-a456-426614174000"
TCP = f"vless://{UUID}@example.com:8443?encryption=none&security=none&type=tcp#plain"
WS = (
    f"vless://{UUID}@example.com:443?encryption=none&type=ws&security=tls"
    "&sni=tls.example.com&fp=chrome&host=ws.example.com"
    "&path=%2Fsocket%3Fid%3Da%2Bb%26n%3D2#%E6%B5%8B%E8%AF%95%20WS"
)


@unittest.skipUnless(sys.platform.startswith("linux"), "requires Linux")
class VlessCLI(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        root = Path(tmp.name)
        self.home = root / ".sb"
        self.proxies = self.home / "proxies"
        self.current = self.home / "current"
        self.conf = root / "config.json"
        for command in ("systemctl", "curl", "sing-box"):
            (root / command).symlink_to("/bin/false")
        self.env = {
            "HOME": str(root),
            "SB_HOME": str(self.home),
            "SINGBOX_CONF": str(self.conf),
            "SINGBOX_BIN": str(root / "sing-box"),
            "PATH": f"{root}:/usr/bin:/bin",
            "LC_ALL": "C.UTF-8",
        }

        # Neither import nor config generation may touch the system configuration.
        script = (ROOT / "sb").read_text(encoding="utf-8")
        self.assertIn('SINGBOX_CONF="${SINGBOX_CONF:-/etc/sing-box/config.json}"',
                      script.splitlines())

    def sb(self, *args, stdin="", reject=False):
        result = subprocess.run(
            ["bash", "./sb", *args], cwd=ROOT, env=self.env,
            input=stdin, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
            encoding="utf-8", timeout=10,
        )
        self.assertNotIn(UUID, result.stdout.lower())
        if reject:
            self.assertGreater(result.returncode, 0, result.stdout)
        else:
            self.assertEqual(result.returncode, 0, result.stdout)
        return result.stdout

    def proxy(self, name):
        path = self.proxies / f"{name}.json"
        self.assertTrue(path.is_file(), path)
        data = json.loads(path.read_text(encoding="utf-8"))
        self.assertEqual(data["tag"], name)
        self.assertEqual(data["uuid"], UUID)
        if data["type"] == "vless":
            self.assertEqual(stat.S_IMODE(path.stat().st_mode), 0o600)
        return data

    def test_tcp_from_stdin_activates_first_proxy(self):
        self.sb("add", "vless", stdin=TCP + "\n")
        data = self.proxy("plain")
        self.assertEqual(data["type"], "vless")
        self.assertEqual(data["server"], "example.com")
        self.assertEqual(data["server_port"], 8443)
        self.assertNotIn("transport", data)
        self.assertFalse(data.get("tls", {}).get("enabled"))
        self.assertTrue(self.current.is_symlink())
        self.assertEqual(self.current.resolve(), self.proxies / "plain.json")

    def test_ws_tls_argument_decodes_name_and_path(self):
        self.sb("add", WS)
        data = self.proxy("测试 WS")
        self.assertEqual(data["type"], "vless")
        self.assertEqual(data["server"], "example.com")
        self.assertEqual(data["server_port"], 443)
        tls = data["tls"]
        self.assertIs(tls["enabled"], True)
        self.assertEqual(tls["server_name"], "tls.example.com")
        self.assertIs(tls["utls"]["enabled"], True)
        self.assertEqual(tls["utls"]["fingerprint"], "chrome")
        ws = data["transport"]
        self.assertEqual(ws["type"], "ws")
        self.assertEqual(ws["path"], "/socket?id=a+b&n=2")
        self.assertEqual(ws["headers"]["Host"], "ws.example.com")

    def test_paste_at_name_prompt_then_import_and_switch(self):
        self.sb("add", stdin=TCP + "\n")
        self.assertEqual(self.proxy("plain")["type"], "vless")
        self.sb("import", WS)
        self.assertEqual(self.proxy("测试 WS")["type"], "vless")
        self.assertEqual(self.current.resolve(), self.proxies / "plain.json")
        self.assertIn("测试 WS", self.sb("list"))
        self.sb("use", "测试 WS")
        self.assertEqual(self.current.resolve(), self.proxies / "测试 WS.json")

    def test_escaped_scheme_and_default_ws_path(self):
        link = rf"vless\://{UUID}@example.com:443?type=ws&security=tls&fp=chrome"
        self.sb("add", "vless", stdin=link + "\n")
        data = self.proxy("vless-example.com-443")
        self.assertEqual(data["transport"], {"type": "ws", "path": "/"})
        self.assertEqual(data["tls"]["server_name"], "example.com")
        self.assertIn("VLESS", self.sb("list"))

    def test_ipv6_tcp_tls_vision(self):
        link = (f"vless://{UUID}@[2001:db8::1]:443?security=tls&sni=example.com"
                "&alpn=h2%2Chttp%2F1.1&flow=xtls-rprx-vision#ipv6")
        self.sb("import", link)
        data = self.proxy("ipv6")
        self.assertEqual(data["server"], "2001:db8::1")
        self.assertEqual(data["flow"], "xtls-rprx-vision")
        self.assertEqual(data["tls"]["alpn"], ["h2", "http/1.1"])
        self.assertNotIn("transport", data)

    def test_duplicate_decoded_name_preserves_existing_proxy(self):
        self.sb("add", TCP)
        path = self.proxies / "plain.json"
        before = path.read_bytes()
        self.sb("add", TCP.replace(":8443?", ":443?").replace("#plain", "#pl%61in"),
                reject=True)
        self.assertEqual(path.read_bytes(), before)
        self.assertEqual(list(self.proxies.iterdir()), [path])
        self.assertEqual(self.current.resolve(), path)

    def test_generated_config_preserves_outbounds_and_selected_tag(self):
        self.sb("add", stdin=f"legacy\nexample.com\n8080\n{UUID}\n1\n")
        self.sb("add", "vless", stdin=WS + "\n")
        self.sb("use", "测试 WS")
        # Source the functions via help, without applying routes or starting a service.
        subprocess.run(
            ["bash", "-c", "source ./sb help; generate_config"],
            cwd=ROOT, env=self.env, check=True, timeout=10, stdout=subprocess.DEVNULL,
        )
        data = json.loads(self.conf.read_text(encoding="utf-8"))
        outbounds = {entry["tag"]: entry for entry in data["outbounds"]}
        self.assertEqual(outbounds["legacy"], self.proxy("legacy"))
        self.assertEqual(outbounds["测试 WS"], self.proxy("测试 WS"))
        self.assertEqual(data["route"]["final"], "测试 WS")
        self.assertEqual(data["dns"]["servers"][0]["detour"], "测试 WS")
        self.assertEqual(stat.S_IMODE(self.conf.stat().st_mode), 0o600)

    def test_invalid_links_leave_no_proxy_or_current(self):
        for old, new in (
            (UUID, "invalid-uuid"),
            (":8443", ":0"),
            (":8443", ":65536"),
            (":8443", ":bad"),
            ("#plain", "#..%2Foutside"),
            ("#plain", "#direct"),
            ("#plain", "#bad%22name"),
            ("#plain", "#bad%00name"),
            ("type=tcp", "type=ws&host=test%0D%0Ainvalid"),
            ("type=tcp", "type=ws&path=%ZZ"),
            ("type=tcp", "type=ws&flow=xtls-rprx-vision"),
            ("type=tcp", "type=tcp&type=ws"),
            ("security=none", "security=tls&allowInsecure=1"),
            ("security=none", "security=tls&fp=unsupported"),
            ("type=tcp", "type=unknown"),
            ("security=none", "security=unknown"),
            ("encryption=none", "encryption=unknown"),
        ):
            with self.subTest(value=new):
                self.sb("add", TCP.replace(old, new), reject=True)
                self.assertEqual(list(self.home.rglob("*.json")), [])
                self.assertFalse(self.current.is_symlink() or self.current.exists())

    def test_vmess_interactive_input_still_selects_security(self):
        self.sb("add", stdin=f"legacy\nexample.com\n8080\n{UUID}\n2\n")
        data = self.proxy("legacy")
        self.assertEqual(data["type"], "vmess")
        self.assertEqual(data["server"], "example.com")
        self.assertEqual(data["server_port"], 8080)
        self.assertEqual(data["security"], "aes-128-gcm")
        self.assertEqual(data["alter_id"], 0)
        self.assertEqual(self.current.resolve(), self.proxies / "legacy.json")

    def test_import_config_preserves_nested_fields_for_both_protocols(self):
        vmess = {
            "type": "vmess", "tag": "legacy", "server": "example.com",
            "server_port": 443, "uuid": UUID, "security": "auto", "alter_id": 0,
            "tls": {"enabled": True, "server_name": "tls.example.com"},
        }
        vless = {
            "type": "vless", "tag": "web", "server": "example.com",
            "server_port": 443, "uuid": UUID,
            "tls": {"enabled": True, "utls": {"enabled": True, "fingerprint": "chrome"}},
            "transport": {"type": "ws", "path": "/ws", "headers": {"Host": "ws.example.com"}},
        }
        self.conf.write_text(json.dumps({"outbounds": [vmess, vless]}), encoding="utf-8")
        self.sb("import")
        self.assertEqual(self.proxy("legacy"), vmess)
        self.assertEqual(self.proxy("web"), vless)
        vless["server"] = "other.example.com"
        self.conf.write_text(json.dumps({"outbounds": [vless]}), encoding="utf-8")
        self.sb("import")
        self.assertEqual(self.proxy("web")["server"], "example.com")


if __name__ == "__main__":
    unittest.main()
