#!/bin/sh
# release-notes.sh v0.1.0 : that section of CHANGELOG.md. Fails if there is none.
set -eu
version=${1#v}
section=$(awk -v v="$version" '/^## / { if (found) exit; if ($2 == v) { found=1; next } } found { print }' CHANGELOG.md)
[ -n "$(printf '%s' "$section" | tr -d '[:space:]')" ] || { echo "CHANGELOG.md has no section for $version" >&2; exit 1; }
printf '%s\n' "$section" | sed -e '/./,$!d'
cat <<'N'

---

```sh
curl -fsSL https://raw.githubusercontent.com/leeguooooo/reminders-use/main/install.sh | sh
```

Signed with a Developer ID and notarized. macOS 14 or later.
N
