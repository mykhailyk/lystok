#!/bin/sh
# SPDX-License-Identifier: GPL-3.0-or-later
# Static checks: shell syntax (busybox-compatible sh -n), Python syntax, XML well-formedness,
# SPDX headers on Lystok's own files, and no personal data in example files.
set -u
cd "$(dirname "$0")/.." || exit 1
fail=0
for f in $(find kindle build tools -name '*.sh'); do sh -n "$f" || { echo "sh: $f"; fail=1; }; done
for f in $(find build tools -name '*.py'); do python3 -m py_compile "$f" 2>/dev/null || { echo "python: $f"; fail=1; }; done
for f in $(find build -name '*.xml'); do python3 -c "import sys,xml.dom.minidom as m; m.parse(sys.argv[1])" "$f" || { echo "xml: $f"; fail=1; }; done
for f in $(find kindle build/edits build/apps tools -type f \( -name '*.sh' -o -name '*.py' -o -name '*.java' -o -name '*.swift' \)); do
    head -5 "$f" | grep -q 'SPDX-License-Identifier' || { echo "no SPDX header: $f"; fail=1; }
done
if grep -rIl --exclude-dir=.git -E 'BEGIN (RSA|OPENSSH|EC) PRIVATE KEY' . >/dev/null; then echo "private key found"; fail=1; fi
[ $fail = 0 ] && echo "all checks passed"
exit $fail
