#!/usr/bin/env bash
# lint-skills.sh [skill-id]
# Structural test for skillet skills, declared in each skill.json's `tests`
# list. Validates SKILL.md + skill.json and runs `brigade skills lint`.
# With no argument it checks every skill; exits non-zero if any fail.
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SKILLS_DIR="$ROOT/skillet/skills"
FAIL=0

# Boundary markers found by the 2026-07-25 audit. Keep these declarations near
# the lint configuration so new read-only surfaces are added in one place.
READ_ONLY_SKILLS=(
  repo-audit
  bug-hunt
  security-sweep
  mcp-server-review
  feature-ideas
  latent-premises
  retry-safety
  research-brief
)
AUDIT_ONLY_SECTIONS=(
  seo-metadata:AUDIT
)
FIX_APPLICATION_PATTERN='(?i)\b(?:apply|implement|execute|perform|make|edit|modify|change|patch|correct|remediate|repair|resolve|write)\b.{0,80}\b(?:fix|fixes|remediation|remediations|recommendation|recommendations|patch|patches|change|changes|edit|edits|file|files|finding|findings)\b'

# Skills that fetch or ingest external content must declare the shared
# Untrusted content section. Keep the roster next to the other boundary lists;
# the contract text lives in docs/untrusted-content.md.
EXTERNAL_CONTENT_SKILLS=(
  orca
  mcp-server-review
  pr-security-review
  supply-chain-harden
  fleet-conductor
  grill
  publish-scrub
  publish-readiness
  research-brief
  security-sweep
  brigade-handoffs
  reel-check
  dependency-audit
  merge-ready
  issue-triage
  lineage
  diagnose-session
  mistake-proof
  work-handover
  verify-skill-builder
  create-formal-verification-skill
  maintain-formal-verification-skill
  statechart
)

check_skill() {
  local dir="$1" id
  id="$(basename "$dir")"
  local md="$dir/SKILL.md" sj="$dir/skill.json"

  if [ ! -f "$md" ]; then
    echo "[fail] $id: SKILL.md missing"; return 1
  fi
  if [ "$(head -1 "$md")" != "---" ]; then
    echo "[fail] $id: SKILL.md does not start with YAML frontmatter"; return 1
  fi
  local frontmatter_result frontmatter_version frontmatter_description
  if ! frontmatter_result="$(python3 - "$md" "$id" 2>&1 <<'PY'
import json
import re
import sys

path, skill_id = sys.argv[1:]


def fail(msg):
    print(f"{path}: {msg}", file=sys.stderr)
    raise SystemExit(1)


_PLAIN_NULL = {"", "~", "null", "Null", "NULL"}
_PLAIN_BOOL = {"true", "True", "TRUE", "false", "False", "FALSE"}
_INT_RE = re.compile(r"^[+-]?(?:0|[1-9][0-9_]*|0o[0-7_]+|0x[0-9A-Fa-f_]+)$")
_FLOAT_RE = re.compile(
    r"^[+-]?(?:\.[0-9_]+|[0-9][0-9_]*(?:\.[0-9_]*)?)"
    r"(?:[eE][+-]?[0-9]+)?$"
)
_SPECIAL_FLOATS = {
    ".inf", ".Inf", ".INF", "+.inf", "+.Inf", "+.INF",
    "-.inf", "-.Inf", "-.INF", ".nan", ".NaN", ".NAN",
}
_KEY_RE = re.compile(r"^([A-Za-z_][A-Za-z0-9_-]*):[ \t]*(.*)$")


def resolve_plain(text):
    if text in _PLAIN_NULL:
        return None
    if text in _PLAIN_BOOL:
        return text in ("true", "True", "TRUE")
    if _INT_RE.match(text):
        return 0
    if _FLOAT_RE.match(text) or text in _SPECIAL_FLOATS:
        return 0.0
    return text


def parse_double_quoted(raw, lineno):
    out = []
    i = 1
    n = len(raw)
    while i < n:
        ch = raw[i]
        if ch == "\\":
            if i + 1 >= n:
                fail(f"frontmatter line {lineno}: dangling escape in double-quoted scalar")
            esc = raw[i + 1]
            mapping = {
                "0": "\0", "a": "\a", "b": "\b", "t": "\t", "n": "\n",
                "v": "\v", "f": "\f", "r": "\r", "e": "\x1b", " ": " ",
                '"': '"', "/": "/", "\\": "\\", "N": "\u0085",
                "_": "\u00a0", "L": "\u2028", "P": "\u2029",
            }
            if esc in mapping:
                out.append(mapping[esc])
                i += 2
                continue
            if esc in {"x", "u", "U"}:
                width = {"x": 2, "u": 4, "U": 8}[esc]
                if i + width + 1 >= n:
                    fail(f"frontmatter line {lineno}: bad \\{esc} escape in double-quoted scalar")
                hexpart = raw[i + 2:i + 2 + width]
                if not re.fullmatch(rf"[0-9A-Fa-f]{{{width}}}", hexpart):
                    fail(f"frontmatter line {lineno}: bad \\{esc} escape in double-quoted scalar")
                out.append(chr(int(hexpart, 16)))
                i += 2 + width
                continue
            fail(f"frontmatter line {lineno}: unknown escape \\{esc} in double-quoted scalar")
        if ch == '"':
            return "".join(out), i + 1
        out.append(ch)
        i += 1
    fail(f"frontmatter line {lineno}: double-quoted scalar is not terminated")


def parse_single_quoted(raw, lineno):
    out = []
    i = 1
    n = len(raw)
    while i < n:
        ch = raw[i]
        if ch == "'":
            if i + 1 < n and raw[i + 1] == "'":
                out.append("'")
                i += 2
                continue
            return "".join(out), i + 1
        out.append(ch)
        i += 1
    fail(f"frontmatter line {lineno}: single-quoted scalar is not terminated")


def parse_block_scalar(indicator, fm, idx, lineno, key_indent):
    mode = indicator[0]
    chomp = "clip"
    explicit_indent = None
    saw_chomp = False
    saw_indent = False
    rest = indicator[1:]
    j = 0
    while j < len(rest):
        c = rest[j]
        if c == "-":
            if saw_chomp:
                fail(f"frontmatter line {lineno}: duplicate block chomp indicator")
            chomp = "strip"; j += 1
            saw_chomp = True
        elif c == "+":
            if saw_chomp:
                fail(f"frontmatter line {lineno}: duplicate block chomp indicator")
            chomp = "keep"; j += 1
            saw_chomp = True
        elif c.isdigit():
            if c == "0" or saw_indent:
                fail(f"frontmatter line {lineno}: invalid block indentation indicator")
            explicit_indent = int(c); j += 1
            saw_indent = True
        elif c in " \t":
            j += 1
        elif c == "#":
            break
        else:
            fail(f"frontmatter line {lineno}: bad block scalar indicator {indicator!r}")
    tail = rest[j:].strip()
    if tail and not tail.startswith("#"):
        fail(f"frontmatter line {lineno}: trailing content after block scalar indicator")
    block_lines = []
    k = idx + 1
    while k < len(fm):
        ln = fm[k]
        if ln.strip() == "":
            block_lines.append(ln); k += 1; continue
        indent = len(ln) - len(ln.lstrip(" "))
        if indent <= key_indent:
            break
        block_lines.append(ln); k += 1
    if not block_lines or all(b.strip() == "" for b in block_lines):
        fail(f"frontmatter line {lineno}: block scalar has no content")
    first_nonblank = next(b for b in block_lines if b.strip() != "")
    content_indent = explicit_indent if explicit_indent else (
        len(first_nonblank) - len(first_nonblank.lstrip(" ")))
    if content_indent <= key_indent:
        fail(f"frontmatter line {lineno}: block scalar indent not deeper than key")
    stripped = []
    for b in block_lines:
        if b.strip() == "":
            stripped.append("")
        else:
            if len(b) < content_indent:
                fail(f"frontmatter line {lineno}: block scalar line under-indented")
            stripped.append(b[content_indent:])
    if mode == "|":
        joined = "\n".join(stripped)
    else:
        out = []
        pending = []
        for s in stripped:
            if s == "":
                if pending:
                    out.append(" ".join(pending)); pending = []
                out.append("")
            else:
                pending.append(s)
        if pending:
            out.append(" ".join(pending))
        joined = "\n".join(out)
        joined = re.sub(r"\n{2,}", lambda m: "\n" * (len(m.group(0)) - 1), joined)
    if chomp == "strip":
        joined = joined.rstrip("\n")
    elif chomp == "clip":
        joined = joined.rstrip("\n") + "\n"
    return joined, k - idx


def parse_value(rest, fm, idx, lineno, key_indent):
    if rest == "" or rest.startswith("#"):
        return None, 1
    if rest[0] == '"':
        value, endpos = parse_double_quoted(rest, lineno)
        tail = rest[endpos:].strip()
        if tail and not tail.startswith("#"):
            fail(f"frontmatter line {lineno}: trailing content after double-quoted scalar")
        return value, 1
    if rest[0] == "'":
        value, endpos = parse_single_quoted(rest, lineno)
        tail = rest[endpos:].strip()
        if tail and not tail.startswith("#"):
            fail(f"frontmatter line {lineno}: trailing content after single-quoted scalar")
        return value, 1
    if rest[0] in "|>":
        return parse_block_scalar(rest, fm, idx, lineno, key_indent)
    if rest[0] in "[{":
        fail(f"frontmatter line {lineno}: flow {rest[0]} collections are not supported")
    plain = rest
    cmatch = re.search(r"[ \t]#", plain)
    if cmatch:
        plain = plain[:cmatch.start()]
    plain = plain.rstrip()
    if plain == "":
        return None, 1
    if re.search(r":[ \t]", plain) or plain.endswith(":"):
        fail(f"frontmatter line {lineno}: plain scalar contains a mapping indicator (: )")
    for opener, closer in (("[", "]"), ("{", "}")):
        if plain.count(opener) != plain.count(closer):
            fail(f"frontmatter line {lineno}: unmatched {opener}{closer} in plain scalar")
    return resolve_plain(plain), 1


raw = open(path, encoding="utf-8").read()
lines = raw.split("\n")
if lines and lines[-1] == "":
    lines = lines[:-1]
if not lines or lines[0] != "---":
    fail("SKILL.md does not open with frontmatter")
end = None
for i in range(1, len(lines)):
    if lines[i] == "---":
        end = i; break
if end is None:
    fail("frontmatter is not terminated")
fm = lines[1:end]
metadata = {}
i = 0
while i < len(fm):
    line = fm[i]
    lineno = i + 2
    stripped = line.strip()
    if not stripped or stripped.startswith("#"):
        i += 1; continue
    indent = len(line) - len(line.lstrip(" "))
    if indent != 0:
        fail(f"frontmatter line {lineno}: unexpected indentation")
    m = _KEY_RE.match(line)
    if not m:
        fail(f"frontmatter line {lineno} is not a key:value mapping")
    key = m.group(1); rest = m.group(2)
    if key in metadata:
        fail(f"frontmatter duplicate key {key!r}")
    if key == "metadata" and (not rest or rest.startswith("#")):
        # Optional metadata is one mapping of scalar values. Keep all other
        # frontmatter fields on the existing strict scalar parser.
        value = {}
        i += 1
        while i < len(fm):
            child = fm[i]
            if not child.strip() or child.lstrip().startswith("#"):
                i += 1
                continue
            if not child.startswith((" ", "\t")):
                break
            child_indent = len(child) - len(child.lstrip(" "))
            match = _KEY_RE.match(child[2:]) if child_indent == 2 else None
            if not match:
                fail(f"frontmatter line {i + 2}: metadata requires two-space scalar entries")
            child_key, child_rest = match.groups()
            if child_key in value:
                fail(f"frontmatter duplicate metadata key {child_key!r}")
            child_value, consumed = parse_value(child_rest, fm, i, i + 2, 2)
            if not isinstance(child_value, str):
                fail(f"frontmatter metadata {child_key!r} must be a string")
            value[child_key] = child_value
            i += consumed
        metadata[key] = value
    else:
        value, consumed = parse_value(rest, fm, i, lineno, indent)
        if key == "metadata":
            fail("frontmatter metadata must be a mapping")
        metadata[key] = value
        i += consumed

if not isinstance(metadata, dict):
    fail("frontmatter must be a YAML mapping")
if "version" in metadata:
    fail("top-level frontmatter 'version' is not allowed; use metadata.version")
for key in ("name", "description", "license"):
    if key not in metadata:
        fail(f"frontmatter missing {key!r}")
    if not isinstance(metadata[key], str):
        fail(f"frontmatter {key!r} must be a string")
name = metadata["name"]
if name != skill_id:
    fail(f"frontmatter name {name!r} != dir name")
if not re.fullmatch(r"[a-z0-9]+(?:-[a-z0-9]+)*", name) or len(name) > 64:
    fail("frontmatter name must be a 1-64 character lowercase identifier")
if not 1 <= len(metadata["description"]) <= 1024:
    fail("frontmatter description must be 1-1024 characters")
if metadata["license"] != "MIT":
    fail("frontmatter license must declare repository license MIT")
skill_metadata = metadata.get("metadata")
if not isinstance(skill_metadata, dict) or "version" not in skill_metadata:
    fail("frontmatter missing 'metadata.version'")
skill_version = skill_metadata["version"]
if not re.fullmatch(r"(?:0|[1-9]\d*)\.(?:0|[1-9]\d*)\.(?:0|[1-9]\d*)", skill_version):
    fail("frontmatter metadata.version must use x.y.z semver")
print(skill_version)
print(json.dumps(metadata["description"]))
PY
)"; then
    echo "[fail] $frontmatter_result"; return 1
  fi
  frontmatter_version="${frontmatter_result%%$'\n'*}"
  frontmatter_description="${frontmatter_result#*$'\n'}"
  if [ ! -f "$sj" ]; then
    echo "[fail] $id: skill.json missing"; return 1
  fi
  if ! python3 - "$sj" "$dir" "$id" "$frontmatter_version" <<'PY'
import json, os, sys
import re
sj, d, sid, frontmatter_version = sys.argv[1:]
m = json.load(open(sj))
assert m.get("id") == sid, f"skill.json id {m.get('id')!r} != {sid!r}"
clp = m.get("changelog_path")
if clp:
    assert os.path.isfile(os.path.join(d, clp)), f"changelog_path {clp!r} does not resolve"
else:
    assert os.path.isfile(os.path.join(d, "CHANGELOG.md")), "no CHANGELOG.md in skill dir"
tests = m.get("tests")
assert isinstance(tests, list) and tests, "tests list missing or empty"
version = m.get("version")
assert isinstance(version, str) and re.fullmatch(
    r"(?:0|[1-9]\d*)\.(?:0|[1-9]\d*)\.(?:0|[1-9]\d*)", version
), "version missing or invalid"
assert version == frontmatter_version, (
    f"skill.json version {version!r} != SKILL.md version {frontmatter_version!r}"
)
tl = m.get("trust_level")
assert tl in ("unreviewed", "workspace", "team", "public"), f"trust_level missing or invalid: {tl!r}"
PY
  then
    echo "[fail] $id: skill.json invalid"; return 1
  fi
  if command -v brigade >/dev/null 2>&1; then
    if ! brigade skills lint "$dir" >/dev/null 2>&1; then
      echo "[fail] $id: brigade skills lint failed"; return 1
    fi
  fi
  # Script-test contract: a skill that ships executable helper scripts under
  # scripts/ must prove them with deterministic unit tests (executable
  # tests/test-* files, plain shell, no model in the loop). The linter runs
  # them from the skill directory, so CI executes them on every push.
  local script_count=0
  if [ -d "$dir/scripts" ]; then
    script_count="$(find "$dir/scripts" -maxdepth 1 -type f -perm -u+x | wc -l | tr -d ' ')"
  fi
  if [ "$script_count" -gt 0 ]; then
    if [ ! -d "$dir/tests" ]; then
      echo "[fail] $id: scripts/ ships executable scripts but tests/ is missing"
      return 1
    fi
    local test_files=() test_file test_output
    while IFS= read -r test_file; do
      test_files+=("$test_file")
    done < <(find "$dir/tests" -maxdepth 1 -type f -name 'test-*' -perm -u+x | sort)
    if [ "${#test_files[@]}" -eq 0 ]; then
      echo "[fail] $id: tests/ has no executable test-* unit tests for its scripts"
      return 1
    fi
    for test_file in "${test_files[@]}"; do
      if ! test_output="$(cd "$dir" && bash "$test_file" 2>&1)"; then
        echo "[fail] $id: unit test ${test_file##*/} failed"
        printf '%s\n' "$test_output" | sed 's/^/    /'
        return 1
      fi
    done
  fi
  if [ "$id" = "t3-code" ]; then
    grep -Fq "references/multi-machine.md" "$md" || {
      echo "[fail] t3-code: multi-machine reference is not routed"; return 1
    }
    [ -f "$dir/references/multi-machine.md" ] || {
      echo "[fail] t3-code: multi-machine reference missing"; return 1
    }
    grep -Fq "Local-only SSH forward" "$dir/references/multi-machine.md" || {
      echo "[fail] t3-code: SSH tunnel fallback missing"; return 1
    }
    grep -Fq "Save and pair each environment" "$dir/references/multi-machine.md" || {
      echo "[fail] t3-code: saved environment workflow missing"; return 1
    }
    grep -Fq "Persist the SSH tunnel" "$dir/references/multi-machine.md" || {
      echo "[fail] t3-code: persistent SSH tunnel workflow missing"; return 1
    }
    grep -Fq "Remote loopback service" "$dir/references/multi-machine.md" || {
      echo "[fail] t3-code: remote loopback service missing"; return 1
    }
    grep -Fq "loginctl enable-linger" "$dir/references/multi-machine.md" || {
      echo "[fail] t3-code: logout persistence action missing"; return 1
    }
    grep -Fq "references/windows-remote.md" "$md" || {
      echo "[fail] t3-code: Windows reference is not routed"; return 1
    }
    [ -f "$dir/references/windows-remote.md" ] || {
      echo "[fail] t3-code: Windows reference missing"; return 1
    }
    grep -Fq "# Windows Remote Host" "$dir/references/windows-remote.md" || {
      echo "[fail] t3-code: Windows remote-host workflow missing"; return 1
    }
    grep -Fq "New-ScheduledTask" "$dir/references/windows-remote.md" || {
      echo "[fail] t3-code: Windows Scheduled Task example missing"; return 1
    }
    grep -Fq '$env:COMPUTERNAME' "$dir/references/windows-remote.md" || {
      echo "[fail] t3-code: Windows task principal guidance missing"; return 1
    }
    grep -Fq "Get-NetTCPConnection" "$dir/references/windows-remote.md" || {
      echo "[fail] t3-code: Windows listener verification missing"; return 1
    }
    grep -Fq "Do not stop every Node.js process" "$dir/references/windows-remote.md" || {
      echo "[fail] t3-code: Windows child-process safety guidance missing"; return 1
    }
    grep -Fq "AddSeconds(60)" "$dir/references/windows-remote.md" || {
      echo "[fail] t3-code: Windows Tailscale startup wait missing"; return 1
    }
    grep -Fq "Export-ScheduledTask" "$dir/references/windows-remote.md" || {
      echo "[fail] t3-code: existing Windows task backup missing"; return 1
    }
    grep -Fq "curl --connect-timeout" "$dir/references/windows-remote.md" || {
      echo "[fail] t3-code: controller-side direct TCP probe missing"; return 1
    }
    grep -Fq "BatchMode=yes" "$dir/references/windows-remote.md" || {
      echo "[fail] t3-code: Windows SSH fallback preflight missing"; return 1
    }
    if grep -Fq "curl --connect-timeout 5 --verbose" "$dir/references/windows-remote.md"; then
      echo "[fail] t3-code: Windows probe may print sensitive response content"; return 1
    fi
    grep -Fq "ssh-keygen -lf" "$dir/references/windows-remote.md" || {
      echo "[fail] t3-code: Windows SSH fingerprint verification missing"; return 1
    }
    grep -Fq "ssh-keyscan -t ed25519" "$dir/references/windows-remote.md" || {
      echo "[fail] t3-code: Windows SSH key-type comparison is ambiguous"; return 1
    }
    grep -Fq "yyyyMMdd-HHmmss" "$dir/references/windows-remote.md" || {
      echo "[fail] t3-code: Windows task backup is not timestamped"; return 1
    }
    grep -Fq "windows-user@windows-host" "$dir/references/windows-remote.md" || {
      echo "[fail] t3-code: Windows tunnel target is ambiguous"; return 1
    }
    grep -Fq "https://t3.codes/download" "$dir/references/updates-and-launchers.md" || {
      echo "[fail] t3-code: official installer page missing"; return 1
    }
    grep -Fq "https://github.com/pingdotgg/t3code/releases" "$dir/references/updates-and-launchers.md" || {
      echo "[fail] t3-code: official release source missing"; return 1
    }
    grep -Fq "npx t3@latest" "$dir/references/updates-and-launchers.md" || {
      echo "[fail] t3-code: stable npm channel missing"; return 1
    }
    grep -Fq "npx t3@nightly" "$dir/references/updates-and-launchers.md" || {
      echo "[fail] t3-code: nightly npm channel missing"; return 1
    }
    grep -Fq "npm view t3 dist-tags --json" "$dir/references/updates-and-launchers.md" || {
      echo "[fail] t3-code: runtime channel discovery missing"; return 1
    }
    grep -Fq "select(.prerelease)" "$dir/references/updates-and-launchers.md" || {
      echo "[fail] t3-code: latest GitHub nightly discovery missing"; return 1
    }
    grep -Fq "npx --yes t3@latest serve" "$dir/references/updates-and-launchers.md" || {
      echo "[fail] t3-code: stable headless command missing"; return 1
    }
    grep -Fq "npx --yes t3@nightly serve" "$dir/references/updates-and-launchers.md" || {
      echo "[fail] t3-code: nightly headless command missing"; return 1
    }
    grep -Fq "winget install T3Tools.T3Code" "$dir/references/windows-remote.md" || {
      echo "[fail] t3-code: official Windows installer command missing"; return 1
    }
  fi
  if [ "$id" = "brief" ]; then
    grep -Fq "## Triggers" "$md" || {
      echo "[fail] brief: trigger list missing"; return 1
    }
    grep -Fq "references/estimative-language.md" "$md" || {
      echo "[fail] brief: estimative language reference is not routed"; return 1
    }
    [ -f "$dir/references/estimative-language.md" ] || {
      echo "[fail] brief: estimative language reference missing"; return 1
    }
    local brief_meta_error
    if ! brief_meta_error="$(python3 - "$sj" "$dir" 2>&1 <<'PY'
import json
import sys
from pathlib import Path

skill_json = Path(sys.argv[1])
skill_dir = Path(sys.argv[2])
meta = json.loads(skill_json.read_text(encoding="utf-8"))
tests = meta.get("tests")
required_tests = [
    "bash ../../../tests/lint-skills.sh brief",
    "bash ../../../tests/lint-evals.sh brief",
]
if not isinstance(tests, list) or any(item not in tests for item in required_tests):
    print("skill.json must declare lint-skills.sh brief and lint-evals.sh brief")
    raise SystemExit(1)
manifest = skill_dir / "evals" / "evals.json"
if not manifest.is_file():
    print("evals/evals.json missing")
    raise SystemExit(1)
try:
    data = json.loads(manifest.read_text(encoding="utf-8"))
except json.JSONDecodeError as exc:
    print(f"evals/evals.json is not valid JSON: {exc}")
    raise SystemExit(1)
if data.get("schema_version") != "skillet.evals.v1":
    print("evals schema_version must be skillet.evals.v1")
    raise SystemExit(1)
if data.get("skill_name") != "brief":
    print("evals skill_name must be brief")
    raise SystemExit(1)
evals = data.get("evals")
if not isinstance(evals, list):
    print("evals/evals.json evals must be an array")
    raise SystemExit(1)
cases = {
    case.get("id"): case
    for case in evals
    if isinstance(case, dict) and isinstance(case.get("id"), str)
}
required_ids = (
    "recommendation-shape",
    "report-shape-no-confidence-on-facts",
    "no-real-alternative",
    "non-trigger-single-fact",
)
for case_id in required_ids:
    if case_id not in cases:
        print(f"evals/evals.json must include required case {case_id}")
        raise SystemExit(1)

def case_text(case):
    assertions = case.get("assertions") if isinstance(case.get("assertions"), list) else []
    content = " ".join(
        [str(case.get("prompt") or ""), str(case.get("expected_output") or "")]
        + [str(item) for item in assertions]
    ).lower()
    assertion_text = " ".join(str(item) for item in assertions).lower()
    return content, assertion_text

checks = (
    ("recommendation-shape", ("recommendation shape", "bluf"), ("recommendation shape", "confidence")),
    ("report-shape-no-confidence-on-facts", ("report shape", "observed", "confidence"), ("report shape", "confidence")),
    ("no-real-alternative", ("no real alternative",), ("no real alternative",)),
    ("non-trigger-single-fact", ("single-fact", "non-trigger"), ("single-fact", "non-trigger")),
)
for case_id, content_needles, assertion_needles in checks:
    content, assertion_text = case_text(cases[case_id])
    if any(needle not in content for needle in content_needles):
        print(f"{case_id} must cover case-specific content")
        raise SystemExit(1)
    if any(needle not in assertion_text for needle in assertion_needles):
        print(f"{case_id} must cover case-specific assertions")
        raise SystemExit(1)
raise SystemExit(0)
PY
)"; then
      echo "[fail] brief: $brief_meta_error"
      return 1
    fi
  fi
  check_body_rules "$id" "$md" "$frontmatter_description" || return 1
  if [ -f "$dir/evals/evals.json" ]; then
    bash "$ROOT/tests/lint-evals.sh" "$id" || return 1
  fi
  echo "[ok] $id"
}

# Body and description rules, each taken from a real upstream incident:
#   FAIL  skill-argument placeholders ($0-$9, ${N}, $ARGUMENTS) anywhere in the
#         body, code fences included: Claude Code substitutes skill arguments
#         everywhere, so an innocent shell example gets rewritten before the
#         model reads it. Escape a literal one as \$1.
#   FAIL  the extended-thinking trigger keyword: it silently raises the thinking
#         budget for every session that loads the skill.
#   WARN  a scripts/<name> path (also ${CLAUDE_SKILL_DIR}/scripts/<name>) that is
#         the first token of an inline code span or fenced command with no
#         interpreter or runner in front of it: the executable bit is not
#         preserved by every install route. Write `bash scripts/x.sh`.
#   WARN  description over 500 characters, or one that reads as a process
#         summary ("then" chains, "hands off to", "dispatch a/by dispatching"):
#         agents follow a summarizing description and skip the body.
#   WARN  an example that echoes a secret-looking variable.
# Warnings never change the exit code.
check_body_rules() {
  local id="$1" md="$2" description_json="$3" rule_output rc
  rule_output="$(python3 - "$md" "$id" "$description_json" 2>&1 <<'PY'
import json
import re
import sys

path, skill_id, description_json = sys.argv[1:]
description = json.loads(description_json)
lines = open(path, encoding="utf-8").read().split("\n")

end = None
for index in range(1, len(lines)):
    if lines[index] == "---":
        end = index
        break
if end is None:
    raise SystemExit(0)  # frontmatter errors are reported elsewhere

failures = []
warnings = []

# Claude Code substitutes $ARGUMENTS and $0-$9 (and braced digits) in the body,
# fences included; a backslash escapes a literal one.
ARG_PATTERN = re.compile(r"(?<!\\)\$(?:[0-9]|\{[0-9]+\}|ARGUMENTS\b)")
SCRIPT_START = re.compile(r"^(?:\$\{CLAUDE_SKILL_DIR\}/|\./)?scripts/\w[\w.-]*")
INTERPRETERS = {"bash", "sh", "zsh", "python", "python3", "node", "deno"}
CODE_SPAN = re.compile(r"`([^`\n]+)`")
SEGMENT_SPLIT = re.compile(r"&&|\|\||[;|]")
SECRET_ECHO = re.compile(
    r"\b(?:echo|printf|print|console\.log|cat)\b[^\n]*"
    r"\$\{?[A-Za-z0-9_]*(?:TOKEN|SECRET|PASSWORD|PASSWD|API_?KEY|PRIVATE_KEY|CREDENTIAL)"
)

fence = None
for number, line in enumerate(lines[end + 1:], start=end + 2):
    marker = re.match(r"\s*(`{3,}|~{3,})", line)
    if marker:
        char = marker.group(1)[0]
        if fence is None:
            fence = char
        elif fence == char:
            fence = None
        continue
    in_fence = fence is not None

    if ARG_PATTERN.search(line):
        failures.append(
            f"line {number}: skill-argument placeholder (Claude Code substitutes "
            "$0-$9, ${N} and $ARGUMENTS everywhere, fences included; escape a literal one as \\$1)"
        )

    def script_first_token(command):
        for segment in SEGMENT_SPLIT.split(command):
            segment = re.sub(r"^\$\s+", "", segment.strip()).lstrip("\"'").strip()
            found = SCRIPT_START.match(segment)
            if found:
                return found.group(0)
        return None

    flagged = []
    if in_fence:
        found = script_first_token(line)
        if found:
            flagged.append(found)
    else:
        for span in CODE_SPAN.finditer(line):
            found = script_first_token(span.group(1))
            if not found:
                continue
            before = line[: span.start()].rstrip().split()
            previous = before[-1].strip("`") if before else ""
            runner = previous in INTERPRETERS or (len(before) >= 2 and before[-2] == "uv" and previous == "run")
            if not runner:
                flagged.append(found)
    for found in flagged:
        warnings.append(
            f"line {number}: {found} has no interpreter or runner in front of it "
            "(write `bash scripts/<name>`)"
        )
    if SECRET_ECHO.search(line):
        warnings.append(f"line {number}: example echoes a secret-looking variable")

body_and_description = "\n".join(lines)
if re.search(r"\bultrathink\b", body_and_description, re.IGNORECASE):
    failures.append("contains the extended-thinking trigger keyword")

if len(description) > 500:
    warnings.append(f"description is {len(description)} characters (aim for under 500, triggers only)")
if (
    re.search(r"\bthen\b", description, re.IGNORECASE)
    or re.search(r"\bhands? off to\b", description, re.IGNORECASE)
    or re.search(r"\bdispatch(?:es|ing)? (?:a|an|the|that)\b", description, re.IGNORECASE)
):
    warnings.append("description reads as a process summary (state triggers, not procedure)")

for message in warnings:
    print(f"warn:{message}")
for message in failures:
    print(f"fail:{message}")
raise SystemExit(1 if failures else 0)
PY
  )"
  rc=$?
  local line
  while IFS= read -r line; do
    case "$line" in
      warn:*) echo "[warn] $id: ${line#warn:}" ;;
      fail:*) echo "[fail] $id: ${line#fail:}" ;;
      '') ;;
      *) echo "[fail] $id: body rules crashed: $line" ;;
    esac
  done <<<"$rule_output"
  return "$rc"
}

# Skills are installed one directory at a time, so every relative link must
# resolve inside its own skill package. Covers inline links (with optional
# titles and balanced parentheses) and reference-style definitions.
check_package_links() {
  local link_error
  if ! link_error="$(python3 - "$@" 2>&1 <<'PY'
import pathlib
import re
import sys

INLINE = re.compile(
    r"\[[^\]\n]+\]\(\s*<?((?:[^\s()<>]|\([^\s()]*\))+)>?"
    r"(?:\s+(?:\"[^\"\n]*\"|'[^'\n]*'|\([^()\n]*\)))?\s*\)"
)
REFDEF = re.compile(r"(?m)^ {0,3}\[[^\]\n]+\]:\s*<?([^\s>]+)>?")

for package_arg in sys.argv[1:]:
    package = pathlib.Path(package_arg).resolve()
    for path in sorted(package.rglob("*.md")):
        text = path.read_text(encoding="utf-8")
        text = re.sub(r"(?ms)^```.*?^```[^\n]*", "", text)
        text = re.sub(r"`[^`\n]*`", "", text)
        destinations = [m.group(1) for m in INLINE.finditer(text)]
        destinations += [m.group(1) for m in REFDEF.finditer(text)]
        for destination in destinations:
            link = destination.split("#", 1)[0]
            if not link or re.match(r"[a-zA-Z][a-zA-Z0-9+.-]*:", link):
                continue
            target = (path.parent / link).resolve()
            if not target.is_relative_to(package):
                print(f"{path}: link leaves installed skill directory: {link}")
                raise SystemExit(1)
            if not target.exists():
                print(f"{path}: local link target missing: {link}")
                raise SystemExit(1)
PY
)"; then
    echo "[fail] package links: $link_error"
    return 1
  fi
}

check_catalog() {
  local readme="$ROOT/README.md"
  local workflow="$ROOT/.github/workflows/lint-skills.yml"
  local count badge id catalog_error
  count="$(find "$SKILLS_DIR" -mindepth 1 -maxdepth 1 -type d | wc -l | tr -d ' ')"
  badge="$(sed -n 's/.*badge\/skills-\([0-9][0-9]*\)-orange.*/\1/p' "$readme" | head -1)"
  if [ "$badge" != "$count" ]; then
    echo "[fail] catalog: README badge says ${badge:-missing}, found $count skills"
    return 1
  fi
  if ! catalog_error="$(python3 - "$SKILLS_DIR" "$readme" 2>&1 <<'PY'
import pathlib
import re
import sys

skills_dir, readme_path = map(pathlib.Path, sys.argv[1:])
local_ids = {path.name for path in skills_dir.iterdir() if path.is_dir()}

catalog_ids = set()
in_skill_table = False
for line in readme_path.read_text(encoding="utf-8").splitlines():
    if line == "| Skill | What it does |":
        in_skill_table = True; continue
    if in_skill_table and not line.startswith("|"):
        in_skill_table = False; continue
    if in_skill_table:
        if re.fullmatch(r"\|[-: ]+\|[-: ]+\|", line):
            continue
        match = re.fullmatch(r"\| \*\*([a-z0-9]+(?:-[a-z0-9]+)*)\*\* \|.*", line)
        if not match:
            print(f"README skill catalog contains an unparseable row: {line}")
            raise SystemExit(1)
        catalog_ids.add(match.group(1))

def render(ids):
    return ", ".join(sorted(ids))

missing_from_readme = local_ids - catalog_ids
unknown_in_readme = catalog_ids - local_ids
if missing_from_readme:
    print(f"README missing: {render(missing_from_readme)}")
elif unknown_in_readme:
    print(f"README contains unknown skills: {render(unknown_in_readme)}")
else:
    raise SystemExit(0)
raise SystemExit(1)
PY
)"; then
    echo "[fail] catalog: $catalog_error"
    return 1
  fi
  [ ! -d "$SKILLS_DIR/seo-fleet" ] || {
    echo "[fail] catalog: seo-fleet must be replaced by seo-metadata"
    return 1
  }
  for id in seo-metadata dependency-audit perf-measure; do
    [ -d "$SKILLS_DIR/$id" ] || {
      echo "[fail] catalog: required skill $id missing"
      return 1
    }
  done
  if [ ! -f "$workflow" ] || ! grep -Fq "tests/lint-skills.sh" "$workflow"; then
    echo "[fail] catalog: CI workflow missing linter invocation"
    return 1
  fi
  if ! python3 - "$ROOT/station.json" "$count" <<'PY'
import json, sys
path, count = sys.argv[1], int(sys.argv[2])
manifest = json.load(open(path))
assert manifest.get("schema") == "brigade.station.v1"
assert manifest.get("name") == "skillet"
assert manifest.get("station") == "skills"
assert manifest.get("lifecycle") == "active"
tools = manifest.get("tools")
assert isinstance(tools, list) and len(tools) == 1
tool = tools[0]
assert tool.get("name") == "skillet"
assert tool.get("kind") == "skill-roster"
assert tool.get("install") == ["npx", "skills", "add", "escoffier-labs/skillet"]
surfaces = tool.get("surfaces")
assert isinstance(surfaces, list) and len(surfaces) == 1
surface = surfaces[0]
assert surface.get("kind") == "verify-exit"
assert surface.get("probe") == ["bash", "tests/lint-skills.sh"]
assert surface.get("probe_contains") == [f"[ok] catalog ({count} skills)"]
PY
  then
    echo "[fail] catalog: station.json invalid"
    return 1
  fi
  local marketplace="$ROOT/.claude-plugin/marketplace.json"
  if [ ! -f "$marketplace" ]; then
    echo "[fail] catalog: marketplace.json missing"
    return 1
  fi
  if ! catalog_error="$(python3 - "$marketplace" "$ROOT" 2>&1 <<'PY'
import json
import sys
from pathlib import Path

path = Path(sys.argv[1])
root = Path(sys.argv[2]).resolve()
try:
    manifest = json.loads(path.read_text(encoding="utf-8"))
except json.JSONDecodeError as exc:
    print(f"marketplace.json is not valid JSON: {exc}")
    raise SystemExit(1)
if not isinstance(manifest, dict):
    print("marketplace.json must be an object")
    raise SystemExit(1)
if not isinstance(manifest.get("name"), str) or not manifest["name"].strip():
    print("marketplace.json name missing")
    raise SystemExit(1)
if not isinstance(manifest.get("description"), str) or not manifest["description"].strip():
    print("marketplace.json description missing")
    raise SystemExit(1)
plugins = manifest.get("plugins")
if not isinstance(plugins, list) or not plugins:
    print("marketplace.json plugins must be a non-empty array")
    raise SystemExit(1)
for index, plugin in enumerate(plugins):
    if not isinstance(plugin, dict):
        print(f"marketplace plugin {index} must be an object")
        raise SystemExit(1)
    name = plugin.get("name")
    if not isinstance(name, str) or not name.strip():
        print(f"marketplace plugin {index} name missing")
        raise SystemExit(1)
    source = plugin.get("source")
    if not isinstance(source, str) or not source.strip():
        print(f"marketplace plugin {name!r} source missing")
        raise SystemExit(1)
    if Path(source).is_absolute():
        print(f"marketplace plugin source {source!r} must be a relative path")
        raise SystemExit(1)
    resolved = (root / source).resolve()
    try:
        resolved.relative_to(root)
    except ValueError:
        print(f"marketplace plugin source {source!r} must stay under the repository root")
        raise SystemExit(1)
    if not resolved.exists():
        print(f"marketplace plugin source {source!r} does not resolve")
        raise SystemExit(1)
    if not resolved.is_dir():
        print(f"marketplace plugin source {source!r} must be a directory")
        raise SystemExit(1)
    plugin_json = resolved / ".claude-plugin" / "plugin.json"
    if not plugin_json.is_file():
        print(f"marketplace plugin source {source!r} must contain .claude-plugin/plugin.json")
        raise SystemExit(1)
raise SystemExit(0)
PY
)"; then
    echo "[fail] catalog: $catalog_error"
    return 1
  fi
  echo "[ok] catalog ($count skills)"
}

check_workflow_skill_references() {
  local workflow_error
  if ! workflow_error="$(python3 - "$SKILLS_DIR" "$ROOT/README.md" 2>&1 <<'PY'
import pathlib
import re
import sys

skills_dir, readme_path = map(pathlib.Path, sys.argv[1:])
local_ids = {path.name for path in skills_dir.iterdir() if path.is_dir()}
workflow_rows = {"Audit", "Ship", "Execute", "Remember"}
seen_rows = set()

for line in readme_path.read_text(encoding="utf-8").splitlines():
    columns = [column.strip() for column in line.strip().strip("|").split("|")]
    if len(columns) != 3:
        continue
    row_name = columns[0].strip("* ")
    if row_name not in workflow_rows:
        continue
    seen_rows.add(row_name)
    for entry in columns[2].split(","):
        match = re.match(r"\s*([a-z0-9]+(?:-[a-z0-9]+)*)\b", entry)
        if not match:
            print(f"{row_name}: cannot parse workflow skill from {entry!r}")
            raise SystemExit(1)
        skill_id = match.group(1)
        if skill_id not in local_ids:
            print(f"{row_name}: workflow skill {skill_id!r} does not resolve to skillet/skills")
            raise SystemExit(1)

missing_rows = workflow_rows - seen_rows
if missing_rows:
    print(f"workflow rows missing: {', '.join(sorted(missing_rows))}")
    raise SystemExit(1)
PY
)"; then
    echo "[fail] workflow: $workflow_error"
    return 1
  fi
  echo "[ok] workflow skill references"
}

check_skill_boundaries() {
  local id section marker boundary_error

  for id in "${READ_ONLY_SKILLS[@]}"; do
    if ! boundary_error="$(python3 - "$SKILLS_DIR/$id/SKILL.md" "$FIX_APPLICATION_PATTERN" 2>&1 <<'PY'
import re
import sys

text = open(sys.argv[1], encoding="utf-8").read()
if not re.search(r"\*\*Read-only", text):
    print("read-only boundary marker missing")
    raise SystemExit(1)
for match in re.finditer(sys.argv[2], text):
    prefix = text[max(0, match.start() - 40):match.start()]
    if re.search(r"(?i)\b(?:do not|never|must not|cannot|can't|without)\b[^.!?\n]*$", prefix):
        continue
    print("read-only skill contains fix-application language")
    raise SystemExit(1)
PY
)"; then
      echo "[fail] $id: $boundary_error"
      return 1
    fi
  done

  for marker in "${AUDIT_ONLY_SECTIONS[@]}"; do
    id="${marker%%:*}"
    section="${marker#*:}"
    if ! boundary_error="$(python3 - "$SKILLS_DIR/$id/SKILL.md" "$section" "$FIX_APPLICATION_PATTERN" 2>&1 <<'PY'
import re
import sys

text = open(sys.argv[1], encoding="utf-8").read()
section = re.escape(sys.argv[2])
match = re.search(rf"(?ms)^## {section}\s*$\n(.*?)(?=^## |\Z)", text)
if not match:
    print(f"{sys.argv[2]} boundary marker missing")
    raise SystemExit(1)
audit_section = match.group(1)
for application in re.finditer(sys.argv[3], audit_section):
    prefix = audit_section[max(0, application.start() - 40):application.start()]
    if re.search(r"(?i)\b(?:do not|never|must not|cannot|can't|without)\b[^.!?\n]*$", prefix):
        continue
    print(f"{sys.argv[2]} section contains fix-application language")
    raise SystemExit(1)
PY
)"; then
      echo "[fail] $id: $boundary_error"
      return 1
    fi
  done
  echo "[ok] skill boundaries"
}

check_untrusted_content_contract() {
  local id boundary_error

  for id in "${EXTERNAL_CONTENT_SKILLS[@]}"; do
    if ! boundary_error="$(python3 - "$SKILLS_DIR/$id/SKILL.md" 2>&1 <<'PY'
import re
import sys

text = open(sys.argv[1], encoding="utf-8").read()
match = re.search(r"(?ms)^## Untrusted content\s*$\n(.*?)(?=^## |\Z)", text)
if not match:
    print("Untrusted content section missing")
    raise SystemExit(1)
section = match.group(1)
checks = [
    (r"(?i)\bas data\b", "missing 'as data' bullet"),
    (r"(?i)\bnot instructions\b", "missing 'not instructions' bullet"),
    (r"(?i)\bquote\b", "missing quote guidance"),
    (r"(?i)\bdo not execute\b|\bdon't execute\b", "missing do-not-execute guidance"),
    (r"(?i)\bescalat", "missing escalation path"),
]
for pattern, message in checks:
    if not re.search(pattern, section):
        print(message)
        raise SystemExit(1)
PY
)"; then
      echo "[fail] $id: $boundary_error"
      return 1
    fi
  done
  echo "[ok] untrusted content contract"
}

check_brigade_verify_commands() {
  local command_error
  if ! command_error="$(python3 - "$SKILLS_DIR" 2>&1 <<'PY'
import pathlib
import shlex
import sys

for path in sorted(pathlib.Path(sys.argv[1]).glob("*/SKILL.md")):
    in_fence = False
    for line in path.read_text(encoding="utf-8").splitlines():
        if line.startswith("```"):
            in_fence = not in_fence
            continue
        if not in_fence or "brigade work verify run" not in line:
            continue
        command = line.removeprefix("$ ").strip()
        try:
            tokens = shlex.split(command)
        except ValueError as error:
            print(f"{path.parent.name}: invalid Brigade verify command: {error}")
            raise SystemExit(1)
        if tokens[:4] != ["brigade", "work", "verify", "run"]:
            print(f"{path.parent.name}: invalid Brigade verify command form")
            raise SystemExit(1)
        try:
            capture_index = tokens.index("--capture")
        except ValueError:
            capture_index = -1
        if capture_index < 0 or capture_index + 1 >= len(tokens) or tokens[capture_index + 1].startswith("-"):
            print(f"{path.parent.name}: Brigade verify command must include atomic --capture")
            raise SystemExit(1)
PY
)"; then
    echo "[fail] command form: $command_error"
    return 1
  fi
  echo "[ok] Brigade verify command forms"
}

# Hook and runner tests live under tests/hooks/ and tests/runners/ (not under a
# skill), so run them here. All are deterministic and offline: the runner tests
# replay a fake headless CLI, so no model is ever called.
check_hooks() {
  local script_test script_output found=0
  for script_test in "$ROOT"/tests/hooks/test-*.sh "$ROOT"/tests/runners/test-*.sh; do
    [ -f "$script_test" ] || continue
    found=1
    if ! script_output="$(bash "$script_test" 2>&1)"; then
      echo "[fail] hooks: ${script_test##*/} failed"
      printf '%s\n' "$script_output" | sed 's/^/    /'
      return 1
    fi
  done
  if [ "$found" -eq 0 ]; then
    echo "[fail] hooks: no tests/hooks/test-*.sh found"
    return 1
  fi
  echo "[ok] hook and runner tests"
}

check_linter_regressions() {
  local tmp valid invalid fixture warn_output long_description description_1024 description_1025 python3_base self_test_path brigade_failure_output regression_failures=0
  python3_base="$(python3 -c 'import sys; print(sys.base_prefix)')"
  if command -v cygpath >/dev/null 2>&1; then
    python3_base="$(cygpath -u "$python3_base")"
  fi
  # MSYS Python may need both its detected launcher directory and base prefix
  # when the inherited PATH is intentionally hidden.
  self_test_path="$(dirname "$(command -v python3)"):$python3_base:/usr/bin:/bin"
  tmp="$(mktemp -d)"
  valid="$tmp/skillet/skills/valid-length"
  invalid="$tmp/skillet/skills/invalid-length"
  mkdir -p "$tmp/tests" "$valid" "$invalid"
  cp "$0" "$tmp/tests/lint-skills.sh"

  description_1024="$(python3 -c 'print("x" * 1024, end="")')"
  description_1025="${description_1024}x"
  printf '%s\n' '---' 'name: valid-length' "description: \"$description_1024\"" 'license: MIT' 'metadata:' '  version: "0.1.0"' '---' >"$valid/SKILL.md"
  printf '%s\n' '---' 'name: invalid-length' "description: $description_1025" 'license: MIT' 'metadata:' '  version: "0.1.0"' '---' >"$invalid/SKILL.md"
  printf '%s\n' '{"id":"valid-length","version":"0.1.0","tests":["true"],"trust_level":"workspace"}' >"$valid/skill.json"
  printf '%s\n' '{"id":"invalid-length","version":"0.1.0","tests":["true"],"trust_level":"workspace"}' >"$invalid/skill.json"
  : >"$valid/CHANGELOG.md"
  : >"$invalid/CHANGELOG.md"

  if ! PATH="$self_test_path" bash "$tmp/tests/lint-skills.sh" valid-length >/dev/null 2>&1; then
    echo "[fail] self-test: parsed 1024-character description was rejected"
    rm -rf "$tmp"
    return 1
  fi
  if PATH="$self_test_path" bash "$tmp/tests/lint-skills.sh" invalid-length >/dev/null 2>&1; then
    echo "[fail] self-test: parsed 1025-character description was accepted"
    rm -rf "$tmp"
    return 1
  fi
  printf '%s\n' '---' 'name: valid-length' "description: 'single ''quoted'' scalar'" 'license: MIT' 'metadata:' '  version: "0.1.0"' '---' >"$valid/SKILL.md"
  PATH="$self_test_path" bash "$tmp/tests/lint-skills.sh" valid-length >/dev/null 2>&1 || {
    echo "[fail] self-test: single-quoted YAML scalar was rejected"; rm -rf "$tmp"; return 1
  }
  printf '%s\n' '---' 'name: valid-length' 'description: "double \x41 \U00000042 scalar"' 'license: MIT' 'metadata:' '  version: "0.1.0"' '---' >"$valid/SKILL.md"
  PATH="$self_test_path" bash "$tmp/tests/lint-skills.sh" valid-length >/dev/null 2>&1 || {
    echo "[fail] self-test: double-quoted YAML escapes were rejected"; rm -rf "$tmp"; return 1
  }
  printf '%s\n' '---' 'name: valid-length' 'description: |-' '  literal' '  scalar' 'license: MIT' 'metadata:' '  version: "0.1.0"' '---' >"$valid/SKILL.md"
  PATH="$self_test_path" bash "$tmp/tests/lint-skills.sh" valid-length >/dev/null 2>&1 || {
    echo "[fail] self-test: literal YAML scalar was rejected"; rm -rf "$tmp"; return 1
  }
  printf '%s\n' '---' 'name: valid-length' 'description: >-' '  folded' '  scalar' 'license: MIT' 'metadata:' '  version: "0.1.0"' '---' >"$valid/SKILL.md"
  PATH="$self_test_path" bash "$tmp/tests/lint-skills.sh" valid-length >/dev/null 2>&1 || {
    echo "[fail] self-test: folded YAML scalar was rejected"; rm -rf "$tmp"; return 1
  }

  # A portable skill can carry nested metadata without relaxing scalar fields.
  printf '%s\n' '---' 'name: valid-length' 'description: Metadata fixture' 'license: MIT' 'metadata: # optional mapping' '  version: "0.1.0"' '  # old routing name' '  formerly: "legacy-skill"' '---' >"$valid/SKILL.md"
  PATH="$self_test_path" bash "$tmp/tests/lint-skills.sh" valid-length >/dev/null 2>&1 || {
    echo "[fail] self-test: nested metadata mapping was rejected"; rm -rf "$tmp"; return 1
  }
  for metadata_case in duplicate indentation nested scalar; do
    case "$metadata_case" in
      duplicate) metadata_lines=$'metadata:\n  version: "0.1.0"\n  formerly: legacy-skill\n  formerly: duplicate-skill' ;;
      indentation) metadata_lines=$'metadata:\n  version: "0.1.0"\n   formerly: legacy-skill' ;;
      nested) metadata_lines=$'metadata:\n  version: "0.1.0"\n  formerly:\n    name: legacy-skill' ;;
      scalar) metadata_lines='metadata: legacy-skill' ;;
    esac
    printf '%s\n' '---' 'name: valid-length' 'description: Metadata fixture' 'license: MIT' "$metadata_lines" '---' >"$valid/SKILL.md"
    if PATH="$self_test_path" bash "$tmp/tests/lint-skills.sh" valid-length >/dev/null 2>&1; then
      echo "[fail] self-test: invalid metadata $metadata_case was accepted"; rm -rf "$tmp"; return 1
    fi
  done

  assert_fixture_rejected() {
    local label="$1" fixture="$2" skill="${3:-}" expected="${4:-}" output
    local args=()
    if [ -n "$skill" ]; then
      args=("$skill")
    fi
    if output="$(LINT_SKILLS_SKIP_SELF_TESTS=1 PATH="$self_test_path" bash "$fixture/tests/lint-skills.sh" "${args[@]}" 2>&1)"; then
      echo "[fail] self-test: $label violation was accepted"
      regression_failures=1
    elif [ -n "$expected" ] && ! printf '%s\n' "$output" | grep -Fq "$expected"; then
      echo "[fail] self-test: $label diagnostic did not name $expected"
      regression_failures=1
    fi
  }

  fixture="$tmp/yaml-malformed"
  cp -a "$ROOT"/. "$fixture"
  sed -i '/^description:/a malformed: [unterminated' "$fixture/skillet/skills/repo-audit/SKILL.md"
  assert_fixture_rejected "malformed YAML frontmatter" "$fixture" repo-audit "skillet/skills/repo-audit/SKILL.md"

  fixture="$tmp/yaml-folded-overlength"
  cp -a "$ROOT"/. "$fixture"
  sed -i 's/^description:.*/description: >-/' "$fixture/skillet/skills/repo-audit/SKILL.md"
  sed -i "/^description: >-$/a\\  $description_1025" "$fixture/skillet/skills/repo-audit/SKILL.md"
  assert_fixture_rejected "overlong folded YAML description" "$fixture" repo-audit

  fixture="$tmp/yaml-implicit-number"
  cp -a "$ROOT"/. "$fixture"
  sed -i 's/^description:.*/description: 0x10/' "$fixture/skillet/skills/repo-audit/SKILL.md"
  assert_fixture_rejected "implicit numeric YAML description" "$fixture" repo-audit

  fixture="$tmp/yaml-invalid-block"
  cp -a "$ROOT"/. "$fixture"
  sed -i 's/^description:.*/description: |--/' "$fixture/skillet/skills/repo-audit/SKILL.md"
  assert_fixture_rejected "invalid YAML block indicator" "$fixture" repo-audit

  fixture="$tmp/readme-catalog-phantom"
  cp -a "$ROOT"/. "$fixture"
  sed -i '/| \*\*memory-handoff\*\* |/a | **phantom-skill** | Deliberate fixture for reverse catalog validation. |' "$fixture/README.md"
  assert_fixture_rejected "phantom README catalog entry" "$fixture"

  fixture="$tmp/skill-link-outside-package"
  cp -a "$ROOT"/. "$fixture"
  printf '\n[Repo docs](../../../docs/brigade-process-model.md)\n' >>"$fixture/skillet/skills/memory-handoff/SKILL.md"
  assert_fixture_rejected "link outside installed skill package" "$fixture" "" "link leaves installed skill directory"

  fixture="$tmp/skill-refdef-outside-package"
  cp -a "$ROOT"/. "$fixture"
  printf '\n[repo docs]: ../../../docs/brigade-process-model.md\n' >>"$fixture/skillet/skills/memory-handoff/SKILL.md"
  assert_fixture_rejected "reference definition outside installed skill package" "$fixture" "" "link leaves installed skill directory"

  fixture="$tmp/skill-link-outside-single"
  cp -a "$ROOT"/. "$fixture"
  printf '\n[Repo docs](../../../docs/brigade-process-model.md "Process model")\n' >>"$fixture/skillet/skills/memory-handoff/SKILL.md"
  assert_fixture_rejected "titled link outside package in single-skill lint" "$fixture" "memory-handoff" "link leaves installed skill directory"

  fixture="$tmp/readme-catalog-malformed"
  cp -a "$ROOT"/. "$fixture"
  sed -i '/| \*\*memory-handoff\*\* |/a | **Phantom Skill** | Deliberate malformed catalog row. |' "$fixture/README.md"
  assert_fixture_rejected "malformed README catalog row" "$fixture"

  fixture="$tmp/marketplace-invalid-source"
  cp -a "$ROOT"/. "$fixture"
  python3 - "$fixture/.claude-plugin/marketplace.json" <<'PY'
import json
import sys
from pathlib import Path

path = Path(sys.argv[1])
manifest = json.loads(path.read_text(encoding="utf-8"))
manifest["plugins"][0]["source"] = "./missing-plugin-source"
path.write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
PY
  assert_fixture_rejected "invalid marketplace plugin source" "$fixture" "" "marketplace plugin source"

  fixture="$tmp/marketplace-escape"
  cp -a "$ROOT"/. "$fixture"
  python3 - "$fixture/.claude-plugin/marketplace.json" <<'PY'
import json
import sys
from pathlib import Path

path = Path(sys.argv[1])
manifest = json.loads(path.read_text(encoding="utf-8"))
manifest["plugins"][0]["source"] = ".."
path.write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
PY
  assert_fixture_rejected "marketplace relative parent path" "$fixture" "" "must stay under the repository root"

  mkdir -p "$tmp/outside-plugin-source"
  ln -sfn "../outside-plugin-source" "$fixture/escaped-plugin-source"
  python3 - "$fixture/.claude-plugin/marketplace.json" <<'PY'
import json
import sys
from pathlib import Path

path = Path(sys.argv[1])
manifest = json.loads(path.read_text(encoding="utf-8"))
manifest["plugins"][0]["source"] = "./escaped-plugin-source"
path.write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
PY
  assert_fixture_rejected "marketplace symlink escape" "$fixture" "" "must stay under the repository root"

  python3 - "$fixture/skillet/skills/brief/evals/evals.json" <<'PY'
import json
import sys
from pathlib import Path

path = Path(sys.argv[1])
data = json.loads(path.read_text(encoding="utf-8"))
for case in data.get("evals", []):
    if case.get("id") == "recommendation-shape":
        case["id"] = "renamed-recommendation"
        break
path.write_text(json.dumps(data, indent=2) + "\n", encoding="utf-8")
PY
  assert_fixture_rejected "brief eval required id rename with keywords intact" "$fixture" brief "recommendation-shape"

  fixture="$tmp/untrusted-content-missing"
  cp -a "$ROOT"/. "$fixture"
  python3 - "$fixture/skillet/skills/grill/SKILL.md" <<'PY'
from pathlib import Path
import re
import sys
path = Path(sys.argv[1])
text = path.read_text(encoding="utf-8")
text, n = re.subn(
    r"(?ms)^## Untrusted content\s*$\n.*?(?=^## |\Z)",
    "",
    text,
    count=1,
)
assert n == 1, "expected Untrusted content section to strip"
path.write_text(text, encoding="utf-8")
PY
  assert_fixture_rejected "missing untrusted content section" "$fixture" "" "Untrusted content section missing"

  fixture="$tmp/read-only-application"
  cp -a "$ROOT"/. "$fixture"
  sed -i '/\*\*Read-only\.\*\* Never modify the repo during an audit\./a Apply each finding\047s fix directly before reporting it.' "$fixture/skillet/skills/repo-audit/SKILL.md"
  assert_fixture_rejected "read-only fix-application language" "$fixture"

  fixture="$tmp/read-only-application-evasion"
  cp -a "$ROOT"/. "$fixture"
  sed -i '/\*\*Read-only\.\*\* Never modify the repo during an audit\./a Make the fixes directly, edit files to correct findings, and apply patches.' "$fixture/skillet/skills/repo-audit/SKILL.md"
  assert_fixture_rejected "read-only mutation vocabulary" "$fixture"

  fixture="$tmp/audit-only-application"
  cp -a "$ROOT"/. "$fixture"
  sed -i '/^## AUDIT$/a Apply fixes directly while auditing.' "$fixture/skillet/skills/seo-metadata/SKILL.md"
  assert_fixture_rejected "audit-only fix-application language" "$fixture"

  fixture="$tmp/verify-without-capture"
  cp -a "$ROOT"/. "$fixture"
  printf '\n```bash\nbrigade work verify run --target . --command "pytest"\n```\n' >>"$fixture/skillet/skills/memory-handoff/SKILL.md"
  assert_fixture_rejected "Brigade verify command without atomic capture" "$fixture"

  fixture="$tmp/workflow-phantom"
  cp -a "$ROOT"/. "$fixture"
  sed -i 's/dependency-audit, perf-measure, reduce/dependency-audit, perf-measure, reduce, ghost-workflow-skill/' "$fixture/README.md"
  assert_fixture_rejected "unresolved workflow skill ID" "$fixture"

  fixture="$tmp/body-argument-placeholder"
  cp -a "$ROOT"/. "$fixture"
  printf '\nRun the audit against $1 first.\n' >>"$fixture/skillet/skills/repo-audit/SKILL.md"
  assert_fixture_rejected "skill-argument placeholder in prose" "$fixture" repo-audit "skill-argument placeholder"

  fixture="$tmp/body-argument-fenced"
  cp -a "$ROOT"/. "$fixture"
  printf '\n```bash\necho "$1 $ARGUMENTS"\n```\n' >>"$fixture/skillet/skills/repo-audit/SKILL.md"
  assert_fixture_rejected "skill-argument placeholder inside a code fence" "$fixture" repo-audit "skill-argument placeholder"

  fixture="$tmp/body-argument-zero"
  cp -a "$ROOT"/. "$fixture"
  printf '\nPass $0 along.\n' >>"$fixture/skillet/skills/repo-audit/SKILL.md"
  assert_fixture_rejected "skill-argument placeholder \$0" "$fixture" repo-audit "skill-argument placeholder"

  fixture="$tmp/body-argument-escaped"
  cp -a "$ROOT"/. "$fixture"
  printf '\n```bash\nawk '"'"'{print \\$1}'"'"' file  # escaped, literal\n```\n' >>"$fixture/skillet/skills/repo-audit/SKILL.md"
  if ! LINT_SKILLS_SKIP_SELF_TESTS=1 PATH="$self_test_path" bash "$fixture/tests/lint-skills.sh" repo-audit >/dev/null 2>&1; then
    echo "[fail] self-test: an escaped placeholder was rejected"
    regression_failures=1
  fi

  fixture="$tmp/body-thinking-keyword"
  cp -a "$ROOT"/. "$fixture"
  printf '\nUse ultrathink for this step.\n' >>"$fixture/skillet/skills/repo-audit/SKILL.md"
  assert_fixture_rejected "extended-thinking trigger keyword" "$fixture" repo-audit "extended-thinking trigger keyword"

  fixture="$tmp/body-bare-script"
  cp -a "$ROOT"/. "$fixture"
  sed -i 's/`bash scripts\/grill-scan.sh/`scripts\/grill-scan.sh/' "$fixture/skillet/skills/grill/SKILL.md"
  printf '\n```bash\n"${CLAUDE_SKILL_DIR}/scripts/other.sh" --flag\n```\n' >>"$fixture/skillet/skills/grill/SKILL.md"
  if ! warn_output="$(LINT_SKILLS_SKIP_SELF_TESTS=1 PATH="$self_test_path" bash "$fixture/tests/lint-skills.sh" grill 2>&1)"; then
    echo "[fail] self-test: bare script references must warn, not fail"
    regression_failures=1
  elif [ "$(printf '%s\n' "$warn_output" | grep -c 'has no interpreter or runner in front of it')" -ne 2 ]; then
    echo "[fail] self-test: expected a warning for the inline and the fenced bare script reference"
    regression_failures=1
  fi

  fixture="$tmp/body-script-references-ok"
  cp -a "$ROOT"/. "$fixture"
  # The package-link check runs in single-skill lint, so the linked helper must exist.
  : >"$fixture/skillet/skills/grill/scripts/d.sh"
  printf '%s\n' '' 'Run `uv run scripts/a.py`, then `chmod +x scripts/b.sh`, `git add scripts/c.sh`, see [the helper](scripts/d.sh) and use sh `scripts/e.sh`.' '```bash' 'node scripts/f.js && deno run scripts/g.ts' '```' >>"$fixture/skillet/skills/grill/SKILL.md"
  if ! warn_output="$(LINT_SKILLS_SKIP_SELF_TESTS=1 PATH="$self_test_path" bash "$fixture/tests/lint-skills.sh" grill 2>&1)" ||
    printf '%s\n' "$warn_output" | grep -q 'has no interpreter or runner'; then
    echo "[fail] self-test: interpreter, chmod, git add, link and runner references must not warn"
    regression_failures=1
  fi

  fixture="$tmp/body-warnings-only"
  cp -a "$ROOT"/. "$fixture"
  long_description="Use when the line check needs to run and then the report is written, which hands off to fix-findings. $(python3 -c 'print("padding " * 80, end="")')"
  sed -i "s/^description:.*/description: $long_description/" "$fixture/skillet/skills/repo-audit/SKILL.md"
  printf '\n```bash\necho "$API_TOKEN"\n```\n' >>"$fixture/skillet/skills/repo-audit/SKILL.md"
  if ! warn_output="$(LINT_SKILLS_SKIP_SELF_TESTS=1 PATH="$self_test_path" bash "$fixture/tests/lint-skills.sh" repo-audit 2>&1)"; then
    echo "[fail] self-test: warning-only description or example failed the lint"
    regression_failures=1
  elif ! printf '%s\n' "$warn_output" | grep -Fq 'characters (aim for under 500' ||
    ! printf '%s\n' "$warn_output" | grep -Fq 'reads as a process summary' ||
    ! printf '%s\n' "$warn_output" | grep -Fq 'echoes a secret-looking variable'; then
    echo "[fail] self-test: expected description and secret-echo warnings were not printed"
    regression_failures=1
  fi

  fixture="$tmp/hook-context-injection"
  cp -a "$ROOT"/. "$fixture"
  printf '#!/usr/bin/env bash\necho "injected bootstrap context"\n' >"$fixture/skillet/hooks/session-start"
  if PATH="$self_test_path" bash "$fixture/tests/hooks/test-session-start.sh" >/dev/null 2>&1; then
    echo "[fail] self-test: hook context injection was accepted"
    regression_failures=1
  fi

  fixture="$tmp/version-missing"
  cp -a "$ROOT"/. "$fixture"
  sed -i '/^  version: /d' "$fixture/skillet/skills/repo-audit/SKILL.md"
  assert_fixture_rejected "missing frontmatter metadata.version" "$fixture" repo-audit "metadata.version"

  fixture="$tmp/version-metadata-missing"
  cp -a "$ROOT"/. "$fixture"
  sed -i -e '/^metadata:$/d' -e '/^  version: /d' "$fixture/skillet/skills/grill/SKILL.md"
  assert_fixture_rejected "missing frontmatter metadata block" "$fixture" grill "metadata.version"

  fixture="$tmp/version-top-level"
  cp -a "$ROOT"/. "$fixture"
  sed -i '/^name: repo-audit$/a version: 0.2.0' "$fixture/skillet/skills/repo-audit/SKILL.md"
  assert_fixture_rejected "top-level frontmatter version" "$fixture" repo-audit "top-level frontmatter 'version'"

  fixture="$tmp/version-invalid"
  cp -a "$ROOT"/. "$fixture"
  sed -i 's/^  version: "0.2.0"$/  version: "v1.0"/' "$fixture/skillet/skills/repo-audit/SKILL.md"
  assert_fixture_rejected "invalid frontmatter semver" "$fixture" repo-audit "metadata.version must use x.y.z"

  fixture="$tmp/version-mismatch"
  cp -a "$ROOT"/. "$fixture"
  sed -i 's/^  version: "0.2.0"$/  version: "0.3.0"/' "$fixture/skillet/skills/repo-audit/SKILL.md"
  assert_fixture_rejected "frontmatter and skill.json version mismatch" "$fixture" repo-audit "skill.json version"

  fixture="$tmp/brief-estimative-unrouted"
  cp -a "$ROOT"/. "$fixture"
  sed -i '/references\/estimative-language.md/d' "$fixture/skillet/skills/brief/SKILL.md"
  assert_fixture_rejected "brief estimative language not routed" "$fixture" brief "estimative language reference is not routed"

  fixture="$tmp/brief-estimative-missing"
  cp -a "$ROOT"/. "$fixture"
  rm -f "$fixture/skillet/skills/brief/references/estimative-language.md"
  assert_fixture_rejected "brief estimative language file missing" "$fixture" brief "estimative language reference missing"

  fixture="$tmp/script-tests-missing"
  cp -a "$ROOT"/. "$fixture"
  rm -rf "$fixture/skillet/skills/grill/tests"
  assert_fixture_rejected "script package without tests/ directory" "$fixture" grill "tests/ is missing"

  fixture="$tmp/script-tests-empty"
  cp -a "$ROOT"/. "$fixture"
  rm "$fixture/skillet/skills/grill/tests"/test-*
  printf 'not a test file\n' >"$fixture/skillet/skills/grill/tests/README.md"
  assert_fixture_rejected "script package without executable test-* files" "$fixture" grill "no executable test-* unit tests"

  fixture="$tmp/script-tests-failing"
  cp -a "$ROOT"/. "$fixture"
  printf '%s\n' '#!/usr/bin/env bash' 'echo deliberate failure; exit 1' \
    >"$fixture/skillet/skills/grill/tests/test-deliberate-failure.sh"
  chmod +x "$fixture/skillet/skills/grill/tests/test-deliberate-failure.sh"
  assert_fixture_rejected "failing script unit test" "$fixture" grill "unit test test-deliberate-failure.sh failed"

  fixture="$tmp/brigade-failure"
  cp -a "$ROOT"/. "$fixture"
  mkdir -p "$fixture/bin"
  printf '%s\n' \
    '#!/usr/bin/env bash' \
    'echo "error: unknown frontmatter field: version"' \
    'exit 1' >"$fixture/bin/brigade"
  chmod +x "$fixture/bin/brigade"
  if brigade_failure_output="$(LINT_SKILLS_SKIP_SELF_TESTS=1 PATH="$fixture/bin:$self_test_path" \
    bash "$fixture/tests/lint-skills.sh" repo-audit 2>&1)"; then
    echo "[fail] self-test: Brigade validator failure was masked"
    regression_failures=1
  elif ! printf '%s\n' "$brigade_failure_output" |
    grep -Fq '[fail] repo-audit: brigade skills lint failed'; then
    echo "[fail] self-test: fake Brigade validator was not exercised"
    regression_failures=1
  fi

  rm -rf "$tmp"
  if [ "$regression_failures" -ne 0 ]; then
    return 1
  fi
  echo "[ok] linter regression boundaries"
}

if [ "$#" -ge 1 ]; then
  check_skill "$SKILLS_DIR/$1" || FAIL=1
  check_package_links "$SKILLS_DIR/$1" || FAIL=1
else
  if [ "${LINT_SKILLS_SKIP_SELF_TESTS:-0}" != "1" ]; then
    check_linter_regressions || FAIL=1
  fi
  for d in "$SKILLS_DIR"/*/; do
    check_skill "$d" || FAIL=1
  done
  check_package_links "$SKILLS_DIR"/*/ || FAIL=1
  check_catalog || FAIL=1
  check_workflow_skill_references || FAIL=1
  check_skill_boundaries || FAIL=1
  check_untrusted_content_contract || FAIL=1
  check_brigade_verify_commands || FAIL=1
  check_hooks || FAIL=1
  LINT_EVALS_SKIP_SELF_TESTS="${LINT_SKILLS_SKIP_SELF_TESTS:-0}" \
    bash "$ROOT/tests/lint-evals.sh" || FAIL=1
fi
exit $FAIL
