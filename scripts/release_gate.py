"""Publication main : les deux campagnes du SHA exact doivent être vertes."""
import json
import os
import subprocess
import time

WORKFLOWS = ("ui-tests.yml", "ci-module.yml")


def state(runs, sha):
    matches = [r for r in runs if r["head_sha"] == sha and r["head_branch"] == "main"
               and r["event"] in ("push", "workflow_dispatch")]
    if not matches:
        return "pending"
    latest = max(matches, key=lambda r: r["id"])
    if latest["status"] != "completed":
        return "pending"
    return "success" if latest["conclusion"] == "success" else "failure"


def api(path):
    return json.loads(subprocess.check_output(["gh", "api", path], text=True))


def main():
    repo, sha = os.environ["GITHUB_REPOSITORY"], os.environ["GITHUB_SHA"]
    # CI-10 : les campagnes peuvent attendre longtemps une machine Mac ; ne pas abandonner trop tôt.
    deadline = time.monotonic() + 13800
    while time.monotonic() < deadline:
        if api(f"repos/{repo}/git/ref/heads/main")["object"]["sha"] != sha:
            raise SystemExit("Main a avancé : cette publication est annulée.")
        result = {name: state(api(f"repos/{repo}/actions/workflows/{name}/runs?head_sha={sha}&branch=main&per_page=50")["workflow_runs"], sha)
                  for name in WORKFLOWS}
        print(result, flush=True)
        if "failure" in result.values():
            raise SystemExit("Validation échouée : aucune publication.")
        if all(value == "success" for value in result.values()):
            return
        time.sleep(30)
    raise SystemExit("Validations non confirmées avant expiration : aucune publication.")


if __name__ == "__main__":
    main()
