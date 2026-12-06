#!/bin/bash
set -euo pipefail
[[ $EUID == 0 ]] || { echo 'Run as root (sudo) on an ARM64 Linux host or GitHub Actions ARM runner.'; exit 1; }
[[ $(uname -m) == aarch64 ]] || { echo 'ARM64 Linux required for this builder. Use the included GitHub Actions workflow from Windows.'; exit 1; }
kit=$(cd "$(dirname "$0")" && pwd)
base=${1:-}; output=${2:-$PWD/kepyur-zero3w.img.xz}
[[ -n $base && -f $base ]] || { echo 'Usage: sudo ./build-image.sh Armbian-radxa-zero3-minimal.img.xz output.img.xz';exit 1; }
[[ $output = /* ]] || output="$PWD/$output"
[[ $output = *.img.xz && ! -e $output ]] || { echo 'Choose a new output.img.xz path';exit 1; }
work=$(mktemp -d); loop=; root=$work/root; mkdir -p "$root"
cleanup(){ set +e; for p in dev/pts dev proc sys; do mountpoint -q "$root/$p" && umount -R "$root/$p";done; mountpoint -q "$root" && umount "$root"; [[ -n $loop ]] && losetup -d "$loop"; rm -rf "$work"; }
trap cleanup EXIT
case "$base" in *.xz) xz -dc -- "$base" > "$work/disk.img";; *.img) cp -- "$base" "$work/disk.img";; *) echo 'Expected raw .img or .img.xz';exit 1;;esac
# Preserve all Rockchip bootloader sectors and extend the last root partition.
truncate -s +5G "$work/disk.img"
loop=$(losetup --find --show --partscan "$work/disk.img")
if [[ $(lsblk -dn -o PTTYPE "$loop") == gpt ]]; then sgdisk -e "$loop"; fi
udevadm settle
mapfile -t parts < <(lsblk -lnpo NAME,TYPE "$loop" | awk '$2=="part"{print $1}')
[[ ${#parts[@]} -eq 1 ]] || { echo 'This recipe requires the standard single-partition Armbian image; refusing unexpected layout';exit 1; }
part=${parts[0]}; num=$(lsblk -no PARTN "$part"|tr -d ' ')
[[ $(blkid -s TYPE -o value "$part") == ext4 ]] || { echo 'Root must be ext4';exit 1; }
parted -s "$loop" resizepart "$num" 100%
partprobe "$loop"; udevadm settle
set +e;e2fsck -fy "$part"; rc=$?;set -e; [[ $rc -le 1 ]] || exit "$rc"
resize2fs "$part"
mount "$part" "$root"
grep -qi 'radxa-zero3' "$root/etc/armbian-release" || { echo 'Not an Armbian Radxa ZERO 3 image';exit 1; }
mkdir -p "$root/tmp/vrx-kit"
cp "$kit"/{vrx.cpp,usb-prepare.py,kepyur-vrx.service,customize.sh} "$root/tmp/vrx-kit/"
# Temporary DNS and policy preventing package daemons from starting inside chroot.
cp -a "$root/etc/resolv.conf" "$work/resolv.conf"; rm "$root/etc/resolv.conf"; cp -L /etc/resolv.conf "$root/etc/resolv.conf"
if [[ -e $root/usr/sbin/policy-rc.d ]];then cp -a "$root/usr/sbin/policy-rc.d" "$work/policy-rc.d";fi
printf '#!/bin/sh\nexit 101\n' > "$root/usr/sbin/policy-rc.d";chmod +x "$root/usr/sbin/policy-rc.d"
mount --bind /dev "$root/dev";mount --bind /dev/pts "$root/dev/pts";mount -t proc proc "$root/proc";mount --bind /sys "$root/sys"
chroot "$root" /usr/bin/env KEPYUR_REF="${KEPYUR_REF:-}" BUILD_JOBS="${BUILD_JOBS:-2}" /bin/bash /tmp/vrx-kit/customize.sh
rm "$root/etc/resolv.conf";cp -a "$work/resolv.conf" "$root/etc/resolv.conf"
rm "$root/usr/sbin/policy-rc.d"; if [[ -e $work/policy-rc.d ]];then cp -a "$work/policy-rc.d" "$root/usr/sbin/policy-rc.d";fi
rm -rf "$root/tmp/vrx-kit"
# Reset instance identity and remove SSH host keys for image cloning; disable remote login by default.
truncate -s0 "$root/etc/machine-id";rm -f "$root/etc/ssh/ssh_host_"*;systemctl --root="$root" disable ssh.service 2>/dev/null || true
# Lock root password (no default password exposed); offline recovery by mounting SD.
chroot "$root" passwd -l root
sync
for p in dev/pts dev proc sys; do umount "$root/$p";done
umount "$root";losetup -d "$loop";loop=
xz -T2 -3 -c "$work/disk.img" > "$output.partial";mv "$output.partial" "$output"
sha256sum "$output" > "$output.sha256"
echo "Built $output (not hardware-tested)"
