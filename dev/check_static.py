#!/usr/bin/env python3
"""Checks dashboard.json without a cluster. Usage: check_static.py [file]"""
import json
import sys

DATASOURCE = "${datasource}"
BUILTIN = "-- Grafana --"


def datasource_errors(node, path="$"):
    """Yields every datasource reference that is not the dashboard variable."""
    if isinstance(node, dict):
        for key, value in node.items():
            if key == "datasource":
                uid = value.get("uid") if isinstance(value, dict) else value
                if uid not in (DATASOURCE, BUILTIN):
                    yield f"{path}.datasource is {uid!r}, expected {DATASOURCE!r}"
            yield from datasource_errors(value, f"{path}.{key}")
    elif isinstance(node, list):
        for index, value in enumerate(node):
            yield from datasource_errors(value, f"{path}[{index}]")


def check(dashboard):
    if dashboard.get("uid") != "resource-efficiency":
        yield f"uid is {dashboard.get('uid')!r}"
    if dashboard.get("id") is not None:
        yield "id must be null"
    if "version" in dashboard:
        yield "top-level version must be removed"
    if [i.get("name") for i in dashboard.get("__inputs", [])] != ["datasource"]:
        yield "__inputs must contain only 'datasource'"
    panels = dashboard.get("panels", [])
    if not panels:
        yield "no panels"
    ids = [p.get("id") for p in panels]
    for panel_id in sorted({i for i in ids if ids.count(i) > 1}, key=str):
        yield f"panel id {panel_id} is used more than once"
    for panel in panels:
        for name, holder in [("panel", panel)] + [("target", t) for t in panel.get("targets", [])]:
            if panel.get("type") != "row" and not holder.get("datasource"):
                yield f"panel {panel.get('id')}: {name} has no datasource"
    yield from datasource_errors(dashboard)


def main():
    path = sys.argv[1] if len(sys.argv) > 1 else "dashboard.json"
    try:
        with open(path, encoding="utf-8") as file:
            errors = list(check(json.load(file)))
    except ValueError as error:
        errors = [f"invalid JSON: {error}"]
    for error in errors:
        print(f"FAIL {error}")
    print(f"Static checks: {len(errors)} errors in {path}")
    return bool(errors)


if __name__ == "__main__":
    sys.exit(main())
