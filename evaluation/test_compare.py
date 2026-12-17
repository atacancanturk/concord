import unittest
from unittest.mock import patch

import compare


class ComparisonTests(unittest.TestCase):
    def test_rules_match_frozen_examples_without_model_files(self):
        report = compare.score("rules")
        self.assertEqual(report["cases"], 8)
        self.assertEqual(report["exact"], 8)
        self.assertEqual(report["correct_abstentions"], 4)
        self.assertEqual(report["failed_cases"], [])
        self.assertFalse(report["blocked"])

    def test_distinguish_wrong_amount_invalid_output_and_unnecessary_abstention(self):
        predictions = [(expected, 10) for _, expected in compare.CASES]
        predictions[0] = (None, 10)
        predictions[3] = (123, 10)
        predictions[4] = ("invalid", 10)
        with patch.object(compare, "predict", side_effect=predictions):
            report = compare.score("fixture", endpoint=True)
        self.assertEqual(report["failed_cases"], [1, 4, 5])
        self.assertEqual(report["exact"], 5)
        self.assertEqual(report["correct_abstentions"], 2)
        self.assertEqual(report["unsupported_amounts"], 1)
        self.assertEqual(report["invalid"], 1)
        self.assertEqual(report["tokens"], 80)
        self.assertTrue(report["blocked"])
