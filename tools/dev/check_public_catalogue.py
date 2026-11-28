"""Validate Todorbit's public feature catalogue and README capability summary."""
import re

SUMMARY_ROW = re.compile(
    r"^\|\s*(\d+)\s*\|\s*[^|]+\|\s*(\d+)\s*\|\s*[^|]+\|\s*[^|]+\|$"
)
TOTAL_ROW = re.compile(
    r"^\|\s*\*\*Total\*\*\s*\|\s*\*\*(\d+)\s+areas\*\*\s*\|\s*\*\*(\d+)\*\*\s*\|"
)
SECTION_HEADING = re.compile(r"^##\s+(\d+)\.\s+(.+?)\s+\(`(\d+)`\)\s*$")
CAPABILITY_ROW = re.compile(r"^\|\s*\*\*F(\d+)\*\*\s*\|")


def validate_catalogue(content):
    """Return validation errors for docs/FEATURES.md structure, counts, and IDs."""
    errors = []
    lines = content.splitlines()

    summary_counts = {}
    total_match = None
    for line in lines:
        stripped = line.strip()
        row = SUMMARY_ROW.match(stripped)
        if row:
            area_num, count = int(row.group(1)), int(row.group(2))
            if area_num in summary_counts:
                errors.append(f"duplicate summary row for area {area_num}")
            summary_counts[area_num] = count
        total = TOTAL_ROW.match(stripped)
        if total:
            if total_match is not None:
                errors.append("multiple Total summary rows found")
            total_match = (int(total.group(1)), int(total.group(2)))

    if not summary_counts:
        errors.append("missing Summary by Feature Area rows")
    if total_match is None:
        errors.append("missing Total summary row")

    sections = []
    current = None
    seen_ids = []
    for lineno, line in enumerate(lines, 1):
        stripped = line.strip()
        heading = SECTION_HEADING.match(stripped)
        if heading:
            current = {
                "num": int(heading.group(1)),
                "title": heading.group(2),
                "declared": int(heading.group(3)),
                "rows": [],
                "line": lineno,
            }
            sections.append(current)
            continue
        if stripped.startswith("## ") and current is not None:
            current = None
        cap = CAPABILITY_ROW.match(stripped)
        if cap:
            fid = int(cap.group(1))
            seen_ids.append(fid)
            if current is None:
                errors.append(f"line {lineno}: F{fid:02d} appears outside a numbered area section")
            else:
                current["rows"].append(fid)
            cells = [c.strip() for c in stripped.strip("|").split("|")]
            if len(cells) != 7 or any(not cell for cell in cells):
                errors.append(f"line {lineno}: F{fid:02d} row must have 7 non-empty columns")

    if not sections:
        errors.append("missing numbered feature area headings (expected `## <n>. <Title> (`<count>`)`)")
    else:
        expected_nums = list(range(1, len(sections) + 1))
        actual_nums = [s["num"] for s in sections]
        if actual_nums != expected_nums:
            errors.append(f"feature area headings are not sequential 1..{len(sections)}: {actual_nums}")
        for sec in sections:
            if len(sec["rows"]) != sec["declared"]:
                errors.append(
                    f"area {sec['num']} declares {sec['declared']} capabilities but lists {len(sec['rows'])}"
                )
            if sec["num"] in summary_counts and summary_counts[sec["num"]] != len(sec["rows"]):
                errors.append(
                    f"area {sec['num']} summary count {summary_counts[sec['num']]} != listed {len(sec['rows'])}"
                )
        missing_summary = sorted(set(expected_nums) - set(summary_counts))
        if missing_summary:
            errors.append(f"missing summary rows for areas: {missing_summary}")

    if len(seen_ids) != len(set(seen_ids)):
        errors.append("duplicate capability IDs found")
    expected_ids = list(range(1, len(seen_ids) + 1))
    if seen_ids != expected_ids:
        errors.append("capability IDs must be sequential starting at F01")

    if total_match is not None:
        areas_total, caps_total = total_match
        if areas_total != len(sections):
            errors.append(f"Total row lists {areas_total} areas but found {len(sections)}")
        if caps_total != len(seen_ids):
            errors.append(f"Total row lists {caps_total} capabilities but found {len(seen_ids)}")

    if "## Engineering capability" not in content or "**F54" not in content:
        errors.append("missing separate F54 Engineering capability section")

    return errors


def validate_readme_catalogue(readme_content, catalogue_content):
    """Return errors if README.md capability/area counts drift from docs/FEATURES.md."""
    errors = validate_catalogue(catalogue_content)
    lines = catalogue_content.splitlines()
    rows = [m for m in (CAPABILITY_ROW.match(l.strip()) for l in lines) if m]
    areas = [m for m in (SECTION_HEADING.match(l.strip()) for l in lines) if m]
    expected_phrase = f"{len(rows)} end-user capabilities across {len(areas)} areas"
    if expected_phrase not in readme_content:
        errors.append(f"README.md missing '{expected_phrase}'")
    return errors
