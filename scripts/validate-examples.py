#!/usr/bin/env python3
"""Validate every skills/**/config.example.yml against the sibling config.schema.json."""
import glob
import json
import os
import sys

import yaml
from jsonschema import Draft7Validator

ok = True
found = False
for ex in glob.glob("skills/**/config.example.yml", recursive=True):
    found = True
    schema_path = os.path.join(os.path.dirname(ex), "config.schema.json")
    if not os.path.exists(schema_path):
        print(f"no schema next to {ex}")
        continue
    data = yaml.safe_load(open(ex))
    schema = json.load(open(schema_path))
    errors = sorted(Draft7Validator(schema).iter_errors(data), key=str)
    if errors:
        ok = False
        for e in errors:
            print(f"{ex}: {e.message} @ {list(e.path)}")
    else:
        print(f"OK {ex}")

if not found:
    print("no config.example.yml found")
sys.exit(0 if ok else 1)
