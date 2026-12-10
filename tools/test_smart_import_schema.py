
"""Independent JSON Schema checks for public, synthetic Smart Import v1 files."""

import copy
import json
from pathlib import Path
import re
import unittest

from jsonschema import Draft202012Validator, FormatChecker


ROOT = Path(__file__).resolve().parents[1] / "docs" / "import-protocol"
SCHEMA = ROOT / "schemas" / "todorbit-import-v1.schema.json"
SCHEMA_V2 = ROOT / "schemas" / "todorbit-import-v2.schema.json"


class SmartImportSchemaTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.schema = json.loads(SCHEMA.read_text(encoding="utf-8"))
        cls.validator = Draft202012Validator(cls.schema, format_checker=FormatChecker())
        cls.schema_v2 = json.loads(SCHEMA_V2.read_text(encoding="utf-8"))
        cls.validator_v2 = Draft202012Validator(cls.schema_v2, format_checker=FormatChecker())
        cls.example = json.loads((ROOT / "examples/minimal.todorbit").read_text(encoding="utf-8"))

    def test_public_schema_and_examples(self):
        Draft202012Validator.check_schema(self.schema)
        Draft202012Validator.check_schema(self.schema_v2)
        examples = sorted((ROOT / "examples").glob("*.todorbit"))
        self.assertGreaterEqual(len(examples), 9)
        for example in examples:
            with self.subTest(fixture=example.name):
                payload = json.loads(example.read_text(encoding="utf-8"))
                validator = (
                    self.validator_v2 if payload.get("version") == 2 else self.validator
                )
                validator.validate(payload)

    def test_schema_negative_controls_reject_the_expected_keyword(self):
        for key, value, keyword in [
            ("format", "wrong-format", "const"),
            ("version", 2, "const"),
            ("title", None, "type"),
            ("tags", [], "additionalProperties"),
        ]:
            with self.subTest(key=key):
                errors = list(self.validator.iter_errors({**self.example, key: value}))
                self.assertIn(keyword, [error.validator for error in errors])
        invalid_date = copy.deepcopy(self.example)
        invalid_date["tasks"][0]["deadline"] = "2099-02-30"
        errors = list(self.validator.iter_errors(invalid_date))
        self.assertIn("format", [error.validator for error in errors])
        invalid_event = json.loads((ROOT / "examples/mixed.todorbit").read_text(encoding="utf-8"))
        invalid_event["events"][0]["startsAt"] = "2099-03-17T25:00:00Z"
        self.assertIn("format", [error.validator for error in self.validator.iter_errors(invalid_event)])

    def test_schema_and_documented_capabilities_agree_on_envelope_fields(self):
        specification = (ROOT / "SPECIFICATION.md").read_text(encoding="utf-8")
        instructions = (ROOT / "AI-INSTRUCTIONS.txt").read_text(encoding="utf-8")
        fields = {
            key
            for key, definition in self.schema["properties"].items()
            if definition.get("type") == "array"
        }
        collections = specification.split("## Field meanings", 1)[0]
        table_fields = set(re.findall(r"^\| ([a-z][a-zA-Z]+) \|", collections, re.MULTILINE))
        self.assertEqual(fields, table_fields)
        ai_fields = instructions.split("and categories,", 1)[1].split(".", 1)[0]
        self.assertEqual(fields, {"categories", *(key.strip() for key in ai_fields.split(","))})


if __name__ == "__main__":
    unittest.main()
