import unittest

from check_artifacts import blocked


class ArtifactChecks(unittest.TestCase):
    def test_browser_outputs_are_blocked_at_any_depth(self):
        for name in ("playwright-report/index.html", "test-results/trace.png",
                     "web/playwright-report/data/example.json", "web/TEST-RESULTS/case/screen.png"):
            with self.subTest(name=name):
                self.assertTrue(blocked(name))

    def test_examples_and_similar_names_remain_allowed(self):
        for name in (".env.example", "docs/test-results.md", "src/playwright-reporting/index.html"):
            with self.subTest(name=name):
                self.assertFalse(blocked(name))
