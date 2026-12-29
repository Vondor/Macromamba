# SPDX-FileCopyrightText: 2026 Macromamba contributors
# SPDX-License-Identifier: GPL-3.0-or-later
"""Tests tools/make_foods.py with a made-up source: python3 -I test/make_foods_test.py"""

import hashlib
import pathlib
import subprocess
import sys
import tempfile
import unittest
import zipfile
from xml.sax.saxutils import escape

ROOT = pathlib.Path(__file__).resolve().parent.parent
TOOL = ROOT / "tools/make_foods.py"
MAIN = 'xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"'

UNITS = dict(
    line.split() for line in (ROOT / "tools/foods/nutrients.txt").read_text().splitlines()
    if line and line[0] != "#"
)
PARTS = {
    "NA": "mg", "STARCH": "g", "OLSAC": "g", "POLYL": "g", "RETOL": "ug",
    "CARTB": "ug", "CAROTPAXB": "ug", "CHOCAL": "ug", "ERGCAL": "ug",
    "VITK1": "ug", "VITK2": "ug", "FOLFD": "ug", "FOLAC": "ug", "NIA": "mg", "TRP": "g",
    **{c: "g" for c in "MNSAC GLUS FRUS GALS DISAC SUCS MALS LACS".split()},
    **{f"F{n}:0": "g" for n in (4, 6, 8, 10, 12, 14, 15, 16, 17, 18, 20, 22, 24)},
}
CODES = {**UNITS, **PARTS}


def letters(number):
    text = ""
    while number:
        number, rest = divmod(number - 1, 26)
        text = chr(65 + rest) + text
    return text


def head(units=CODES):
    titles = ["BLS Code", "Lebensmittelbezeichnung", "Food name"]
    for code, unit in units.items():
        titles += [
            f"{code} Example [{unit.replace('u', 'µ')}/100g]",
            f"{code} Datenherkunft", f"{code} Referenz",
        ]
    return titles


def food(code, name="Beispiel", origin="Formelberechnung", **values):
    """A row; every nutrient is 1 unless given. None is an empty cell."""
    row = [code, name, f"{name} (en)"]
    for nutrient in CODES:
        row += [values.get(nutrient.replace(":", "_"), 1), origin, "-"]
    return row


def write_book(path, rows):
    texts, lines = [], []
    for y, row in enumerate(rows, 1):
        cells = ""
        for x, value in enumerate(row, 1):
            ref = f"{letters(x)}{y}"
            if isinstance(value, str):
                cells += f'<c r="{ref}" t="s"><v>{len(texts)}</v></c>'
                # In two pieces, as Excel does with formatted text.
                cut = len(value) // 2
                texts.append("".join(
                    f'<r><t xml:space="preserve">{escape(t)}</t></r>'
                    for t in (value[:cut], value[cut:])
                ))
            elif value is None:
                cells += f'<c r="{ref}"/>'
            else:
                cells += f'<c r="{ref}"><v>{value!r}</v></c>'
        lines.append(f'<row r="{y}">{cells}</row>')
    with zipfile.ZipFile(path, "w") as book:
        book.writestr("xl/sharedStrings.xml", f"<sst {MAIN}>" + "".join(
            f"<si>{text}</si>" for text in texts) + "</sst>")
        book.writestr(
            "xl/worksheets/sheet1.xml",
            f"<worksheet {MAIN}><sheetData>{''.join(lines)}</sheetData></worksheet>",
        )


class MakeFoods(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.folder = pathlib.Path(folder.name)
        self.book = self.folder / "source.xlsx"
        self.output = self.folder / "foods.tsv"

    def run_tool(self, rows, *arguments, titles=None):
        write_book(self.book, [titles or head(), *rows])
        digest = hashlib.sha256(self.book.read_bytes()).hexdigest()
        return subprocess.run(
            [sys.executable, "-I", TOOL, self.book, self.output,
             "--sha256", digest, *arguments],
            capture_output=True, text=True, encoding="utf-8",
        )

    def foods(self, *rows, arguments=()):
        result = self.run_tool(rows, *arguments)
        self.assertEqual(result.returncode, 0, result.stderr)
        lines = [
            line.split("\t") for line in self.output.read_text("utf-8").splitlines()
            if line[0] != "#"
        ]
        titles = [title.split("[")[0] for title in lines[1]]
        return {line[0]: dict(zip(titles, line, strict=True)) for line in lines[2:]}

    def one(self, **values):
        return self.foods(food("X000001", **values))["X000001"]

    def test_values_as_in_the_source(self):
        found = self.one(
            FE=0.9, ZN=0.0069000000000000008, P=0.000055, K=44420, CA=100,
            MG="-", ID=None, VITC="TR", VITE="<LOD", THIA="<LOQ",
            RIBF="<LOD or <LOQ", VITB12=0,
        )
        expected = {
            "FE": "0.9", "ZN": "0.0069", "P": "0.000055", "K": "44420", "CA": "100",
            "MG": "-", "ID": "-", "VITC": "tr", "VITE": "tr", "THIA": "tr",
            "RIBF": "tr", "VITB12": "0", "ENERCC": "1",
        }
        self.assertEqual({key: found[key] for key in expected}, expected)

    def test_a_zero_that_hides_a_gap(self):
        for total, part in [
            ("NACL", "NA"), ("SUGAR", "MNSAC"), ("SUGAR", "GALS"), ("FASAT", "F4_0"),
            ("VITA", "CAROTPAXB"), ("VITD", "ERGCAL"), ("VITK", "VITK1"),
            ("FOL", "FOLFD"), ("NIAEQ", "TRP"),
        ]:
            with self.subTest(total=total, part=part):
                self.assertEqual(self.one(**{total: 0, part: "-"})[total], "-")
                self.assertEqual(self.one(**{total: 0, part: None})[total], "-")
                self.assertEqual(self.one(**{total: 0, part: "<LOD"})[total], "tr")
                # Known, or not a 0.
                self.assertEqual(self.one(**{total: 0, part: 0})[total], "0")
                self.assertEqual(self.one(**{total: 2, part: "-"})[total], "2")
        # Unknown wins over traces.
        found = self.one(VITD=0, CHOCAL="TR", ERGCAL="-")
        self.assertEqual(found["VITD"], "-")
        # A 0 that was not worked out from the parts stands on its own.
        row = food("X000001", origin="Analyse", VITD=0, ERGCAL="-")
        self.assertEqual(self.foods(row)["X000001"]["VITD"], "0")

    def test_at_least(self):
        found = self.one(STARCH="-", CHO=0, ENERCC=25)
        self.assertEqual((found["CHO"], found["ENERCC"]), (">=0", ">=25"))
        found = self.one(FAT="-", CHO=3, ENERCC=25)
        self.assertEqual((found["CHO"], found["ENERCC"]), ("3", ">=25"))
        found = self.one(STARCH="<LOD", CHO=0, ENERCC=25)
        self.assertEqual((found["CHO"], found["ENERCC"]), ("tr", "25"))

    def test_names_and_order(self):
        found = self.foods(
            food("X000002", name=" Käse &  Ei "), food("X000001"),
        )
        self.assertEqual(list(found), ["X000001", "X000002"])
        self.assertEqual(found["X000002"]["name:de"], "Käse & Ei")
        self.assertEqual(found["X000002"]["name:en"], "Käse & Ei (en)")

    def test_twice_the_same(self):
        rows = [food("X000001", FE=0.1 + 0.2), food("X000002")]
        self.foods(*rows)
        first = self.output.read_bytes()
        self.foods(*rows)
        self.assertEqual(self.output.read_bytes(), first)
        self.assertNotIn(b"\r", first)

    def test_shorter_lists(self):
        (self.folder / "nutrients.txt").write_text("FE mg\n")
        left_out = self.folder / "left-out.txt"
        left_out.write_text("# none\nX000002 not a food\n")
        lists = ("--lists", self.folder)
        found = self.foods(food("X000001"), food("X000002"), arguments=lists)
        self.assertEqual(list(found), ["X000001"])
        self.assertEqual(list(found["X000001"]), ["code", "name:de", "name:en", "FE"])
        result = self.run_tool([food("X000001"), food("X000002")], *lists)
        self.assertIn("left out: X000002 not a food", result.stdout)
        # In the list, but not in the source; or without a reason.
        self.assertIn("X000002", self.run_tool([food("X000001")], *lists).stderr)
        left_out.write_text("X000002\n")
        self.assertNotEqual(self.run_tool([food("X000002")], *lists).returncode, 0)

    def test_stops_at_the_unexpected(self):
        wrong_unit = {**CODES, "VITB6": "mg"}
        no_part = {code: unit for code, unit in CODES.items() if code != "FE"}
        for name, rows, titles in [
            ("another word", [food("X000001", FE="n. a.")], None),
            ("negative", [food("X000001", FE=-0.1)], None),
            ("twice", [food("X000001"), food("X000001")], None),
            ("code", [food("X1")], None),
            ("no name", [food("X000001", name=" ")], None),
            ("unit", [], head(wrong_unit)),
            ("no column", [], head(no_part)),
        ]:
            with self.subTest(name):
                result = self.run_tool(rows, titles=titles)
                self.assertEqual(result.returncode, 1)
                self.assertTrue(result.stderr.startswith("FAILED: "), result.stderr)
                self.assertFalse(self.output.exists())

    def test_another_source(self):
        result = self.run_tool([food("X000001")], "--sha256", "0" * 64)
        self.assertIn("not the file", result.stderr)
        self.assertFalse(self.output.exists())


if __name__ == "__main__":
    unittest.main()
