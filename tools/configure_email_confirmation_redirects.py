"""Add Staging signup callbacks without replacing shared Tenant/Admin Auth settings."""
import argparse
import json
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
PROJECT = "myetpfavvwuevdcybdes"
CLI = ROOT.parent / "rental_app_demo/tool/backend-cli/node_modules/.bin/supabase.cmd"
PRIVATE = ROOT / "output/package-hosted-private/email-confirmation-config"
ADDITIONS = [
    "io.smartrental.app://auth-callback",
    "http://localhost:*/auth/confirm",
    "http://127.0.0.1:*/auth/confirm",
]


def cli(*args, workdir=ROOT):
    result = subprocess.run([str(CLI), *args], cwd=workdir, capture_output=True,
                            text=True, encoding="utf-8", errors="replace")
    if result.returncode:
        if '403' in result.stdout + result.stderr:
            raise RuntimeError("Supabase returned 403: a project Owner/Administrator must save the redirect URLs. No Auth settings were updated.")
        raise RuntimeError("Supabase command failed; no credentials are printed.")
    start = result.stdout.find("{")
    if start < 0:
        raise RuntimeError("Expected structured Supabase output.")
    return json.JSONDecoder().raw_decode(result.stdout[start:])[0]


def changed_settings(snapshot):
    return {".".join(row["path"]): row["remote"] for row in snapshot["changes"]}


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--apply", action="store_true")
    args = parser.parse_args()
    PRIVATE.mkdir(parents=True, exist_ok=True)
    before = cli("config", "pull", "--project-ref", PROJECT, "--dry-run",
                 "--output-format", "json")
    (PRIVATE / "before.json").write_text(json.dumps(before, indent=2), encoding="utf-8")
    settings = changed_settings(before)
    existing = settings.get("auth.additional_redirect_urls", [])
    desired = list(dict.fromkeys([*existing, *ADDITIONS]))
    workdir = PRIVATE / "scoped-workspace"
    (workdir / "supabase").mkdir(parents=True, exist_ok=True)
    # Declare only this one Auth property. CLI leaves all undeclared remote
    # properties alone, including email confirmation and the shared Site URL.
    (workdir / "supabase/config.toml").write_text(
        'project_id = "SmartRental_Email_Confirmation"\n[auth]\n'
        + "additional_redirect_urls = " + json.dumps(desired) + "\n",
        encoding="utf-8")
    diff = cli("config", "diff", "--project-ref", PROJECT, "--output-format", "json",
               workdir=workdir)
    (PRIVATE / "diff.json").write_text(json.dumps(diff, indent=2), encoding="utf-8")
    writes = [row for row in diff["changes"] if row.get("declared") and
              row.get("class") != "remote_only"]
    if any(row["path"] != ["auth", "additional_redirect_urls"] for row in writes):
        raise RuntimeError("Refusing an unrelated Auth/config change.")
    if args.apply:
        # Do not overwrite a teammate's newly-added redirect in the interim.
        latest = cli("config", "pull", "--project-ref", PROJECT, "--dry-run",
                     "--output-format", "json")
        if changed_settings(latest) != settings:
            raise RuntimeError("Remote settings changed; rerun to preserve the latest values.")
        result = cli("config", "push", "--project-ref", PROJECT, "--yes",
                     "--output-format", "json", workdir=workdir)
        (PRIVATE / "push.json").write_text(json.dumps(result, indent=2), encoding="utf-8")
        after = cli("config", "pull", "--project-ref", PROJECT, "--dry-run",
                    "--output-format", "json")
        (PRIVATE / "after.json").write_text(json.dumps(after, indent=2), encoding="utf-8")
        after_settings = changed_settings(after)
        if after_settings.get("auth.additional_redirect_urls") != desired:
            raise RuntimeError("Redirect allow-list did not match the expected result.")
        for key in set(settings) | set(after_settings):
            if key != "auth.additional_redirect_urls" and settings.get(key) != after_settings.get(key):
                raise RuntimeError("An unrelated config value changed; inspect the private receipt.")
    print(json.dumps({"project": PROJECT, "applied": args.apply,
                      "only_changed_setting": "auth.additional_redirect_urls",
                      "redirects": desired, "email_confirmation_retained": True,
                      "shared_site_url_retained": True}, indent=2))


if __name__ == "__main__":
    main()
