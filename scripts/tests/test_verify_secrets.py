import base64
import json
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path


REPO_ROOT = Path(__file__).resolve().parents[2]
SCANNER = REPO_ROOT / "scripts" / "verify_secrets.py"


def jwt(role: str) -> str:
    def encode(value: dict[str, str]) -> str:
        raw = json.dumps(value, separators=(",", ":")).encode()
        return base64.urlsafe_b64encode(raw).decode().rstrip("=")

    return f"{encode({'alg': 'HS256', 'typ': 'JWT'})}.{encode({'role': role})}.signaturevalue"


class SecretScannerTests(unittest.TestCase):
    def run_scanner(self, contents: str) -> subprocess.CompletedProcess[str]:
        with tempfile.TemporaryDirectory() as directory:
            candidate = Path(directory) / "candidate.txt"
            candidate.write_text(contents)
            return subprocess.run(
                [sys.executable, str(SCANNER), str(candidate)],
                cwd=REPO_ROOT,
                text=True,
                capture_output=True,
                check=False,
            )

    def test_accepts_public_and_placeholder_configuration(self) -> None:
        anon_token = jwt("anon")
        result = self.run_scanner(
            "\n".join(
                [
                    "SUPABASE_URL=https://example.supabase.co",
                    f"SUPABASE_ANON_KEY={anon_token}",
                    "SUPABASE_SERVICE_ROLE_KEY=${SUPABASE_SERVICE_ROLE_KEY}",
                    "DATABASE_URL=postgresql://postgres:<password>@localhost/postgres",
                    "SUPABASE_PUBLISHABLE_KEY=sb_publishable_" + "a" * 24,
                ]
            )
        )

        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    def test_rejects_service_role_jwt_without_printing_the_token(self) -> None:
        token = jwt("service_role")
        result = self.run_scanner(f"SUPABASE_SERVICE_ROLE_KEY={token}\n")

        self.assertEqual(result.returncode, 1)
        self.assertIn("Supabase service-role JWT", result.stdout)
        self.assertNotIn(token, result.stdout + result.stderr)

    def test_rejects_server_secret_and_database_password(self) -> None:
        secret = "sb_" + "secret_" + "A" * 24
        database_url = "postgresql://recall:" + "StrongPassword123" + "@db.example.com/postgres"
        result = self.run_scanner(f"{secret}\n{database_url}\n")

        self.assertEqual(result.returncode, 1)
        self.assertIn("Supabase server secret", result.stdout)
        self.assertIn("database URL with embedded password", result.stdout)
        self.assertNotIn(secret, result.stdout + result.stderr)
        self.assertNotIn(database_url, result.stdout + result.stderr)

    def test_rejects_openrouter_key_and_private_key_material(self) -> None:
        openrouter = "sk-" + "or-v1-" + "B" * 24
        private_key = "-----BEGIN " + "PRIVATE KEY-----"
        result = self.run_scanner(f"{openrouter}\n{private_key}\n")

        self.assertEqual(result.returncode, 1)
        self.assertIn("provider API key", result.stdout)
        self.assertIn("private key material", result.stdout)
        self.assertNotIn(openrouter, result.stdout + result.stderr)


if __name__ == "__main__":
    unittest.main()
