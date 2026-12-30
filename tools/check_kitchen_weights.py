#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 Macromamba contributors
# SPDX-License-Identifier: GPL-3.0-or-later
"""Compares assets/foods/kitchen-weights.tsv with FoodData Central (USDA).

For every weight that names a food of the source: is there a food with this id
and name, and does it have this portion with this weight? Run by hand after a
change to the list, because the source is not in the repository:

    python3 -I tools/check_kitchen_weights.py <folder> [<folder> ...]

Each folder is an unpacked CSV download and holds food.csv, food_portion.csv
and measure_unit.csv. Which downloads: docs/FOOD_DATA.md, "Kitchen weights".
That the grams follow from the portion is checked by
test/data/kitchen_weights_test.dart, which needs no download.
"""

import csv
import sys
from decimal import Decimal
from pathlib import Path

LIST = Path(__file__).resolve().parent.parent / "assets/foods/kitchen-weights.tsv"
NO_UNIT = "9999"  # the source's "undetermined"
# Some names end with this remark, which says nothing about the food.
REMARK = " (Includes foods for USDA's Food Distribution Program)"


def read(folder, name):
    with open(folder / name, encoding="utf-8", newline="") as file:
        yield from csv.DictReader(file)


def portion_text(row, units):
    """The portion in words: amount, unit, description and modifier."""
    amount = row["amount"].removesuffix(".0")
    unit = row["measure_unit_id"]
    parts = [
        # Survey foods have the amount in the description already.
        amount,
        "" if unit == NO_UNIT else units[unit],
        row["portion_description"],
        row["modifier"],
    ]
    return " ".join(part for part in parts if part)


def main(folders):
    if not folders:
        sys.exit(__doc__)
    names, portions = {}, set()
    for folder in map(Path, folders):
        units = {row["id"]: row["name"] for row in read(folder, "measure_unit.csv")}
        for row in read(folder, "food.csv"):
            names[row["fdc_id"]] = row["description"].removesuffix(REMARK)
        for row in read(folder, "food_portion.csv"):
            if not row["fdc_id"]:
                continue  # the Foundation file has some rows without a food
            grams = Decimal(row["gram_weight"])
            for text in (portion_text(row, units), row["portion_description"]):
                portions.add((row["fdc_id"], text, grams))

    checked, wrong = 0, 0
    lines = LIST.read_text(encoding="utf-8").splitlines()
    rows = [line.split("\t") for line in lines if not line.startswith("#")][2:]
    for code, unit, _, origin, food, portion, grams, *_ in rows:
        if origin == "own":
            continue
        checked += 1
        fdc_id = origin.removeprefix("fdc:")
        if names.get(fdc_id) != food:
            wrong += 1
            print(f"{code} {unit}: {fdc_id} is {names.get(fdc_id)!r}, not {food!r}")
        elif (fdc_id, portion, Decimal(grams)) not in portions:
            wrong += 1
            print(f"{code} {unit}: {fdc_id} has no portion {portion!r} of {grams} g")
    print(f"{checked} weights compared with the source, {wrong} wrong")
    return 1 if wrong or not checked else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
