import argparse
import base64
import importlib.util
import json
from pathlib import Path
import os
import shutil
import subprocess
import tempfile
import unittest
from unittest.mock import patch
from datetime import datetime, timedelta, timezone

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
            pass_env = "TODORBIT_UPDATE_TEST_PASSPHRASE"
            self.addCleanup(patch.stopall)
            patch.dict(os.environ, {pass_env: "synthetic-signing-fixture"}).start()
            FEED.openssl(binary, "genpkey", "-algorithm", "Ed25519", "-aes-256-cbc",
                         "-pass", f"env:{pass_env}", "-out", str(key))
            FEED.openssl(binary, "pkey", "-in", str(key), "-passin", f"env:{pass_env}",
                         "-pubout", "-out", str(public))
            output = root / "feed.json"
            cmd = [shutil.which("python") or "python", str(TOOL), "--openssl", binary,
                   "sign", "--track", "dev", "--sequence", "2", "--withdraw",
                   "--key", str(key), "--key-pass-env", pass_env, "--output", str(output)]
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
            encoded_key = FEED.public_key(binary, key, pass_env)
            self.assertEqual(len(base64.b64decode(encoded_key)), 32)
            self.assertEqual(FEED.verify_envelope(output.read_bytes(), binary, encoded_key), data)
            envelope["signature"] = base64.b64encode(bytes(64)).decode("ascii")
            with self.assertRaises(subprocess.CalledProcessError):
                FEED.verify_envelope(json.dumps(envelope).encode(), binary, encoded_key)


class PromotionTests(unittest.TestCase):
    def setUp(self):
        self.version = "1.0.19-beta.32"
        self.commit = "a" * 40
        self.now = datetime(2026, 12, 4, 12, tzinfo=timezone.utc)
        self.packages = [
            {
                "target": target,
                "url": f"https://github.com/2HIK4/Todorbit/releases/download/v{self.version}/"
                       f"Todorbit-{self.version}-{suffix}",
                "size": 1024,
                "sha256": "c" * 64,
            }
            for target, suffix in FEED.TARGET_SUFFIXES.items()
        ]
        self.release = {"version": self.version, "build": 55, "commit": self.commit,
                        "notes": "Simplifies updates.", "packages": self.packages}
        self.payload = {"schema": 1, "track": "public", "identity": "io.github.hik4.todorbit",
                        "sequence": 1, "issued": "2026-12-04T00:00:00.000Z",
                        "expires": "2026-12-05T00:00:00.000Z", "release": self.release}

    def test_expiry_targets_and_production_url_contract(self):
        self.assertEqual(FEED.check_public_payload(self.payload, self.now), self.release)
        self.release["packages"] = self.packages[:-1]
        with self.assertRaisesRegex(ValueError, "all three Android APKs"):
            FEED.check_public_payload(self.payload, self.now)
        self.release["packages"] = self.packages
        self.packages[0]["url"] = self.packages[0]["url"].replace("github.com", "different.invalid")
        with self.assertRaisesRegex(ValueError, "Invalid public package metadata"):
            FEED.check_public_payload(self.payload, self.now)
        self.payload["release"] = None
        self.assertIsNone(FEED.check_public_payload(self.payload, self.now))
        self.payload["expires"] = self.payload["issued"]
        with self.assertRaisesRegex(ValueError, "validity period"):
            FEED.check_public_payload(self.payload, self.now)

    def test_promotion_requires_matching_public_release_tag_and_all_bytes(self):
        assets = [
            {"browser_download_url": pkg["url"], "size": pkg["size"], "state": "uploaded",
             "digest": "sha256:" + pkg["sha256"]}
            for pkg in self.packages
        ]
        tag = "v" + self.version
        published = {"draft": False, "tag_name": tag,
                     "published_at": "2026-12-04T00:00:00Z", "assets": assets}
        responses = {f"releases/tags/{tag}": published, f"commits/{tag}": {"sha": self.commit}}
        FEED.check_published_assets(self.release, get=responses.__getitem__)
        published["draft"] = True
        with self.assertRaisesRegex(ValueError, "Publish the reviewed GitHub release"):
            FEED.check_published_assets(self.release, get=responses.__getitem__)
        published["draft"] = False
        responses[f"commits/{tag}"]["sha"] = "b" * 40
        with self.assertRaisesRegex(ValueError, "approved source commit"):
            FEED.check_published_assets(self.release, get=responses.__getitem__)
        responses[f"commits/{tag}"]["sha"] = self.commit
        assets[0]["digest"] = "sha256:" + "0" * 64
        with self.assertRaisesRegex(ValueError, "Published bytes do not match"):
            FEED.check_published_assets(self.release, get=responses.__getitem__)


    def renewal_fixture(self, root: Path, release: dict | None):
        binary = FEED.find_openssl()
        if not Path(binary).is_file() and shutil.which(binary) is None:
            self.skipTest("OpenSSL is unavailable")
        key = root / "renewal-key.pem"
        FEED.openssl(binary, "genpkey", "-algorithm", "Ed25519", "-aes-256-cbc",
                     "-pass", "stdin", "-out", str(key), stdin=b"synthetic passphrase\n")
        public = FEED.public_key(binary, key, phrase=b"synthetic passphrase\n")
        args = argparse.Namespace(
            openssl=binary, key=key, key_pass_env=None, prompt_key_pass=True,
            public_key=public, days=7, warn_days=5, approval=None,
            prepare_approval=root / "approval.json", output=root / "live-feed.json",
        )
        with patch.object(FEED, "datetime", wraps=datetime) as clock:
            clock.now.return_value = self.now
            FEED.write_signed_feed(args, "public", 40, release, b"synthetic passphrase\n")
        donor = args.output.read_bytes()
        args.output = root / "renewed.json"
        args.days = 14
        return args, donor

    def test_renewal_binds_live_feed_assets_key_sequence_and_exact_approval(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            args, donor = self.renewal_fixture(root, self.release)
            with (patch.object(FEED, "read_https", return_value=donor) as read,
                  patch.object(FEED, "check_published_assets") as assets,
                  patch.object(FEED, "datetime", wraps=datetime) as clock,
                  patch.object(FEED.sys.stdin, "isatty", return_value=True),
                  patch.object(FEED.getpass, "getpass", return_value="synthetic passphrase") as prompt):
                # The donor has expired. A fresh envelope still requires owner approval.
                clock.now.return_value = self.now + timedelta(days=9)
                FEED.renew_public_feed(args)
                prompt.assert_not_called()
                record = json.loads(args.prepare_approval.read_text())
                self.assertEqual(record["previousSequence"], 40)
                self.assertEqual(record["sequence"], 41)
                self.assertEqual(record["days"], 14)
                self.assertEqual(record["release"], self.release)
                args.approval, args.prepare_approval = args.prepare_approval, None
                args.days = 13
                with self.assertRaisesRegex(ValueError, "renewal terms changed"):
                    FEED.renew_public_feed(args)
                args.days = 14
                read.side_effect = [donor, donor + b" "]
                with self.assertRaisesRegex(ValueError, "live feed changed before signing"):
                    FEED.renew_public_feed(args)
                read.side_effect = None
                correct_key = args.key
                args.key = root / "different-key.pem"
                FEED.openssl(args.openssl, "genpkey", "-algorithm", "Ed25519", "-aes-256-cbc",
                             "-pass", "stdin", "-out", str(args.key), stdin=b"synthetic passphrase\n")
                with self.assertRaisesRegex(ValueError, "does not match the pinned public key"):
                    FEED.renew_public_feed(args)
                self.assertFalse(args.output.exists())
                args.key = correct_key
                FEED.renew_public_feed(args)
                assets.assert_called_with(self.release)
                read.assert_called_with(FEED.PUBLIC_FEED, FEED.MAX_FEED_BYTES)
            renewed = FEED.verify_envelope(args.output.read_bytes(), args.openssl, args.public_key)
            self.assertEqual(renewed["sequence"], 41)
            self.assertEqual(renewed["release"], self.release)
            self.assertEqual(FEED.parse_feed_date(renewed, "expires"),
                             self.now + timedelta(days=23))

    def test_expiry_monitor_authenticates_and_warns_at_the_boundary(self):
        with tempfile.TemporaryDirectory() as temp:
            args, donor = self.renewal_fixture(Path(temp), None)
            with (patch.object(FEED, "read_https", return_value=donor) as read,
                  patch.object(FEED, "datetime", wraps=datetime) as clock):
                clock.now.return_value = self.now + timedelta(days=1)
                FEED.public_feed_expiry(args)
                clock.now.return_value = self.now + timedelta(days=2)
                with self.assertRaisesRegex(ValueError, "At most 5 days remain"):
                    FEED.public_feed_expiry(args)
                clock.now.return_value = self.now + timedelta(days=7)
                with self.assertRaisesRegex(ValueError, "has expired"):
                    FEED.public_feed_expiry(args)
                unsigned = json.loads(donor)
                unsigned["signature"] = base64.b64encode(bytes(64)).decode("ascii")
                read.return_value = json.dumps(unsigned).encode()
                with self.assertRaises(subprocess.CalledProcessError):
                    FEED.public_feed_expiry(args)
                read.return_value = donor
                with patch.object(FEED, "check_published_assets") as assets:
                    FEED.renew_public_feed(args)
                    assets.assert_not_called()
                record = json.loads(args.prepare_approval.read_text())
                self.assertIsNone(record["release"])
                self.assertEqual(record["sequence"], 41)

    def test_first_public_signing_checks_the_pinned_key(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            args, _ = self.renewal_fixture(root, None)
            args.track, args.sequence, args.withdraw = "public", 1, False
            args.version, args.build, args.commit = self.version, 55, self.commit
            args.notes = None
            args.base_url = f"https://github.com/2HIK4/Todorbit/releases/download/v{self.version}/"
            args.artifact = []
            for target, suffix in FEED.TARGET_SUFFIXES.items():
                artifact = root / f"Todorbit-{self.version}-{suffix}"
                artifact.write_bytes(f"{target} fixture".encode())
                args.artifact.append(f"{target}={artifact}")
            FEED.signed_feed(args)
            args.approval, args.prepare_approval = args.prepare_approval, None
            correct_key = args.public_key
            args.public_key = base64.b64encode(bytes(32)).decode("ascii")
            with (patch.object(FEED.sys.stdin, "isatty", return_value=True),
                  patch.object(FEED.getpass, "getpass", return_value="synthetic passphrase")):
                with self.assertRaisesRegex(ValueError, "does not match the pinned public key"):
                    FEED.signed_feed(args)
                self.assertFalse(args.output.exists())
                args.public_key = correct_key
                FEED.signed_feed(args)
            signed = FEED.verify_envelope(args.output.read_bytes(), args.openssl, correct_key)
            approved = json.loads(args.approval.read_text())
            self.assertEqual(signed["release"], approved["release"])
            self.assertEqual(signed["sequence"], approved["sequence"])

    def test_owner_prompt_does_not_fall_back_to_echoed_input(self):
        with (patch.object(FEED.sys.stdin, "isatty", return_value=False),
              patch.object(FEED.getpass, "getpass") as prompt):
            with self.assertRaisesRegex(ValueError, "interactive terminal"):
                FEED.prompt_passphrase()
            prompt.assert_not_called()


if __name__ == "__main__":
    unittest.main()
