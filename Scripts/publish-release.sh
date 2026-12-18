#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
./Scripts/check-release-policy.sh
python3 - <<'CHECK_DEVELOPMENT'
import plistlib
from pathlib import Path
info = plistlib.loads(Path('Sources/Resources/Info.plist').read_bytes())
assert not info.get('MacSpacesDevelopmentBuild', False), 'Development builds cannot be published as stable releases.'
CHECK_DEVELOPMENT
[[ -z "$(git status --porcelain)" ]] || { echo 'Commit the final snapshot before publishing.' >&2; exit 1; }
repo=zlichtman/MacSpaces
commit=$(git rev-parse HEAD)
version=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Sources/Resources/Info.plist)
build=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' Sources/Resources/Info.plist)
tag="v$version"
staging=$(mktemp -d)
trap 'hdiutil detach "$staging/mount" >/dev/null 2>&1 || true; rm -rf "$staging"' EXIT

git ls-remote --heads --tags origin > "$staging/refs"
gh api "repos/$repo/releases?per_page=100" > "$staging/releases.json"
gh run list --repo "$repo" --workflow ci.yml --commit "$commit" --limit 20 --json headSha,conclusion > "$staging/ci.json"
python3 - "$staging" "$commit" "$build" "$tag" <<'PY'
import json, os, re, sys
from pathlib import Path
root, commit, build, tag = Path(sys.argv[1]), sys.argv[2], int(sys.argv[3]), sys.argv[4]
refs = dict(line.split()[::-1] for line in (root/'refs').read_text().splitlines())
assert refs.get('refs/heads/main') == commit, 'Publish the commit at the tip of main'
tagged = refs.get(f'refs/tags/{tag}^{{}}', refs.get(f'refs/tags/{tag}'))
assert tagged == commit, f'Push {tag} at the current main commit before publishing'
releases = [release for release in json.loads((root/'releases.json').read_text()) if not release['draft']]
builds = []
for release in releases:
    # Notes edited on github.com come back with CRLF line endings.
    body = (release.get('body') or '').replace('\r\n', '\n')
    markers = re.findall(r'^<!-- macspaces-build:([0-9]+) -->$', body, re.M)
    assert len(markers) == 1, f"Release {release['tag_name']} needs exactly one build marker"
    builds.append(int(markers[0]))
assert not builds or build > max(builds), 'Increment the internal build above every published release'
existing = [release for release in releases if release['tag_name'] == tag]
assert len(existing) <= 1 and not any(release['prerelease'] for release in existing)
(root/'mode').write_text('update' if existing else 'create')
runs = json.loads((root/'ci.json').read_text())
# ship.sh publishes without waiting for CI unless SHIP_WAIT_CI=1; run by hand, this still needs its pass.
if os.environ.get('SHIP_WAIT_CI', '1') == '1':
    assert any(run['headSha'] == commit and run['conclusion'] == 'success' for run in runs), 'CI must pass on the exact commit'
notes = Path('RELEASE_NOTES.md').read_text().rstrip()
assert 'macspaces-build:' not in notes, 'The publisher manages the build marker'
(root/'notes.md').write_text(f'{notes}\n\n<!-- macspaces-build:{build} -->\n')
PY

mkdir "$staging/mount"
hdiutil attach Releases/MacSpaces.dmg -nobrowse -readonly -mountpoint "$staging/mount" >/dev/null
app="$staging/mount/MacSpaces.app"
[[ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$app/Contents/Info.plist")" == "$version" ]]
[[ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$app/Contents/Info.plist")" == "$build" ]]
[[ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$app/Contents/Info.plist")" == dev.opensource.MacSpaces ]]
codesign --verify --deep --strict "$app"
codesign -dv --verbose=4 "$app" 2> "$staging/signature.txt"
grep -qx 'TeamIdentifier=28LJG7MXT3' "$staging/signature.txt"
xcrun stapler validate "$app"
xcrun stapler validate Releases/MacSpaces.dmg
spctl --assess --type execute "$app"
spctl --assess --type open --context context:primary-signature Releases/MacSpaces.dmg
architectures=$(lipo -archs "$app/Contents/MacOS/MacSpaces")
[[ "$architectures" == *arm64* && "$architectures" == *x86_64* ]]
hdiutil detach "$staging/mount" >/dev/null

# Sparkle's appcast, beside the installer on the Latest release (SUFeedURL reads
# releases/latest/download/appcast.xml). generate_appcast and sign_update come with the Sparkle
# package, under SourcePackages/artifacts once it's resolved; they sign with the EdDSA key in this
# Mac's Keychain, whose public half is SUPublicEDKey. Copies from before Sparkle never read it:
# they take MacSpaces.dmg and the build marker, so the first Sparkle release reaches them that way.
sparkle_bin=${MACSPACES_SPARKLE_BIN:-}
if [[ -z "$sparkle_bin" ]]; then
  generate=$(find "$HOME/Library/Caches/MacSpaces-release/SourcePackages/artifacts" "$HOME/Library/Caches/MacSpaces-preflight" \
    -path '*/Sparkle/bin/generate_appcast' -type f 2>/dev/null | head -1)
  [[ -n "$generate" ]] || { echo "Sparkle's generate_appcast wasn't found: resolve the packages (make release) first." >&2; exit 1; }
  sparkle_bin=$(dirname "$generate")
fi
mkdir "$staging/appcast"
cp -p Releases/MacSpaces.dmg "$staging/appcast/MacSpaces.dmg"
python3 - "$staging/appcast/MacSpaces.html" <<'NOTES'
import html, sys
from pathlib import Path
paragraphs = [p.strip() for p in Path('RELEASE_NOTES.md').read_text().split('\n\n') if p.strip()]
Path(sys.argv[1]).write_text(''.join(f'<p>{html.escape(p)}</p>\n' for p in paragraphs))
NOTES
"$sparkle_bin/generate_appcast" \
  --download-url-prefix "https://github.com/$repo/releases/download/$tag/" \
  --embed-release-notes \
  --full-release-notes-url "https://github.com/$repo/releases/tag/$tag" \
  --maximum-deltas 0 \
  "$staging/appcast"
python3 - "$staging/appcast/appcast.xml" "$repo" "$tag" "$version" "$build" > "$staging/edsignature" <<'APPCAST'
import sys, xml.etree.ElementTree as ET
path, repo, tag, version, build = sys.argv[1:]
spk = '{http://www.andymatuschak.org/xml-namespaces/sparkle}'
items = ET.parse(path).getroot().findall('./channel/item')
assert len(items) == 1, f'appcast.xml has {len(items)} items, expected 1'
item = items[0]
enclosure = item.find('enclosure')
assert enclosure.get('url') == f'https://github.com/{repo}/releases/download/{tag}/MacSpaces.dmg', enclosure.get('url')
assert (item.findtext(f'{spk}version') or enclosure.get(f'{spk}version')) == build, 'appcast build'
assert (item.findtext(f'{spk}shortVersionString') or enclosure.get(f'{spk}shortVersionString')) == version, 'appcast version'
assert item.findtext(f'{spk}minimumSystemVersion') == '13.0', 'appcast minimum macOS'
signature = enclosure.get(f'{spk}edSignature')
assert signature, 'appcast.xml is not signed'
print(signature)
APPCAST
"$sparkle_bin/sign_update" --verify Releases/MacSpaces.dmg "$(cat "$staging/edsignature")"
# The feed itself isn't signed: generate_appcast signs it only when an update sets
# SURequireSignedFeed, which MacSpaces doesn't. Sparkle checks the installer's EdDSA signature
# (verified above) and its code signature before installing.

if [[ "$(cat "$staging/mode")" == update ]]; then
  gh release upload "$tag" Releases/MacSpaces.dmg "$staging/appcast/appcast.xml" --repo "$repo" --clobber
  gh release edit "$tag" --repo "$repo" --title "MacSpaces $version" --notes-file "$staging/notes.md" --latest
else
  gh release create "$tag" Releases/MacSpaces.dmg "$staging/appcast/appcast.xml" --repo "$repo" --title "MacSpaces $version" \
    --notes-file "$staging/notes.md" --verify-tag --latest
fi
expected_digest="sha256:$(shasum -a 256 Releases/MacSpaces.dmg | awk '{print $1}')"
actual_digest=$(gh api "repos/$repo/releases/tags/$tag" --jq '.assets[] | select(.name == "MacSpaces.dmg") | .digest')
[[ "$actual_digest" == "$expected_digest" ]] || { echo 'Published installer checksum differs.' >&2; exit 1; }
gh api "repos/$repo/releases/tags/$tag" --jq '.assets[].name' | grep -qx appcast.xml || { echo 'appcast.xml is missing from the release.' >&2; exit 1; }
echo "Published MacSpaces $version (build $build)."
