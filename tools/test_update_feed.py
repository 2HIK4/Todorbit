import argparse
import base64
import importlib.util
import json
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

TOOL = Path(__file__).with_name("update-feed.py")
SPEC = importlib.util.spec_from_file_location("update_feed", TOOL)
FEED = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(FEED)


class ApprovalTests(unittest.TestCase):
    def test_public_approval_is_bound_to_the_exact_package(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            artifact = root / "Todorbit-1.0.20-win-x64-portable.zip"
            artifact.write_bytes(b"candidate bytes")
            review = root / "approval-request.json"
            args = argparse.Namespace(
                track="public", sequence=1, days=7, commit="b" * 40,
                version="1.0.20", build=55, withdraw=False, notes=None,
                artifact=[f"windowsPortable={artifact}"],
                base_url="https://example.invalid/public", prepare_approval=review,
            )
            FEED.signed_feed(args)
            prepared = json.loads(review.read_text())
            self.assertEqual(prepared["release"]["packages"][0]["size"], 15)
            args.prepare_approval = None
            args.approval = review
            artifact.write_bytes(b"changed bytes")
            with self.assertRaisesRegex(ValueError, "exact owner-approved"):
                FEED.signed_feed(args)

    def test_developer_artifact_cannot_be_signed_as_public(self):
        with tempfile.TemporaryDirectory() as temp:
            candidate = Path(temp) / "TodorbitDev-1.0.20-dev.4-win-x64-portable.zip"
            candidate.write_bytes(b"dev payload")
            with self.assertRaisesRegex(ValueError, "exact package name"):
                FEED.package_record("public", "1.0.20", f"windowsPortable={candidate}",
                                    "https://example.invalid/public")


class SigningTests(unittest.TestCase):
    def test_generated_feed_signature_verifies_with_openssl(self):
        binary = shutil.which("openssl")
        if binary is None:
            if Path("C:/Program Files/Git/usr/bin/openssl.exe").is_file():
                binary = "C:/Program Files/Git/usr/bin/openssl.exe"
            else:
                self.skipTest("OpenSSL is unavailable")
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            key = root / "test-key.pem"
            public = root / "public.pem"
            FEED.openssl(binary, "genpkey", "-algorithm", "Ed25519", "-out", str(key))
            FEED.openssl(binary, "pkey", "-in", str(key), "-pubout", "-out", str(public))
            output = root / "feed.json"
            cmd = [shutil.which("python") or "python", str(TOOL), "--openssl", binary,
                   "sign", "--track", "dev", "--sequence", "2", "--withdraw",
                   "--key", str(key), "--output", str(output)]
            subprocess.run(cmd, check=True, timeout=30)
            envelope = json.loads(output.read_text())
            payload = root / "payload.json"
            signature = root / "signature"
            payload.write_bytes(base64.b64decode(envelope["payload"]))
            signature.write_bytes(base64.b64decode(envelope["signature"]))
            FEED.openssl(binary, "pkeyutl", "-verify", "-rawin", "-pubin",
                         "-inkey", str(public), "-in", str(payload), "-sigfile", str(signature))
            data = json.loads(payload.read_text())
            self.assertEqual(data["sequence"], 2)
            self.assertIsNone(data["release"])
            self.assertEqual(len(base64.b64decode(FEED.public_key(binary, key))), 32)


if __name__ == "__main__":
    unittest.main()
