#!/usr/bin/env bash
#
# Static analysis for the Quickshell config.
#
# There's no way to run this shell headless (it needs a Wayland compositor and a
# live Hyprland), so instead of asserting on behaviour we type-check every file
# with qmllint. That catches the regressions that actually happen when editing
# QML: typo'd property names, a component that no longer exists, a bad enum, a
# singleton that isn't registered.
#
# qmllint can't resolve `import qs.foo` on its own, because Quickshell
# synthesises that module at runtime. So we mirror the tree into a temp dir and
# generate the qmldir files Quickshell would have generated, marking every file
# with `pragma Singleton` as a singleton.
#
# qmllint 6.12.1 also misreads parts of Quickshell's own type information,
# which a second mirror below corrects.
#
# Run: quickshell/tests/run_tests.sh
#
set -uo pipefail

QMLLINT="${QMLLINT:-/usr/lib/qt6/bin/qmllint}"
QT_QML="${QT_QML:-/usr/lib/qt6/qml}"
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

if [[ ! -x "$QMLLINT" ]]; then
    echo "qmllint not found at $QMLLINT (set QMLLINT=/path/to/qmllint)" >&2
    exit 1
fi

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

# Mirror the config as the `qs` module, skipping this test dir
mkdir -p "$TMP/qs"
(cd "$ROOT" && tar -cf - --exclude=tests .) | (cd "$TMP/qs" && tar -xf -)

# One qmldir per directory, so `import qs.services` etc. resolve
python3 - "$TMP" <<'PY'
import os
import sys

root = sys.argv[1]
qs = os.path.join(root, "qs")

for dirpath, _, filenames in os.walk(qs):
    qml = sorted(f for f in filenames if f.endswith(".qml"))
    if not qml:
        continue

    rel = os.path.relpath(dirpath, root).replace(os.sep, ".")
    lines = [f"module {rel}"]

    for name in qml:
        with open(os.path.join(dirpath, name)) as f:
            singleton = "pragma Singleton" in f.read()
        type_name = name[:-4]
        prefix = "singleton " if singleton else ""
        lines.append(f"{prefix}{type_name} 1.0 {name}")

    with open(os.path.join(dirpath, "qmldir"), "w") as f:
        f.write("\n".join(lines) + "\n")
PY

# Mirror Quickshell's type information, corrected for two things qmllint 6.12.1
# gets wrong (6.12.0 handled both). Only the copies change.
#
#  - A module with no types of its own, only `import` lines, fails to import
#    and its re-exports are lost. That is Quickshell.Hyprland, so it is given an
#    empty type. `prefer` has to go with it, or qmllint looks for that type's
#    file in the plugin's embedded resources.
#  - Modules using ObjectModel from the core module also declare it as an empty
#    opaque type, which now hides the real one (`.values` not found). Such a
#    stub is dropped whenever another Quickshell module defines the type.
python3 - "$QT_QML" "$TMP" <<'PY'
import os
import re
import shutil
import sys

source, root = sys.argv[1], sys.argv[2]
target = os.path.join(root, "Quickshell")
shutil.copytree(os.path.join(source, "Quickshell"), target,
                ignore=shutil.ignore_patterns("*.so"))

typefiles = {}
for dirpath, _, filenames in os.walk(target):
    for name in filenames:
        if name.endswith(".qmltypes"):
            path = os.path.join(dirpath, name)
            with open(path) as f:
                typefiles[path] = f.read()

opaque = re.compile(r'^ *Component \{ isTypeOpaque: true; name: "([^"]+)".*\n', re.M)
real = {
    name
    for text in typefiles.values()
    for name in re.findall(r'^ {8}name: "([^"]+)"', text, re.M)
}

for path, text in typefiles.items():
    with open(path, "w") as f:
        f.write(opaque.sub(lambda m: "" if m[1] in real else m[0], text))

for dirpath, _, filenames in os.walk(target):
    if "qmldir" not in filenames:
        continue

    with open(os.path.join(dirpath, "qmldir")) as f:
        lines = f.read().splitlines()

    has_types = any(
        "Component {" in typefiles.get(os.path.join(dirpath, name), "")
        for name in filenames
    )
    if has_types or not any(line.startswith("import ") for line in lines):
        continue

    lines = [line for line in lines if not line.startswith("prefer ")]
    lines.append("LintStub 1.0 LintStub.qml")
    with open(os.path.join(dirpath, "qmldir"), "w") as f:
        f.write("\n".join(lines) + "\n")
    with open(os.path.join(dirpath, "LintStub.qml"), "w") as f:
        f.write("import QtQml\n\nQtObject {}\n")
PY

failed=0
checked=0

while IFS= read -r file; do
    rel="${file#"$ROOT"/}"
    [[ "$rel" == tests/* ]] && continue

    checked=$((checked + 1))
    # Scheme.qml is matugen output; the shell's own files are what we own
    # --bare, because otherwise the system import path can win over -I and
    # the corrected copies are never read
    out="$("$QMLLINT" --bare -I "$TMP" -I "$QT_QML" "$TMP/qs/$rel" 2>&1)"

    if [[ -n "$out" ]]; then
        echo "FAIL $rel"
        echo "$out" | sed 's/^/    /'
        failed=$((failed + 1))
    fi
done < <(find "$ROOT" -name '*.qml' | sort)

echo
if ((failed > 0)); then
    echo "$failed/$checked file(s) failed qmllint"
    exit 1
fi

echo "$checked file(s) OK"
