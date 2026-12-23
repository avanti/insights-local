import asyncio
import contextlib
import importlib.util
import io
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parent.parent
spec = importlib.util.spec_from_file_location("bootstrap_local", ROOT / "scripts/bootstrap_local.py")
bootstrap = importlib.util.module_from_spec(spec)
spec.loader.exec_module(bootstrap)


class SimpleTable:
    def __init__(self, name, columns):
        self.name, self.columns = name, columns


class ConfigurationTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.root = Path(self.temp.name)
        shutil.copy(ROOT / "sources.lock", self.root)
        shutil.copytree(ROOT / "templates", self.root / "templates")
        self.keys = {key: f"synthetic-{key}" for key in bootstrap.REQUIRED_INTEGRATIONS}
        self.keys["AWS_REGION"] = "test-region"
        bootstrap.private_write(self.root / "sources/backend/.env", bootstrap.env_text(self.keys))

    def tearDown(self):
        self.temp.cleanup()

    def configure(self, port=None, api_port=None):
        with contextlib.redirect_stdout(io.StringIO()):
            return bootstrap.configure(self.root, port, api_port)

    def values(self, name):
        return bootstrap.read_env(self.root / ".local" / name)

    def test_real_credentials_and_private_services_remain_local(self):
        result = self.configure()
        self.assertEqual(result["mode"], "connected")
        backend = self.values("backend.env")
        self.assertTrue(all(backend[key] == self.keys[key] for key in bootstrap.REQUIRED_INTEGRATIONS))
        self.assertIn("@db:5432/avanti_insights", backend["DATABASE_URL"])
        self.assertEqual(backend["CELERY_BROKER_URL"], "redis://redis:6379/0")
        self.assertEqual(backend["MARKETING_HUB_BASE_URL"], "https://100.55.149.93.nip.io")
        self.assertEqual(backend["MARKETING_HUB_VERIFY_SSL"], "true")
        self.assertNotEqual(backend["SECRET_KEY"], backend["REFRESH_TOKEN_PEPPER"])
        self.assertEqual(backend["REFRESH_COOKIE_SECURE"], "false")
        frontend = self.values("frontend.env")
        self.assertEqual(frontend["BACKEND_API_BEARER_TOKEN"], backend["API_TOKEN"])
        self.assertNotIn("AWS_SECRET_ACCESS_KEY", frontend)
        self.assertNotIn("MARKETING_HUB_API_KEY", frontend)
        self.assertNotIn("GA4_CREDENTIALS_PRIVATE_KEY_B64", frontend)
        self.assertEqual(frontend["ANTHROPIC_API_KEY"], self.keys["ANTHROPIC_API_KEY"])

    def test_automatic_slack_and_news_runs_stay_off_unless_enabled(self):
        self.configure()
        backend = self.values("backend.env")
        self.assertEqual(backend["VTEX_STATUS_SLACK_ENABLED"], "false")
        self.assertEqual(backend["NEWS_AUTOGEN_ENABLED"], "false")
        enabled = {**self.keys, "VTEX_STATUS_SLACK_ENABLED": "true", "NEWS_AUTOGEN_ENABLED": "true"}
        bootstrap.private_write(self.root / "sources/backend/.env", bootstrap.env_text(enabled))
        self.configure()
        backend = self.values("backend.env")
        self.assertEqual(backend["VTEX_STATUS_SLACK_ENABLED"], "true")
        self.assertEqual(backend["NEWS_AUTOGEN_ENABLED"], "true")

    def test_backend_services_run_as_root_to_write_the_ga4_credentials(self):
        # The backend image may declare another USER; the 0700 tmpfs belongs to root.
        backend = (ROOT / "compose.local.yml").read_text().split("x-backend: &backend", 1)[1].split("\nservices:", 1)[0]
        self.assertIn('\n  user: "0"\n', backend)
        self.assertIn("/run/ga4-credentials", backend)

    def test_older_local_database_only_receives_safe_additive_columns(self):
        from types import SimpleNamespace as Column
        def table(name, *columns):
            return SimpleTable(name, [Column(name=c[0], nullable=c[1], server_default=c[2]) for c in columns])
        customer = table("Customer", ("id", False, None), ("flag", False, "false"), ("note", True, None))
        task = table("Task", ("id", False, None), ("sourceKey", False, None))
        fresh = table("Fresh", ("id", False, None))
        addable, blocked = bootstrap.missing_column_plan(
            [customer, task, fresh], {"Customer": {"id"}, "Task": {"id", "sourceKey"}})
        self.assertEqual([c.name for c in addable], ["flag", "note"])
        self.assertEqual(blocked, [])
        _, blocked = bootstrap.missing_column_plan([task], {"Task": {"id"}})
        self.assertEqual(blocked, ["Task.sourceKey"])

    def test_repeated_setup_preserves_database_and_login_passwords(self):
        self.configure()
        original = (self.root / ".local/secrets.json").read_text()
        self.configure()
        self.assertEqual(original, (self.root / ".local/secrets.json").read_text())

    def test_ports_survive_omitted_options(self):
        self.configure(3100, 8100)
        self.configure()
        self.assertEqual(self.values("compose.env")["LOCAL_WEB_PORT"], "3100")
        self.assertEqual(self.values("backend.env")["FRONTEND_URL"], "http://localhost:3100")
        self.assertEqual(self.values("frontend.env")["NEXT_PUBLIC_API_URL"], "http://localhost:8100")

    def test_missing_credentials_preserves_runtime_files(self):
        self.configure()
        original = (self.root / ".local/backend.env").read_text()
        bootstrap.private_write(self.root / "sources/backend/.env", "OPENAI_API_KEY='synthetic'\n")
        with self.assertRaisesRegex(ValueError, "ANTHROPIC_API_KEY"):
            self.configure()
        self.assertEqual(original, (self.root / ".local/backend.env").read_text())

    def test_placeholder_credentials_are_reported_without_values(self):
        keys = {**self.keys, "OPENAI_API_KEY": "..."}
        bootstrap.private_write(self.root / "sources/backend/.env", bootstrap.env_text(keys))
        with self.assertRaisesRegex(ValueError, "OPENAI_API_KEY"):
            self.configure()

    def test_missing_backend_env_stops_before_generating_runtime_files(self):
        (self.root / "sources/backend/.env").unlink()
        with self.assertRaisesRegex(ValueError, "sources/backend/.env.example"):
            self.configure()
        self.assertFalse((self.root / ".local/backend.env").exists())

    def test_old_demo_settings_migrate_without_changing_passwords(self):
        self.configure()
        original = (self.root / ".local/secrets.json").read_text()
        bootstrap.private_write(self.root / ".local/settings.json", json.dumps({"mode": "demo", "port": 3100, "api_port": 8100}))
        self.configure()
        self.assertEqual(self.values("compose.env")["LOCAL_MODE"], "connected")
        self.assertEqual(original, (self.root / ".local/secrets.json").read_text())
        self.assertEqual(self.values("compose.env")["LOCAL_WEB_PORT"], "3100")

    def test_cloud_or_overrides_cannot_redirect_local_database_or_auth(self):
        overrides = {"DATABASE_URL": "postgresql://shared.invalid/production", "DEBUG_MODE": "false",
                     "API_TOKEN": "synthetic-cloud-token", "POSTGRES_PASSWORD": "synthetic-cloud-db",
                     "MARKETING_HUB_VERIFY_SSL": "false", "GA4_AGENT_MODEL": "synthetic-model"}
        bootstrap.private_write(self.root / ".local/integrations.override.env", bootstrap.env_text(overrides))
        self.configure()
        backend = self.values("backend.env")
        self.assertIn("@db:5432/avanti_insights", backend["DATABASE_URL"])
        self.assertEqual(backend["DEBUG_MODE"], "true")
        self.assertNotEqual(backend["API_TOKEN"], overrides["API_TOKEN"])
        self.assertNotEqual(backend["POSTGRES_PASSWORD"], overrides["POSTGRES_PASSWORD"])
        self.assertEqual(backend["MARKETING_HUB_VERIFY_SSL"], "true")
        self.assertEqual(backend["GA4_AGENT_MODEL"], overrides["GA4_AGENT_MODEL"])

    def test_google_sheets_is_optional_and_pem_is_serialized_safely(self):
        keys = {**self.keys, "GOOGLE_SHEETS_PRIVATE_KEY": r"synthetic\nprivate\nkey"}
        bootstrap.private_write(self.root / "sources/backend/.env", bootstrap.env_text(keys))
        self.assertEqual(bootstrap.read_env(self.root / "sources/backend/.env")["GOOGLE_SHEETS_PRIVATE_KEY"], keys["GOOGLE_SHEETS_PRIVATE_KEY"])
        self.configure()

    def test_enabled_github_requires_envelope_configuration(self):
        keys = {**self.keys, "GITHUB_MCP_ENABLED": "true"}
        bootstrap.private_write(self.root / "sources/backend/.env", bootstrap.env_text(keys))
        with self.assertRaisesRegex(ValueError, "GITHUB_CREDENTIALS_SERVICE_TOKEN"):
            self.configure()

    def test_hub_must_use_https_and_no_embedded_credentials(self):
        for url in ("http://hub.invalid", "https://secret@hub.invalid", "https://hub.invalid?token=synthetic"):
            bootstrap.private_write(self.root / "sources/backend/.env", bootstrap.env_text(self.keys))
            bootstrap.private_write(self.root / ".local/integrations.override.env", bootstrap.env_text({"MARKETING_HUB_BASE_URL": url}))
            with self.assertRaisesRegex(ValueError, "HTTPS"):
                self.configure()

    def test_hub_endpoint_defaults_to_avanti_even_if_backend_sample_is_stale(self):
        values = {**self.keys, "MARKETING_HUB_BASE_URL": "https://13.217.147.225.nip.io"}
        bootstrap.private_write(self.root / "sources/backend/.env", bootstrap.env_text(values))
        self.configure()
        self.assertEqual(self.values("backend.env")["MARKETING_HUB_BASE_URL"], bootstrap.DEFAULT_MARKETING_HUB_BASE_URL)

    def test_literal_values_are_not_expanded_or_executed(self):
        values = {"SAMPLE": r"a'$(touch NEVER_CREATED)$HOME\literal\n"}
        path = self.root / "literal.env"
        path.write_text(bootstrap.env_text(values))
        self.assertEqual(bootstrap.read_env(path), values)
        self.assertFalse((self.root / "NEVER_CREATED").exists())

    def test_malformed_environment_and_control_characters_fail(self):
        path = self.root / "malformed.env"
        for content in ("export TOKEN=x", "TOKEN='unfinished", "TOKEN"):
            path.write_text(content)
            with self.assertRaises(ValueError):
                bootstrap.read_env(path)
        for value in ("line1\nline2", "null\x00byte"):
            with self.assertRaises(ValueError):
                bootstrap.env_text({"TOKEN": value})

    def test_port_validation_preserves_configuration(self):
        self.configure()
        original = (self.root / ".local/compose.env").read_text()
        for port, api_port in ((1, 8000), (70000, 8000), (3000, 3000)):
            with self.assertRaises(ValueError):
                self.configure(port, api_port)
        self.assertEqual(original, (self.root / ".local/compose.env").read_text())

    @unittest.skipIf(os.name == "nt", "Windows ACLs are verified by native script")
    def test_secret_files_are_owner_only(self):
        self.configure()
        for name in ("backend.env", "frontend.env", "compose.env", "secrets.json", "access.txt"):
            self.assertEqual((self.root / ".local" / name).stat().st_mode & 0o777, 0o600)
        self.assertEqual((self.root / "sources/backend/.env").stat().st_mode & 0o777, 0o600)

    def test_generated_local_passwords_are_not_printed(self):
        output = io.StringIO()
        with contextlib.redirect_stdout(output):
            bootstrap.configure(self.root)
        for secret in json.loads((self.root / ".local/secrets.json").read_text()).values():
            self.assertNotIn(secret, output.getvalue())


class ProjectPathTests(unittest.TestCase):
    def test_host_paths_round_trip_for_all_systems(self):
        cases = (
            ("macos", "/Users/Pessoa/Insights com espaços & #", "/sources/frontend"),
            ("linux", "/home/pessoa/Insights com espaços & #", "/sources/frontend"),
            ("windows", r"C:\Users\Pessoa\Insights com espaços & #", r"\sources\frontend"),
        )
        for platform, host_root, suffix in cases:
            with self.subTest(platform=platform):
                files = bootstrap.project_paths(host_root, platform)
                self.assertEqual(set(files), {"projects.json"})
                projects = json.loads(files["projects.json"])
                self.assertEqual(projects["frontend"], {"path": host_root + suffix})

    def test_rejects_relative_and_multiline_host_paths(self):
        for platform, path in (("macos", "relative"), ("windows", r"C:relative"),
                               ("linux", "/tmp/invalid\nfolder"), ("linux", "/tmp/invalid\x00")):
            with self.assertRaises(ValueError):
                bootstrap.project_paths(path, platform)

    def test_configure_uses_host_path_instead_of_container_mount(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder) / "container-mount"
            root.mkdir()
            shutil.copy(ROOT / "sources.lock", root)
            shutil.copytree(ROOT / "templates", root / "templates")
            with contextlib.redirect_stdout(io.StringIO()):
                bootstrap.private_write(root / "sources/backend/.env", bootstrap.env_text({key: "synthetic" for key in bootstrap.REQUIRED_INTEGRATIONS}))
                bootstrap.configure(root, None, None, "/Users/person/insights-local", "macos")
            projects = json.loads((root / ".local/projects.json").read_text())
            self.assertEqual(projects["backend"]["path"], "/Users/person/insights-local/sources/backend")


class LauncherTests(unittest.TestCase):
    @unittest.skipIf(os.name == "nt", "Windows launcher is tested in native PowerShell")
    @unittest.skipUnless(shutil.which("bash"), "Bash is not available")
    def test_start_requires_backend_env_before_compose_services(self):
        with tempfile.TemporaryDirectory() as folder:
            root = Path(folder)
            (root / ".local").mkdir()
            (root / ".local/compose.env").write_text("LOCAL_MODE='connected'\n")
            binary = root / "bin"
            binary.mkdir()
            docker = binary / "docker"
            docker.write_text('#!/bin/sh\nprintf "%s\\n" "$*" >> "$INSIGHTS_DOCKER_LOG"\n')
            docker.chmod(0o755)
            log = root / "docker.log"
            env = {**os.environ, "PATH": str(binary) + os.pathsep + os.environ["PATH"], "INSIGHTS_DOCKER_LOG": str(log)}
            result = subprocess.run(["bash", str(ROOT / "scripts/local.sh"), "start", "--root", str(root)],
                                    env=env, capture_output=True, text=True)
            self.assertEqual(result.returncode, 2, result.stderr)
            self.assertIn("sources/backend/.env", result.stderr)
            self.assertFalse(any("compose --project-name" in line for line in log.read_text().splitlines()))

    @unittest.skipIf(os.name == "nt", "Windows Bash is validated by its native CI shell")
    @unittest.skipUnless(shutil.which("bash"), "Bash is not available")
    def test_help_needs_no_installed_dependencies(self):
        result = subprocess.run(["bash", str(ROOT / "scripts/local.sh"), "help"], capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("setup", result.stdout)

    @unittest.skipIf(os.name == "nt", "Windows Bash is validated by its native CI shell")
    @unittest.skipUnless(shutil.which("bash"), "Bash is not available")
    def test_invalid_options_fail_before_system_changes(self):
        for arguments in (["setup", "--mode", "demo"], ["unknown"], ["start", "--mode", "connected"], ["setup", "--port", "1"]):
            result = subprocess.run(["bash", str(ROOT / "scripts/local.sh"), *arguments], capture_output=True, text=True)
            self.assertEqual(result.returncode, 2)


@unittest.skipIf(os.name == "nt", "Windows launcher is tested in native PowerShell")
@unittest.skipUnless(shutil.which("bash"), "Bash is not available")
class CheckFrontTests(unittest.TestCase):
    """check-front pauses the memory-heavy services, runs the check, and brings them back."""

    def run_check(self, *arguments, check_exit=0, running="api\nfrontend\nworker\ndb\n", extra_env=None):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        root = Path(folder.name)
        (root / ".local").mkdir()
        (root / ".local/compose.env").write_text("LOCAL_MODE='connected'\n")
        binary = root / "bin"
        binary.mkdir()
        docker = binary / "docker"
        docker.write_text(
            '#!/bin/sh\n'
            'printf "%s\\n" "$*" >> "$INSIGHTS_DOCKER_LOG"\n'
            'case "$*" in\n'
            '  *" ps --status running --services"*) printf "%b" "$INSIGHTS_RUNNING";;\n'
            '  *" run --rm "*) exit "$INSIGHTS_CHECK_EXIT";;\n'
            'esac\n'
        )
        docker.chmod(0o755)
        log = root / "docker.log"
        env = {**os.environ, "PATH": str(binary) + os.pathsep + os.environ["PATH"],
               "INSIGHTS_DOCKER_LOG": str(log), "INSIGHTS_RUNNING": running,
               "INSIGHTS_CHECK_EXIT": str(check_exit), **(extra_env or {})}
        result = subprocess.run(["bash", str(ROOT / "scripts/local.sh"), "check-front", *arguments, "--root", str(root)],
                                env=env, capture_output=True, text=True)
        compose = [line.split("compose.local.yml ", 1)[1] for line in (log.read_text() if log.exists() else "").splitlines()
                   if "compose.local.yml " in line]
        return result, compose

    def test_pauses_running_heavy_services_and_restarts_them(self):
        result, compose = self.run_check()
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(compose[0], "ps --status running --services")
        self.assertEqual(compose[1], "stop frontend worker")
        self.assertIn("run --rm --no-deps -T -e NODE_ENV=production -e NODE_OPTIONS=--max-old-space-size=4096 "
                      "frontend sh -c npm run lint; lint=$?; npm run build; build=$?;", compose[2])
        self.assertEqual(compose[3], "up -d --no-build --wait --wait-timeout 600 frontend worker")
        self.assertEqual(compose[4], "restart gateway")
        self.assertFalse(any("down" in line or "--volumes" in line for line in compose))

    def test_failed_check_still_restarts_services_and_keeps_exit_code(self):
        result, compose = self.run_check("types", check_exit=1)
        self.assertEqual(result.returncode, 1)
        self.assertIn("sh -c npx tsc --noEmit", compose[2])
        self.assertEqual(compose[-2:], ["up -d --no-build --wait --wait-timeout 600 frontend worker", "restart gateway"])

    def test_stopped_stack_is_checked_without_starting_anything(self):
        result, compose = self.run_check("build", running="")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(len(compose), 2)
        self.assertIn("sh -c npm run build", compose[1])

    def test_memory_cap_can_be_lowered_and_is_validated(self):
        result, compose = self.run_check("lint", extra_env={"INSIGHTS_CHECK_MEMORY_MB": "3072"})
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("NODE_OPTIONS=--max-old-space-size=3072", compose[2])
        result, compose = self.run_check(extra_env={"INSIGHTS_CHECK_MEMORY_MB": "4g"})
        self.assertEqual(result.returncode, 2)
        self.assertEqual(compose, [])

    def test_check_names_are_only_accepted_by_check_front(self):
        result = subprocess.run(["bash", str(ROOT / "scripts/local.sh"), "start", "build"], capture_output=True, text=True)
        self.assertEqual(result.returncode, 2)


if __name__ == "__main__":
    unittest.main()
