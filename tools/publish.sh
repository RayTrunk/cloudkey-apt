#!/bin/bash
# Adds packages to the repository in PUBLIC_DIR and writes its lists. Afterwards tools/sign.sh signs them, which may
# run on another computer, so that the private key never has to be on the build server. Uploads nothing.
#
#   tools/publish.sh PUBLIC_DIR PACKAGE.deb ...
#
# Needs only apt-utils.
set -euo pipefail

[ $# -ge 2 ] || { sed -n '5p' "$0"; exit 1; }
mkdir -p "$1"
PUBLIC=$(realpath "$1")
shift
POOL=$PUBLIC/pool DIST=dists/trixie
mkdir -p "$POOL"

for deb; do
	name=$(dpkg-deb -f "$deb" Package) arch=$(dpkg-deb -f "$deb" Architecture)
	case $name:$arch in
	cloudkey*:arm64 | cloudkey*:all) ;;
	*) echo "ERROR: $deb does not belong here: $name $arch" >&2; exit 1 ;;
	esac
	target=$POOL/${name}_$(dpkg-deb -f "$deb" Version)_$arch.deb
	# The boxes may have it already, so a published version never changes.
	if [ -e "$target" ]; then
		cmp -s "$deb" "$target" || { echo "ERROR: ${target##*/} is published with other contents, raise the version" >&2; exit 1; }
		continue
	fi
	install -m644 "$deb" "$target"
	echo "added: ${target##*/}"
done

NEW=$(mktemp -d)
trap 'rm -r "$NEW"' EXIT
LIST=main/binary-arm64
mkdir -p "$NEW/$LIST"
(cd "$PUBLIC" && apt-ftparchive --arch arm64 packages pool) > "$NEW/$LIST/Packages"
xz -9k "$NEW/$LIST/Packages"
(cd "$NEW" && apt-ftparchive -o APT::FTPArchive::Release::Origin=cloudkey-linux \
	-o APT::FTPArchive::Release::Label=cloudkey-linux -o APT::FTPArchive::Release::Suite=trixie \
	-o APT::FTPArchive::Release::Codename=trixie -o APT::FTPArchive::Release::Architectures=arm64 \
	-o APT::FTPArchive::Release::Components=main -o APT::FTPArchive::Release::Acquire-By-Hash=yes \
	release .) > "$NEW.release"
mv "$NEW.release" "$NEW/Release"

# The lists by their checksum stay, for boxes that have just read the previous InRelease.
for file in Packages Packages.xz; do
	for sum in 256 512; do	# apt asks for the strongest one
		install -D -m644 "$NEW/$LIST/$file" \
			"$PUBLIC/$DIST/$LIST/by-hash/SHA$sum/$("sha${sum}sum" < "$NEW/$LIST/$file" | cut -d' ' -f1)"
	done
	install -m644 "$NEW/$LIST/$file" "$PUBLIC/$DIST/$LIST/$file"
done
rm -f "$PUBLIC/$DIST/InRelease" "$PUBLIC/$DIST/Release.gpg"	# they belong to the previous lists
install -m644 "$NEW/Release" "$PUBLIC/$DIST/"
# For the first installation, under a name that stays the same.
newest=$(find "$POOL" -name 'cloudkey-archive-keyring_*_all.deb' | sort -V | tail -n 1)
[ -z "$newest" ] || install -m644 "$newest" "$PUBLIC/cloudkey-archive-keyring.deb"
: > "$PUBLIC/.nojekyll"
echo "to be signed: $(grep -c '^Package: ' "$NEW/$LIST/Packages") packages, $(du -sh "$PUBLIC" | cut -f1)"
