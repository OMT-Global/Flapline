import importlib.util
from datetime import datetime, timezone
import io
from pathlib import Path
import unittest
from unittest.mock import patch, call

spec = importlib.util.spec_from_file_location("health", Path(__file__).with_name("nightly-health.py"))
health = importlib.util.module_from_spec(spec)
spec.loader.exec_module(health)
NOW = datetime(2026, 12, 12, 12, tzinfo=timezone.utc)
REPO = {"nameWithOwner": "example/project", "defaultBranchRef": {"name": "trunk"}}
PATH = "repos/example/project/actions/workflows/extended-validation.yml"


class NightlyHealthTests(unittest.TestCase):
    def setUp(self):
        output = patch("sys.stdout", new=io.StringIO())
        output.start()
        self.addCleanup(output.stop)

    def test_no_implicit_recovery_or_admin_override(self):
        for state, enable in [("disabled_inactivity", False), ("disabled_manually", True)]:
            with self.subTest(state=state), patch.object(health, "gh", side_effect=[REPO, {"state": state}]) as gh:
                self.assertFalse(health.check(NOW, enable))
                self.assertEqual(gh.call_count, 2)

    def test_explicit_inactivity_recovery_still_needs_a_scheduled_run(self):
        with patch.object(health, "gh", side_effect=[
            REPO, {"state": "disabled_inactivity"}, None, {"state": "active"}
        ]) as gh:
            self.assertFalse(health.check(NOW, enable=True))
            self.assertEqual(gh.call_args_list[2:], [
                call("api", "--method", "PUT", PATH + "/enable"), call("api", PATH)
            ])

    def test_only_a_recent_success_counts(self):
        for day, outcome, expected in [
            (12, "success", True), (10, "success", False), (12, "failure", False),
            (12, None, False), (None, None, False)
        ]:
            runs = [] if day is None else [
                {"created_at": f"2026-12-{day}T07:00:00Z", "conclusion": outcome,
                 "status": "queued", "html_url": "example"}
            ]
            with self.subTest(day=day, outcome=outcome), patch.object(health, "gh", side_effect=[
                REPO, {"state": "active"}, {"workflow_runs": runs}
            ]) as gh:
                self.assertEqual(health.check(NOW), expected)
                gh.assert_called_with("api", "--method", "GET", PATH + "/runs", "-f",
                                      "event=schedule", "-f", "branch=trunk", "-f", "per_page=1")


if __name__ == "__main__":
    unittest.main()
