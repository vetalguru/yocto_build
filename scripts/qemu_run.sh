#!/usr/bin/env bash
#
# Boot the built image in QEMU. The options that depend on the machine come from
# the qemuboot.conf file that the Yocto build puts next to the image.

set -euo pipefail

# shellcheck source=lib.sh
source "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/lib.sh"

IMAGE_DIR="${1:-$DEPLOY_DIR}"
IMAGE="${2:-$YOCTO_IMAGE}"

[ -d "$IMAGE_DIR" ] || die "Directory does not exist: $IMAGE_DIR
Usage: $0 [directory with images] [image name]"

BOOT_CONF=""
for candidate in "$IMAGE_DIR/$IMAGE-$YOCTO_MACHINE"{.rootfs,}.qemuboot.conf; do
  if [ -f "$candidate" ]; then
    BOOT_CONF="$candidate"
    break
  fi
done
[ -n "$BOOT_CONF" ] || die "No $IMAGE for $YOCTO_MACHINE in $IMAGE_DIR that QEMU can start."

boot_conf() {
  sed -n "s/^$1 = //p" "$BOOT_CONF"
}

QEMU_BIN="$(boot_conf qb_system_name)"
command -v "$QEMU_BIN" >/dev/null || die "Missing required tool: $QEMU_BIN"

# Without an initramfs qb_default_kernel can hold a BitBake expression in place
# of a name. runqemu then takes the kernel by its type, and so does this.
KERNEL="$IMAGE_DIR/$(boot_conf qb_default_kernel)"
[ -f "$KERNEL" ] || KERNEL="$IMAGE_DIR/$(boot_conf kernel_imagetype)"
ROOTFS="$IMAGE_DIR/$(boot_conf image_link_name).$(boot_conf qb_default_fstype)"
[ -f "$KERNEL" ] || die "Kernel not found: $KERNEL"
[ -f "$ROOTFS" ] || die "Root filesystem not found: $ROOTFS"

# Yocto 6.0 compresses the root filesystem. Boot an unpacked copy and keep it,
# with whatever was changed in the VM, until there is a newer build.
if [[ "$ROOTFS" == *.zst ]]; then
  command -v zstd >/dev/null || die "Missing required tool: zstd"
  UNPACKED="$IMAGE_DIR/qemu-$(basename "${ROOTFS%.zst}")"
  SOURCE="$(readlink -f "$ROOTFS")"
  if [ ! -f "$UNPACKED" ] || [ "$SOURCE" -nt "$UNPACKED" ]; then
    echo "📦 Unpacking $(basename "$ROOTFS")..."
    zstd --decompress --quiet --force --sparse "$SOURCE" -o "$UNPACKED.partial"
    mv "$UNPACKED.partial" "$UNPACKED"
    touch "$UNPACKED"
  fi
  ROOTFS="$UNPACKED"
fi

#######################################
# KVM works only if the guest has the architecture of the host

USE_KVM="false"
if [ "$QEMU_ENABLE_KVM" != "false" ]; then
  if [ "$QEMU_BIN" = "qemu-system-$(uname -m)" ] && [ -r /dev/kvm ] && [ -w /dev/kvm ]; then
    USE_KVM="true"
  elif [ "$QEMU_ENABLE_KVM" = "true" ]; then
    die "KVM is not available. Check /dev/kvm and that you are in the kvm group, or set QEMU_ENABLE_KVM=\"auto\"."
  else
    echo "ℹ️ KVM is not available, the VM will be slow."
  fi
fi

#######################################
# Command line

# These values hold several options each.
read -ra MACHINE_ARGS <<<"$(boot_conf qb_machine) $(boot_conf qb_smp) $(boot_conf qb_rng) $(boot_conf qb_opt_append)"
if [ "$USE_KVM" = "true" ]; then
  read -ra CPU_ARGS <<<"$(boot_conf qb_cpu_kvm)"
  CPU_ARGS+=(-enable-kvm)
else
  read -ra CPU_ARGS <<<"$(boot_conf qb_cpu)"
fi

ROOT_DRIVE="$(boot_conf qb_rootfs_opt)"
if [ -n "$ROOT_DRIVE" ]; then
  read -ra DRIVE_ARGS <<<"$ROOT_DRIVE"
  DRIVE_ARGS=("${DRIVE_ARGS[@]/@ROOTFS@/$ROOTFS}")
else
  DRIVE_ARGS=(-drive "file=$ROOTFS,format=raw,if=virtio")
fi

NETDEV="user,id=net0"
if [ -n "$QEMU_SSH_PORT" ]; then
  NETDEV+=",hostfwd=tcp:127.0.0.1:$QEMU_SSH_PORT-:22"
fi

KERNEL_ROOT="$(boot_conf qb_kernel_root)"
KERNEL_ARGS="root=${KERNEL_ROOT:-/dev/vda} rw ip=dhcp $(boot_conf qb_kernel_cmdline_append)"

if [ "$QEMU_GRAPHIC_MODE" = "true" ]; then
  read -ra DISPLAY_ARGS <<<"$(boot_conf qb_graphics)"
  DISPLAY_ARGS+=(-serial mon:stdio)
else
  DISPLAY_ARGS=(-nographic)
  # serial_consoles looks like "115200;ttyS0 115200;ttyS1"
  read -r console _ <<<"$(boot_conf serial_consoles)"
  KERNEL_ARGS+=" console=${console#*;}"
fi

echo "🚀 Starting $(basename "$ROOTFS") in $QEMU_BIN"
if [ -n "$QEMU_SSH_PORT" ]; then
  echo "   If the image has an SSH server: ssh -p $QEMU_SSH_PORT root@localhost"
fi
exec "$QEMU_BIN" \
  -m "$QEMU_MEMORY" \
  "${MACHINE_ARGS[@]}" \
  "${CPU_ARGS[@]}" \
  -kernel "$KERNEL" \
  -append "$KERNEL_ARGS" \
  "${DRIVE_ARGS[@]}" \
  -netdev "$NETDEV" -device virtio-net-pci,netdev=net0 \
  "${DISPLAY_ARGS[@]}" \
  "${QEMU_EXTRA_ARGS[@]}"
