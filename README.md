# Package repository for cloudkey-linux TV boxes

An apt repository for Debian 13 "trixie" (arm64) with the tools of the cloudkey-linux projects. **The kernel is not part
of it**, it still comes with the releases of the box (`cloudkey-update`).

| Package | Contents |
|---|---|
| `cloudkey-media` | TV interface: live TV, YouTube, radio, news and weather |
| `cloudkey-mpv` | ffmpeg and mpv with hardware video decoding, in `/opt/cloudkey-media` |
| `cloudkey-tools-x88pro13` | `cloudkey-*` commands for the [X88 Pro 13](https://github.com/RayTrunk/cloudkey-linux-x88PRO13) |
| `cloudkey-tools-essentiale2` | the same for the [BuzzTV Essential E2](https://github.com/RayTrunk/cloudkey-linux-buzztvEssentialE2); not in the repository yet |
| `cloudkey-tools-x96h` | the same for the [X96H](https://github.com/RayTrunk/cloudkey-linux-x96H) |
| `cloudkey-splash` | logo while the box starts |
| `cloudkey-archive-keyring` | address and signing key of this repository |

The commands differ between the boxes. A tools package refuses to be installed on another box.

## Use on a box

The newest images of the X96H and the X88 Pro 13 already know this repository; there the first two commands are not needed.

```sh
curl -fLO https://raytrunk.github.io/cloudkey-apt/cloudkey-archive-keyring.deb
sudo apt install ./cloudkey-archive-keyring.deb
sudo apt update
sudo apt install cloudkey-media cloudkey-mpv cloudkey-tools-x88pro13   # the tools of your box
```

After that `sudo apt update && sudo apt full-upgrade` updates everything. To go back to an earlier version:

```sh
apt list -a cloudkey-media
sudo apt install --allow-downgrades cloudkey-media=VERSION
```

apt takes only packages whose names begin with `cloudkey` from here, so the repository cannot replace one of Debian.

## Publish a new version

Building needs Debian 13 with `apt-utils` and `git`, no root. Signing only needs `gpg` and also runs in the Git Bash of
Windows, so the private key does not have to be on the build server.

```sh
tools/build-packages.sh work .. ../X96H/image/cloudkey-media-arm64.tar.gz
../cloudkey-rootfs/splash/build-deb.sh work/debs
tools/publish.sh public work/debs/*.deb ../cloudkey-media/dist/cloudkey-media_VERSION_arm64.deb
tools/sign.sh public
```

`build-packages.sh` takes the committed state of the projects beside this one, `publish.sh` adds the packages to `public/`
and `sign.sh` signs the lists with the key that belongs to `data/cloudkey-archive-keyring.pgp`. Nothing is uploaded. A published version
never changes; the scripts stop if a package has other contents under the same version. Test a new version on a box
before it is uploaded.

## License

The scripts are under the [MIT license](LICENSE). The packages keep the licenses of their projects.
