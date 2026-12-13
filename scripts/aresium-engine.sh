#!/bin/bash
# Build the pinned source in isolation. Refresh the dashboard and timing pairs together.
set -euo pipefail
cd "$(dirname "$0")/.."
repo="$PWD"
app="$repo/Aresium/Aresium/Engine"
tests="$repo/Aresium/AresiumTests/Engine"
revision=$(cat "$app/engine-version.txt")
[[ "$revision" =~ ^[0-9a-f]{40}$ ]] || { echo "Set the public engine commit first." >&2; exit 1; }
mkdir -p build
work=$(mktemp -d "$repo/build/engine.XXXXXX")
trap 'rm -rf "$work"' EXIT
aresium="$work/source"
remote=https://github.com/carlsenares-dev/aresium
git init -q "$aresium"
(
  cd "$aresium"
  git fetch -q --depth=1 "$remote" "$revision"
  git checkout -q --detach FETCH_HEAD
  test "$(git rev-parse HEAD)" = "$revision"
  npm ci --no-audit --no-fund
  npm run engine
  git diff --exit-code HEAD
)
# Invalidate the notice before replacing any outputs. Install it last.
rm -f "$app/aresium-engine-licence.txt"
cp "$aresium/dist/aresium-engine.js" "$app/aresium-engine.js"
{
  printf 'Aresium engine (aresium-engine.js)\nCopyright 2026 Ares Empire\n'
  printf 'License: GNU Affero General Public License v3.0 only (AGPL-3.0-only)\n'
  printf '%s/commit/%s\n\n' "$remote" "$revision"
  cat "$aresium/LICENSE"
} > "$work/notice"
# The licence notice of the brand names in the shop list: the copyright line, what it covers, then the licence's text.
node -e '
const nsi = JSON.parse(require("fs").readFileSync(process.argv[1], "utf8")).nsi;
const [copyright, ...licence] = nsi.licenceText;
const about = `Aresium sorts payments with brand names from the ${nsi.name} (${nsi.homepage}), version ${nsi.version}, `
  + `under the ${nsi.licence} licence:`;
require("fs").writeFileSync(process.argv[2], [copyright, about, ...licence].join("\n\n") + "\n");
' "$aresium/src/engine/sorting/shops.de.json" "$app/name-suggestion-index-licence.txt"

# The licences of the outside packages in the bundle: what it is and where it comes from, then its own licence file.
# A package that left the bundle loses its file. The file name is `BundledLicence.enginePackageFile`'s: "@scope/name"
# becomes "@scope+name", which no other npm name can be ("@" and "+" are not allowed in unscoped names); a file written
# twice stops the script all the same, so no notice is ever replaced by another.
rm -f "$app"/engine-package-*.txt
for output in engine-licences.json dashboard.sample-source.json dashboard.sample-expected.json \
              timing-source-5000.json timing-vr-5000.csv; do
  cp "$aresium/dist/$output" "$tests/$output"
done
# Keep the iPhone parser cases together with their own expected results.
# The engine repository runs its readers against different files.
node -e '
const fs = require("fs"), path = require("path");
for (const p of JSON.parse(fs.readFileSync(process.argv[1], "utf8"))) {
  const about = `Aresium includes ${p.name} ${p.version} (${p.homepage}) under the ${p.licence} licence:`;
  const file = "engine-package-" + p.name.replace("/", "+") + ".txt";
  fs.writeFileSync(path.join(process.argv[2], file), [about, p.text].join("\n\n") + "\n", { flag: "wx" });
}
' "$aresium/dist/engine-licences.json" "$app"



cp "$aresium/data/local-places/de.places.bin.gz" "$app/de.places.bin.gz"
node - "$aresium/data/local-places" "$app/local-places-licence.txt" <<'JS'
const fs = require('node:fs');
const path = require('node:path');
const zlib = require('node:zlib');
const root = process.argv[2];
const data = zlib.gunzipSync(fs.readFileSync(path.join(root, 'de.places.bin.gz')));
const offsets = data.readUInt32LE(76); // Header word 19: metadata offsets.
const blob = data.readUInt32LE(80);
const meta = Array.from({length: 3}, (_, i) => data.toString('utf8',
  blob + data.readUInt32LE(offsets + i * 4), blob + data.readUInt32LE(offsets + (i + 1) * 4)));
fs.writeFileSync(process.argv[3], [
  '© OpenStreetMap contributors',
  'Local places for sorting on this iPhone. Open Database License (ODbL) 1.0.',
  'https://www.openstreetmap.org/copyright',
  'https://opendatacommons.org/licenses/odbl/1-0/',
  'Download the database: https://aresium.de/osm/local-places-de.places.bin.gz',
  `Data date: ${meta[0]}`, `Source and licence: ${meta[2]}`,
  'Packed database built from the Germany extract.',
].join('\n\n') + '\n');
JS

mv "$work/notice" "$app/aresium-engine-licence.txt"
