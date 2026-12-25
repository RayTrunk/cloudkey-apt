#!/bin/bash
# Builds the packages with the tools of the boxes, ffmpeg/mpv and the public signing key into WORK_DIR/debs.
#
#   tools/build-packages.sh WORK_DIR PROJECTS_DIR MEDIA_ARCHIVE
#
# PROJECTS_DIR contains the git repositories of the boxes. MEDIA_ARCHIVE is cloudkey-media-arm64.tar.gz of the X96H
# project. Needs no root.
set -euo pipefail

[ $# = 3 ] || { sed -n '4p' "$0"; exit 1; }
mkdir -p "$1/debs"
WORK=$(realpath "$1") PROJECTS=$(realpath "$2") MEDIA=$(realpath "$3")
SRC=$(realpath "$(dirname "$0")/..")
URL=$(sed -n 's/^URIs: //p' "$SRC/data/cloudkey.sources")
MEDIA_VERSION=0.40.0-2	# version of mpv; raise the last number for every new build
KEYRING_VERSION=1	# raise it when the key or the files in data/ change

control() {	# NAME VERSION ARCHITECTURE SECTION, then further fields and the description from stdin
	mkdir -p "$PKG/DEBIAN"
	{
		printf 'Package: %s\nVersion: %s\nArchitecture: %s\nSection: %s\nPriority: optional\n' "$1" "$2" "$3" "$4"
		echo 'Maintainer: RayTrunk <186974450+RayTrunk@users.noreply.github.com>'
		echo "Installed-Size: $(du -sk --exclude=DEBIAN "$PKG" | cut -f1)"
		cat
	} > "$PKG/DEBIAN/control"
}
field() { sed -n "s/^$1: //p" "$PKG/DEBIAN/control"; }
pack() {
	local out
	out=$WORK/debs/$(field Package)_$(field Version)_$(field Architecture).deb
	# The same contents give the same file.
	find "$PKG" -exec touch -h -d "@$SOURCE_DATE_EPOCH" {} +
	dpkg-deb --root-owner-group --build "$PKG" "$out.part" > /dev/null
	# A version that has been published must never change.
	if [ -e "$out" ] && ! cmp -s "$out" "$out.part"; then
		rm "$out.part"
		echo "ERROR: ${out##*/} exists with other contents, raise the version" >&2
		exit 1
	fi
	mv "$out.part" "$out"
	echo "${out##*/}"
}
new() { PKG=$WORK/pkg/$1; [ ! -d "$PKG" ] || rm -r "$PKG"; mkdir -p "$PKG"; }

tools() {	# DIRECTORY BOARD COMPATIBLE NAME [SERVICE], a service that only this box has
	local git=(git -c safe.directory='*' -C "$PROJECTS/$1") overlay version file
	new "cloudkey-tools-$2"
	[ -z "$("${git[@]}" status --porcelain -- rootfs/overlay)" ] || { echo "ERROR: $1 has uncommitted changes" >&2; exit 1; }
	version=1.$("${git[@]}" rev-list --count HEAD -- rootfs/overlay)
	export SOURCE_DATE_EPOCH
	SOURCE_DATE_EPOCH=$("${git[@]}" log -1 --format=%ct -- rootfs/overlay)
	overlay=$WORK/overlay-$2
	[ ! -d "$overlay" ] || rm -r "$overlay"
	mkdir -p "$overlay"
	"${git[@]}" archive HEAD:rootfs/overlay | tar -x -C "$overlay"
	# Not the first start, which has to be over before packages can be installed.
	for file in "$overlay"/usr/local/sbin/cloudkey-* "$overlay"/etc/systemd/system/cloudkey-*.service; do
		case $file in *-firstboot* | *-setup*) continue ;; esac
		install -D -m644 "$file" "$PKG/${file#"$overlay/"}"
	done
	chmod 755 "$PKG"/usr/local/sbin/*
	install -D -m644 "$PROJECTS/$1/LICENSE" "$PKG/usr/share/doc/cloudkey-tools-$2/copyright"
	control "cloudkey-tools-$2" "$version" all admin <<-END
		Depends: bash, whiptail
		Provides: cloudkey-tools
		Conflicts: cloudkey-tools
		Replaces: cloudkey-tools
		Homepage: $("${git[@]}" remote get-url origin | sed 's/\.git$//')
		Description: Tools for the TV box $4 with Debian
		 The cloudkey-* commands for settings, WiFi, Bluetooth and more, as in the
		 image of the project. The kernel is not part of this package, it is
		 updated with cloudkey-update.
	END
	local units="cloudkey-display cloudkey-audio"
	sed "s/@COMPATIBLE@/$3/; s/@NAME@/$4/; s/$units/&${5:+ $5}/" "$SRC/data/tools.preinst" > "$PKG/DEBIAN/preinst"
	sed "s/$units/&${5:+ $5}/" "$SRC/data/tools.postinst" > "$PKG/DEBIAN/postinst"
	sed "s/$units/&${5:+ $5}/" "$SRC/data/tools.postrm" > "$PKG/DEBIAN/postrm"
	chmod 755 "$PKG"/DEBIAN/p*
	pack
}
tools X96H x96h x96,x96h X96H
tools BUZZTVESSENTIALE2 essentiale2 buzztv,essential-e2 "BuzzTV Essential E2"
tools X88PRO13 x88pro13 hugsun,x88pro13 "X88 Pro 13"
tools X88PRO-S905W2 x88pro-s905w2 x88,x88pro-s905w2 "X88 PRO (S905W2)" cloudkey-decoder

new cloudkey-mpv
if tar -tzf "$MEDIA" | grep -v '^opt/cloudkey-media/'; then echo "ERROR: unexpected files in $MEDIA" >&2; exit 1; fi
tar -xzf "$MEDIA" -C "$PKG"
export SOURCE_DATE_EPOCH
SOURCE_DATE_EPOCH=$(find "$PKG" -type f -printf '%Ts\n' | sort -n | tail -1)
control cloudkey-mpv "$MEDIA_VERSION" arm64 video <<-END
	Depends: $(sed -n 's/^Recommends: //p' "$PROJECTS/cloudkey-media/tools/build-deb.sh")
	Homepage: https://github.com/RayTrunk/cloudkey-linux-x96H
	Description: ffmpeg and mpv with hardware video decoding for TV boxes
	 Built with the V4L2 request API for the video decoders of Allwinner and
	 Rockchip. Installed in /opt/cloudkey-media, beside ffmpeg and mpv of Debian.
END
pack

new cloudkey-archive-keyring
mkdir -p "$PKG/usr/share/keyrings"
install -D -m644 "$SRC/data/cloudkey.sources" "$PKG/etc/apt/sources.list.d/cloudkey.sources"
install -D -m644 "$SRC/data/cloudkey-archive-keyring.pgp" "$PKG/usr/share/keyrings/cloudkey-archive-keyring.pgp"
install -D -m644 "$SRC/data/cloudkey.pref" "$PKG/etc/apt/preferences.d/cloudkey.pref"
install -D -m644 "$SRC/LICENSE" "$PKG/usr/share/doc/cloudkey-archive-keyring/copyright"
SOURCE_DATE_EPOCH=$(date -u -d "2026-12-23 +$KEYRING_VERSION days" +%s)
control cloudkey-archive-keyring "$KEYRING_VERSION" all admin <<-END
	Homepage: https://github.com/RayTrunk/cloudkey-apt
	Description: Key and address of the cloudkey-linux package repository
	 Adds $URL to the sources of apt.
	 Only packages whose names begin with cloudkey are taken from there.
END
printf '/etc/apt/sources.list.d/cloudkey.sources\n/etc/apt/preferences.d/cloudkey.pref\n' > "$PKG/DEBIAN/conffiles"
pack
