#!/bin/bash
# Signs the lists that tools/publish.sh wrote, and checks the result with the public key in data/. Uploads nothing.
#
#   tools/sign.sh PUBLIC_DIR
#
# Needs only gpg, so it also runs in the Git Bash of Windows. gpg asks for the password of the key.
set -euo pipefail

[ $# = 1 ] || { sed -n '4p' "$0"; exit 1; }
KEYRING=$(cd "$(dirname "$0")/../data" && pwd)/cloudkey-archive-keyring.pgp
cd "$1/dists/trixie"
KEY=$(gpg --show-keys --with-colons "$KEYRING" | awk -F: '$1 == "fpr" { print $10; exit }')

# Only sign lists and packages that arrived unchanged.
check() {	# FILE SHA256
	[ "$(sha256sum < "$1" | cut -d' ' -f1)" = "$2" ] || { echo "ERROR: wrong checksum: $1" >&2; exit 1; }
}
lists=$(awk '/^SHA256:/ { on = 1; next } /^[^ ]/ { on = 0 } on && $3 != "Release" { print $3, $1 }' Release)
grep -q '^main/binary-arm64/Packages ' <<< "$lists" || { echo "ERROR: no package list in Release" >&2; exit 1; }
while read -r file sum; do check "$file" "$sum"; done <<< "$lists"
packages=$(awk '$1 == "Filename:" { file = $2 } $1 == "SHA256:" { sum = $2 }
	/^$/ && file { print file, sum; file = "" } END { if (file) print file, sum }' main/binary-arm64/Packages)
while read -r file sum; do check "../../$file" "$sum"; done <<< "$packages"
awk '$1 == "Package:" { p = $2 } $1 == "Version:" { print "  " p, $2 }' main/binary-arm64/Packages

rm -f InRelease.new Release.gpg.new
gpg --local-user "$KEY" --digest-algo SHA512 --clearsign --output InRelease.new Release
gpg --local-user "$KEY" --digest-algo SHA512 --armor --detach-sign --output Release.gpg.new Release
gpgv --keyring "$KEYRING" InRelease.new 2> /dev/null && gpgv --keyring "$KEYRING" Release.gpg.new Release 2> /dev/null ||
	{ echo "ERROR: the signature does not match $KEYRING" >&2; exit 1; }
mv InRelease.new InRelease
mv Release.gpg.new Release.gpg
echo "signed: $(wc -l <<< "$packages") packages with $KEY"
