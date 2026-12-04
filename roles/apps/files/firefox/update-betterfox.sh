#!/bin/bash
# Fetch Betterfox (github.com/yokoffing/Betterfox: user.js and policies.json)
# into files/firefox/upstream/, from the branch matching Kali's firefox-esr
# (esr<major>, read from apt on this machine) or the ref given as $1 (a
# branch or tag). Run by hand on a Kali machine when a new Firefox ESR arrives; review
# the diff, then the playbook installs what is in upstream/.
set -euo pipefail
cd "$(dirname "$0")"
ref=${1:-esr$(apt-cache policy firefox-esr | awk '/Candidate:/ { split($2, v, "."); print v[1] }')}
repo=yokoffing/Betterfox
commit=$(curl -fsSL "https://api.github.com/repos/$repo/commits/$ref" |
    python3 -I -c 'import json, sys; d = json.load(sys.stdin); print(d["sha"][:12], d["commit"]["committer"]["date"][:10])')
mkdir -p upstream
for f in user.js policies.json LICENSE; do
    curl -fsSL "https://raw.githubusercontent.com/$repo/$ref/$f" -o "upstream/$f"
done
python3 -I -c 'import json; json.load(open("upstream/policies.json"))'
printf 'Betterfox %s (%s)\nhttps://github.com/%s\n' "$ref" "$commit" "$repo" > upstream/VERSION
cat upstream/VERSION
