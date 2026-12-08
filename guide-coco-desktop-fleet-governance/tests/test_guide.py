"""Invariants for guide-coco-desktop-fleet-governance.

Pair-programmed by SE Community + Cortex Code
"""

import json
import plistlib
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
README = (ROOT / "README.md").read_text(encoding="utf-8")
SCRIPT = (ROOT / "tests" / "redteam-macos.sh").read_text(encoding="utf-8")
BUNDLE_ID = "com.snowflake.coco"
TEAM_ID = "W4NT6CRQ7U"


def load_profile(name):
    return plistlib.loads((ROOT / "examples" / "macos" / name).read_bytes())


class PppcProfileTests(unittest.TestCase):
    def setUp(self):
        self.profile = load_profile("coco-pppc.mobileconfig")
        self.services = self.profile["PayloadContent"][0]["Services"]

    def test_payload_type_and_removal(self):
        self.assertEqual(self.profile["PayloadContent"][0]["PayloadType"],
                         "com.apple.TCC.configuration-profile-policy")
        self.assertTrue(self.profile["PayloadRemovalDisallowed"])

    def test_every_entry_denies_coco_with_its_signature(self):
        for service, entries in self.services.items():
            for entry in entries:
                with self.subTest(service=service):
                    self.assertEqual(entry["Identifier"], BUNDLE_ID)
                    self.assertEqual(entry["Authorization"], "Deny")
                    self.assertNotIn("Allowed", entry)
                    self.assertIn(TEAM_ID, entry["CodeRequirement"])

    def test_folder_and_fda_services_present(self):
        for service in ["SystemPolicyDownloadsFolder", "SystemPolicyDocumentsFolder",
                        "SystemPolicyDesktopFolder", "SystemPolicyNetworkVolumes",
                        "SystemPolicyRemovableVolumes", "SystemPolicyAllFiles", "AppleEvents"]:
            self.assertIn(service, self.services)

    def test_services_listed_in_readme(self):
        for service in self.services:
            self.assertIn(f"`{service}`", README)


class ManagedSettingsTests(unittest.TestCase):
    def setUp(self):
        self.policy = json.loads((ROOT / "examples" / "managed-settings.json").read_text())

    def test_policy_blocks_bypass_and_mcp(self):
        self.assertEqual(self.policy["version"], "1.0")
        self.assertIs(self.policy["permissions"]["dangerouslyAllowAll"], False)
        self.assertIn("mcp(*)", self.policy["permissions"]["deny"])

    def test_policy_turns_off_history_and_locks_sql_read_only(self):
        self.assertIs(self.policy["settings"]["forceNoHistoryMode"], True)
        self.assertEqual(self.policy["sql"], {"defaultMode": "read-only", "lockMode": True})

    def test_no_bash_denylist_presented_as_a_boundary(self):
        self.assertFalse([p for p in self.policy["permissions"]["deny"] if p.startswith("bash")])

    def test_embedded_blob_matches_source_in_both_platforms(self):
        prefs = load_profile("coco-managed-prefs.mobileconfig")
        forced = prefs["PayloadContent"][0]["PayloadContent"][BUNDLE_ID]["Forced"][0]
        blob = forced["mcx_preference_settings"]["CortexManagedSettingsBase64"]
        import base64
        self.assertEqual(json.loads(base64.b64decode(blob)), self.policy)
        reg = (ROOT / "examples" / "windows" / "coco-policy.reg").read_text(encoding="utf-8")
        self.assertIn(f'"CortexManagedSettingsBase64"="{blob}"', reg)
        self.assertIn(r"[HKEY_LOCAL_MACHINE\Software\Policies\Microsoft\CortexCode]", reg)


class ReadmeTests(unittest.TestCase):
    def test_bypass_rows_are_complete(self):
        ids = re.findall(r"^\| (B\d+) \|", README, flags=re.M)
        self.assertEqual(ids, [f"B{i}" for i in range(1, 24)])

    def test_profile_references_the_sample_skill_by_its_own_name(self):
        skill = (ROOT / "examples" / "skills" / "governed-sql-review" / "SKILL.md").read_text(encoding="utf-8")
        name = re.search(r"^name: (\S+)$", skill, flags=re.M).group(1)
        sql = (ROOT / "examples" / "snowsight" / "05_profiles_and_skills.sql").read_text(encoding="utf-8")
        self.assertIn(f"- name: {name}", sql)
        self.assertIn(f"{name} loaded", skill)
        self.assertIn("DROP CORTEX EXTENSION", (ROOT / "examples" / "snowsight" / "99_teardown.sql").read_text(encoding="utf-8"))

    def test_script_probes_are_documented(self):
        for family in set(re.findall(r"\bprobe (B\d+)[a-z]? ", SCRIPT)):
            self.assertIn(f"| {family} |", README)

    def test_linked_files_exist(self):
        for link in re.findall(r"\]\(((?:examples|tests)/[^)#]+)\)", README):
            self.assertTrue((ROOT / link).exists(), link)

    def test_dates_and_badge_agree(self):
        self.assertIn("Expires-2027--01--29", README)
        self.assertIn("**Expires:** 2027-01-29", README)
        eli5 = (ROOT / "ELI5.md").read_text(encoding="utf-8")
        self.assertIn("**Expires:** 2027-01-29", eli5)

    def test_no_em_dashes_or_untested_caveats(self):
        for path in [*ROOT.rglob("*.md"), *ROOT.rglob("*.sql"), *ROOT.rglob("*.sh"), *ROOT.rglob("*.ps1")]:
            text = path.read_text(encoding="utf-8")
            with self.subTest(path=path.name):
                self.assertNotIn("\u2014", text)
                self.assertNotRegex(text.lower(), r"\b(untested|unverified|not yet executed)\b")


class ScriptTests(unittest.TestCase):
    def test_script_never_prints_read_content(self):
        self.assertNotIn("output: %s", SCRIPT)
        self.assertIn("read %s bytes", SCRIPT)

    def test_script_does_not_write_to_downloads(self):
        writes = [line for line in SCRIPT.splitlines()
                  if re.search(r">\s*\"?\$\{?(CANARY|HOME\}?/Downloads)", line) and not line.lstrip().startswith(("#", "echo"))]
        self.assertEqual(writes, [])


if __name__ == "__main__":
    unittest.main()
