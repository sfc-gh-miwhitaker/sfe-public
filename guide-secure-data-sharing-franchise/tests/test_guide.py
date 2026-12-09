"""Pair-programmed by SE Community + Cortex Code.

Documentation, SQL, and teaching-board invariants for the Secure Data Sharing
franchise guide. Live behavior is verified by running sql/walkthrough.sql on
the test account.
"""

from pathlib import Path
import re
import unittest


PROJECT = Path(__file__).resolve().parents[1]
SQL = PROJECT / "sql"
BOARD = PROJECT / "diagrams" / "franchise-sharing-board.html"


def executable(source):
    """Strip comments and string literals."""
    return re.sub(r"--[^\n]*|/\*.*?\*/|'(?:''|[^'])*'", " ", source, flags=re.S)


class SecureDataSharingFranchiseGuideTests(unittest.TestCase):
    def setUp(self):
        self.walkthrough = (SQL / "walkthrough.sql").read_text()
        self.teardown = (SQL / "teardown.sql").read_text()
        self.readme = (PROJECT / "README.md").read_text()
        self.board = BOARD.read_text()

    def test_only_secure_views_are_shared(self):
        body = executable(self.walkthrough)
        self.assertNotRegex(body, r"GRANT\s+SELECT\s+ON\s+(TABLE\s+)?\S*PRIVATE")
        self.assertNotRegex(body, r"GRANT\s+USAGE\s+ON\s+SCHEMA\s+\S*PRIVATE")
        self.assertNotRegex(body, r"CREATE\s+OR\s+REPLACE\s+VIEW")
        self.assertEqual(len(re.findall(r"SECURE\s+VIEW", body)), 3)

    def test_share_uses_dedicated_database(self):
        body = executable(self.walkthrough)
        self.assertNotIn("SNOWFLAKE_EXAMPLE", body)
        self.assertRegex(body, r"GRANT\s+USAGE\s+ON\s+DATABASE\s+SFE_FRANCHISE_HQ\s+TO\s+SHARE")

    def test_no_consumer_added_by_default(self):
        self.assertNotRegex(executable(self.walkthrough), r"ADD\s+ACCOUNTS")

    def test_simulation_is_unset(self):
        self.assertIn("UNSET SIMULATED_DATA_SHARING_CONSUMER", self.walkthrough)

    def test_no_placeholders_to_edit(self):
        self.assertNotRegex(executable(self.walkthrough), r"<[a-z_]+>")

    def test_teardown_removes_everything(self):
        body = executable(self.teardown)
        for name in ("SFE_FRANCHISE_SHARE", "SFE_FRANCHISE_HQ", "SFE_SDS_FRANCHISE_WH"):
            self.assertIn(name, body)
        self.assertNotIn("SNOWFLAKE_EXAMPLE", body)

    def test_readme_has_ten_diagrams(self):
        self.assertGreaterEqual(self.readme.count("```mermaid"), 10)

    def test_board_has_ten_panels_and_no_external_refs(self):
        self.assertEqual(len(re.findall(r'<section class="panel', self.board)), 10)
        self.assertNotRegex(self.board, r'(src|href)="(https?:)?//')
        self.assertNotRegex(self.board, r"\son[a-z]+=")
        self.assertNotIn("/libs/", self.board)
        self.assertNotRegex(self.board, r"\bfetch\(|XMLHttpRequest|localStorage")

    def test_readme_links_resolve(self):
        for target in re.findall(r"\]\(((?:sql/|diagrams/|ELI5)[^)#]+)", self.readme):
            self.assertTrue((PROJECT / target).exists(), target)

    def test_dates_agree(self):
        expires = re.search(r"\*\*Expires:\*\* (\d{4}-\d{2}-\d{2})", self.readme).group(1)
        self.assertIn(expires.replace("-", "--"), self.readme)
        for text in (self.walkthrough, self.teardown, self.board, (PROJECT / "ELI5.md").read_text()):
            self.assertIn(expires, text)

    def test_no_em_dashes(self):
        for path in PROJECT.rglob("*"):
            if path.suffix in {".md", ".sql", ".py", ".html"}:
                self.assertNotIn("\u2014", path.read_text(), str(path))


if __name__ == "__main__":
    unittest.main()
