"""Verify the latest scheduled Flapline run. Never dispatch a workflow."""
import argparse
from datetime import datetime, timedelta, timezone
import json
import subprocess
import sys


def gh(*args):
    output = subprocess.check_output(["gh", *args], text=True, timeout=20)
    return json.loads(output) if output.strip() else None


def check(now, enable=False):
    repo = gh("repo", "view", "--json", "nameWithOwner,defaultBranchRef")
    slug = repo["nameWithOwner"]
    branch = repo["defaultBranchRef"]["name"]
    path = f"repos/{slug}/actions/workflows/extended-validation.yml"
    state = gh("api", path)["state"]
    print(f"{slug} Extended Validation is {state}.")
    if state == "disabled_inactivity" and enable:
        gh("api", "--method", "PUT", path + "/enable")
        state = gh("api", path)["state"]
        print(f"After recovery the workflow is {state}. Verify the next scheduled run.")
        return False
    if state != "active":
        return False

    runs = gh("api", "--method", "GET", path + "/runs", "-f", "event=schedule",
              "-f", f"branch={branch}", "-f", "per_page=1")["workflow_runs"]
    if not runs:
        print("No scheduled runs found.")
        return False
    run = runs[0]
    created = datetime.fromisoformat(run["created_at"].replace("Z", "+00:00"))
    print(f"{created.isoformat()} {run['conclusion'] or run['status']} {run['html_url']}")
    # Allow one missed night or delayed delivery. Push and manual runs do not count.
    return run["conclusion"] == "success" and timedelta(0) <= now - created <= timedelta(hours=48)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--enable", action="store_true",
                        help="Re-enable only if GitHub disabled this workflow for inactivity")
    args = parser.parse_args()
    try:
        sys.exit(0 if check(datetime.now(timezone.utc), args.enable) else 1)
    except (subprocess.SubprocessError, OSError, ValueError, KeyError, TypeError) as error:
        print(f"Could not verify nightly validation. {error}", file=sys.stderr)
        sys.exit(2)
