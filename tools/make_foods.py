#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 Macromamba contributors
# SPDX-License-Identifier: GPL-3.0-or-later
"""Makes the app's food file from the data file of the Bundeslebensmittelschlüssel.

Not needed to build the app: the food file is in the repository. Needs only
Python itself. docs/FOOD_DATA.md says where the source comes from, how its
special values are read and what the food file looks like.

Usage: python3 -I tools/make_foods.py BLS_4_0_Daten_2025_DE.xlsx [OUTPUT]
Afterwards prints, for docs/FOOD_DATA.md, how many foods have which kind of
value. Stops without writing anything if the source is not as expected.
"""

import argparse
import collections
import hashlib
import math
import os
import pathlib
import re
import sys
import xml.etree.ElementTree as ET
import zipfile

ROOT = pathlib.Path(__file__).resolve().parent.parent
OUTPUT = ROOT / "assets/foods/basic-foods.tsv"

SOURCE_SHA256 = "524bbefe25b691f5cb3de7a9f3e27fa2967aebfeabf217d99414ba7806e78c60"
CREDIT = (
    "Max Rubner-Institut (2025): Bundeslebensmittelschlüssel (BLS), Version 4.0"
    " — Deutsche Nährstoffdatenbank. Karlsruhe."
    " DOI: 10.25826/Data20251217-134202-0"
)
# Put together, so that the licence check does not take it for this file's own.
SPDX = "# SPDX-"
HEAD = f"""\
{SPDX}FileCopyrightText: 2025 Max Rubner-Institut
{SPDX}FileCopyrightText: 2026 Macromamba contributors
{SPDX}License-Identifier: CC-BY-4.0
# Changed by us: columns left out, unknown values and traces marked.
# Made by tools/make_foods.py; never edit it by hand. Per 100 g of the edible
# part; "-" is unknown, "tr" traces, ">=" at least. See docs/FOOD_DATA.md.
"""

NAMES = {"de": "Lebensmittelbezeichnung", "en": "Food name"}
TRACES = {"TR", "<LOD", "<LOQ", "<LOD or <LOQ"}
CALCULATED = "Formelberechnung"

SUGARS = ["MNSAC", "GLUS", "FRUS", "GALS", "DISAC", "SUCS", "MALS", "LACS"]
# Totals that the source works out from these parts, counting an unknown part
# and traces as 0.
PARTS = {
    "NACL": ["NA"],
    "SUGAR": SUGARS,
    "FASAT": [f"F{n}:0" for n in (4, 6, 8, 10, 12, 14, 15, 16, 17, 18, 20, 22, 24)],
    "VITA": ["RETOL", "CARTB", "CAROTPAXB"],
    "VITD": ["CHOCAL", "ERGCAL"],
    "VITK": ["VITK1", "VITK2"],
    "FOL": ["FOLFD", "FOLAC"],
    "NIAEQ": ["NIA", "TRP"],
}
# An unknown one of these makes the total "at least".
GAPS = {"CHO": ["STARCH"], "ENERCC": ["STARCH", "FAT"]}
CARBOHYDRATES = ["SUGAR", *SUGARS, "STARCH", "OLSAC", "POLYL"]

UNKNOWN = "-"
IN_TRACES = "tr"


class Problem(Exception):
    pass


def sheet_rows(path):
    """Yields the rows of the only sheet, each as {column letters: value}.

    A value is a str or a float; empty cells are left out.
    """
    main = "{http://schemas.openxmlformats.org/spreadsheetml/2006/main}"
    with zipfile.ZipFile(path) as book:
        sheets = [n for n in book.namelist() if n.startswith("xl/worksheets/sheet")]
        if len(sheets) != 1:
            raise Problem(f"{len(sheets)} sheets instead of one")
        shared = []
        with book.open("xl/sharedStrings.xml") as file:
            for _, item in ET.iterparse(file):
                if item.tag == f"{main}si":
                    # The text itself, or its differently formatted pieces.
                    texts = item.findall(f"{main}t") + item.findall(f"{main}r/{main}t")
                    shared.append("".join(t.text or "" for t in texts))
                    item.clear()
        with book.open(sheets[0]) as file:
            for _, row in ET.iterparse(file):
                if row.tag != f"{main}row":
                    continue
                values = {}
                for cell in row.findall(f"{main}c"):
                    kind = cell.get("t", "n")
                    text = cell.findtext(f"{main}v")
                    if text is None and kind != "inlineStr":
                        continue
                    if cell.find(f"{main}f") is not None or kind not in ("s", "n"):
                        raise Problem(f"cell {cell.get('r')} has an unexpected type")
                    value = shared[int(text)] if kind == "s" else float(text)
                    if value != "":
                        values[re.match("[A-Z]+", cell.get("r")).group()] = value
                yield values
                row.clear()


def listed(path):
    """The lines of one of our lists, each cut at its first space."""
    lines = path.read_text(encoding="utf-8").splitlines()
    pairs = [line.split(maxsplit=1) for line in lines if line and line[0] != "#"]
    if any(len(pair) != 2 for pair in pairs):
        raise Problem(f"{path.name}: a line without a second part")
    if len({key for key, _ in pairs}) != len(pairs):
        raise Problem(f"{path.name}: something is listed twice")
    return dict(pairs)


def find_columns(head):
    """The name columns, and per nutrient its unit, value and origin column."""
    letters = {title: letter for letter, title in head.items()}
    if len(letters) != len(head):
        raise Problem("two columns have the same title")
    names = {}
    for language, title in [("code", "BLS Code"), *NAMES.items()]:
        if title not in letters:
            raise Problem(f"no column {title!r}")
        names[language] = letters[title]
    nutrients = {}
    for title, letter in letters.items():
        found = re.fullmatch(r"(\S+) .*\[(\S+)/100g\]", title)
        if found:
            code, unit = found.groups()
            origin = letters.get(f"{code} Datenherkunft")
            if code in nutrients or origin is None:
                raise Problem(f"unexpected columns for {code}")
            nutrients[code] = (unit.replace("µ", "u"), letter, origin)
    return names, nutrients


def read_value(value):
    """A float, UNKNOWN or IN_TRACES."""
    if value is None or value == "-":
        return UNKNOWN
    if value in TRACES:
        return IN_TRACES
    if isinstance(value, float) and math.isfinite(value) and value >= 0:
        return value
    raise Problem(f"unknown kind of value: {value!r}")


def written(value):
    """As in the file. Excel keeps 15 digits; what is beyond is binary noise."""
    if isinstance(value, str):
        return value
    text = f"{value:.15g}"
    if "e" in text:
        text = f"{value:.{15 - math.floor(math.log10(value)) - 1}f}"
    return re.sub(r"\.?0+$", "", text) if "." in text else text


def app_value(code, values, is_calculated):
    """The value of one nutrient by the rules of docs/FOOD_DATA.md."""
    value = values[code]
    if value == 0 and is_calculated and code in PARTS:
        parts = [values[part] for part in PARTS[code]]
        if UNKNOWN in parts:
            return UNKNOWN
        if IN_TRACES in parts:
            return IN_TRACES
    if code in GAPS and value not in (UNKNOWN, IN_TRACES):
        if any(values[part] == UNKNOWN for part in GAPS[code]):
            return ">=" + written(value)
    if code == "CHO" and value == 0:
        if any(values[part] == IN_TRACES for part in CARBOHYDRATES):
            return IN_TRACES
    return value


def convert(path, nutrients, left_out):
    """Returns the text of the food file, and a Counter per nutrient."""
    rows = sheet_rows(path)
    names, columns = find_columns(next(rows))
    for code, unit in nutrients.items():
        if code not in columns:
            raise Problem(f"the source has no nutrient {code}")
        if columns[code][0] != unit:
            raise Problem(f"{code} is in {columns[code][0]}, not in {unit}")
    needed = set(nutrients)
    for lists in (PARTS, GAPS, {"CHO": CARBOHYDRATES}):
        for code, parts in lists.items():
            needed.update(parts if code in nutrients else [])

    counts = {code: collections.Counter() for code in nutrients}
    foods = {}
    left = set()
    for row in rows:
        if not row:
            continue
        code = row.get(names["code"])
        if not isinstance(code, str) or not re.fullmatch("[A-Z0-9]{7}", code):
            raise Problem(f"not a food code: {code!r}")
        if code in foods or code in left:
            raise Problem(f"{code} is there twice")
        if code in left_out:
            left.add(code)
            continue
        try:
            values = {n: read_value(row.get(columns[n][1])) for n in needed}
        except Problem as problem:
            raise Problem(f"{code}: {problem}") from None
        fields = [code]
        for language in NAMES:
            name = row.get(names[language])
            if not isinstance(name, str) or not name.strip():
                raise Problem(f"{code} has no name in {language}")
            fields.append(" ".join(name.split()))
        for nutrient in nutrients:
            is_calculated = row.get(columns[nutrient][2]) == CALCULATED
            text = written(app_value(nutrient, values, is_calculated))
            fields.append(text)
            kind = {UNKNOWN: "unknown", IN_TRACES: "traces"}.get(text)
            counts[nutrient][kind or ("least" if text[0] == ">" else "number")] += 1
            if values[nutrient] == UNKNOWN:
                counts[nutrient]["unknown in the source"] += 1
        foods[code] = fields
    if set(left_out) - left:
        raise Problem(f"to be left out, but not there: {set(left_out) - left}")

    head = ["code"] + [f"name:{language}" for language in NAMES]
    head += [f"{code}[{unit}]" for code, unit in nutrients.items()]
    lines = [["macromamba-foods", "1", CREDIT], head]
    lines += [foods[code] for code in sorted(foods)]
    return HEAD + "".join("\t".join(line) + "\n" for line in lines), counts


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("source", type=pathlib.Path)
    parser.add_argument("output", type=pathlib.Path, nargs="?", default=OUTPUT)
    # For the tests, which have a made-up source.
    parser.add_argument("--sha256", default=SOURCE_SHA256, help=argparse.SUPPRESS)
    parser.add_argument(
        "--lists", type=pathlib.Path, default=ROOT / "tools/foods",
        help=argparse.SUPPRESS,
    )
    options = parser.parse_args()

    found = hashlib.sha256(options.source.read_bytes()).hexdigest()
    if found != options.sha256:
        raise Problem(
            f"this is not the file that docs/FOOD_DATA.md describes (SHA-256 {found})."
            " A new version is read and described there first"
        )
    left_out = listed(options.lists / "left-out.txt")
    text, counts = convert(
        options.source, listed(options.lists / "nutrients.txt"), left_out
    )
    unfinished = options.output.with_name(options.output.name + ".tmp")
    unfinished.write_text(text, encoding="utf-8", newline="\n")
    os.replace(unfinished, options.output)

    foods = sum(1 for line in text.splitlines() if line[0] != "#") - 2
    print(f"{foods} foods written, {len(left_out)} left out")
    for code, reason in left_out.items():
        print(f"left out: {code} {reason}")
    kinds = ["unknown in the source", "unknown", "traces", "least"]
    print("| Nutrient | Unknown in the source | Unknown | Traces | At least |")
    print("|---|---|---|---|---|")
    for code, count in counts.items():
        print(f"| {code} | " + " | ".join(str(count[kind]) for kind in kinds) + " |")


if __name__ == "__main__":
    try:
        main()
    except (Problem, OSError, zipfile.BadZipFile) as error:
        sys.exit(f"FAILED: {error}")
