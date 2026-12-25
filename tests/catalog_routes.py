"""Offline route catalog regression tests; entirely synthetic FTS and database."""
import sqlite3
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "backend"))
import catalogs


class CatalogRoutes(unittest.TestCase):
    def test_explicit_dose_form_routes(self):
        for label, expected in [
            ("Fixture 5 MG Oral Tablet", "Oral"),
            ("Fixture 10 MG Extended Release Oral Capsule [Brand]", "Oral"),
            ("Fixture 1 MG/ML Oral Solution", "Oral"),
            ("Fixture 1 MG/ML Ophthalmic Solution", "Ophthalmic (eye)"),
            ("Fixture 1 MG/ML Otic Solution", "Otic (ear)"),
            ("Fixture 10 MCG/ACTUAT Metered Dose Nasal Spray", "Intranasal"),
            ("Fixture 5 MG/ML Inhalation Solution", "Inhalation"),
            ("Fixture 1 MG/G Topical Cream", "Topical"),
            ("Fixture 1 MG/DAY Transdermal System", "Transdermal"),
            ("Fixture 5 MG Sublingual Tablet", "Sublingual"),
            ("Fixture 5 MG Rectal Suppository", "Rectal"),
        ]:
            with self.subTest(label=label):
                self.assertEqual(catalogs.product_route(label), expected)

    def test_no_guessing(self):
        for label in [
            "Fixture", "Fixture Oral Tablet", "Fixture 5 MG Tablet",
            "Fixture 1 MG/ML Injectable Solution", "Fixture 1 MG Prefilled Syringe",
            "Fixture 1 MG/ML Injection", "Fixture 1 MG/ML Solution",
            "Fixture 1 MG/ML Mucous Membrane Topical Solution",
            "Fixture 1 MG/ML Oral Solution or Nasal Spray",
            "Fixture 5 MG [Oral Tablet]", "Fixture 1 MG/ML Irrigation Solution",
            "Fixture 5 MG Oral Tablet / Fixture 1 MG/ML Nasal Spray",
        ]:
            with self.subTest(label=label):
                self.assertIsNone(catalogs.product_route(label))

    def test_existing_catalog_schema_and_exact_selection(self):
        original = catalogs.ROOT
        with tempfile.TemporaryDirectory() as temp:
            try:
                catalogs.ROOT = Path(temp)
                with sqlite3.connect(catalogs.ROOT / "rxnorm.db") as db:
                    # Exactly the existing installed schema; no reimport or migration.
                    db.execute("CREATE VIRTUAL TABLE terms USING fts5(code,label)")
                    db.executemany("INSERT INTO terms VALUES(?,?)", [
                        ("001", "Fixture 5 MG Oral Tablet"),
                        ("002", "Fixture 10 MG Oral Tablet"),
                        ("003", "Fixture 1 MG/ML Ophthalmic Solution"),
                        ("004", "Fixture 1 MG/ML Injectable Solution"),
                        ("005", "Fixture"),
                    ])
                results = catalogs.search("rxnorm", "Fixture")
                grouped = next(r for r in results if r.get("forms"))
                self.assertEqual(grouped["code"], "")
                self.assertNotIn("route", grouped)
                self.assertEqual({f["code"]: f["route"] for f in grouped["forms"]},
                                 {"001": "Oral", "002": "Oral"})
                explicit = next(r for r in results if r["code"] == "003")
                self.assertEqual(explicit["route"], "Ophthalmic (eye)")
                self.assertNotIn("route", next(r for r in results if r["code"] == "004"))
                with sqlite3.connect(catalogs.ROOT / "ndc.db") as db:
                    db.execute("CREATE VIRTUAL TABLE terms USING fts5(code,label)")
                    db.execute("INSERT INTO terms VALUES(?,?)",
                               ("00001-0001", "Fixture 5 MG Oral Tablet"))
                ndc = catalogs.search("ndc", "Fixture")[0]
                self.assertEqual(ndc["code"], "00001-0001")
                self.assertNotIn("route", ndc)
            finally:
                catalogs.ROOT = original


if __name__ == "__main__":
    unittest.main()
