#!/usr/bin/env bats

bats_require_minimum_version 1.5.0
load helpers

# What a build leaves behind, with the values that Yocto 6.0 writes.
make_image() {
  DEPLOY="$BUILD/tmp/deploy/images/qemux86-64"
  mkdir -p "$DEPLOY"
  echo kernel >"$DEPLOY/bzImage-1"
  echo rootfs >"$DEPLOY/image.ext4"
  zstd --quiet --rm "$DEPLOY/image.ext4" -o "$DEPLOY/core-image-sato-qemux86-64.rootfs.ext4.zst"
  cat >"$DEPLOY/core-image-sato-qemux86-64.rootfs.qemuboot.conf" <<CONF
[config_bsp]
image_link_name = core-image-sato-qemux86-64.rootfs
kernel_imagetype = bzImage
qb_cpu = -cpu Skylake-Client -machine q35,i8042=off
qb_cpu_kvm = -cpu Skylake-Client -machine q35,i8042=off
qb_default_fstype = ext4.zst
qb_default_kernel = bzImage-1
qb_kernel_cmdline_append = oprofile.timer=1 swiotlb=0
qb_opt_append = -usb -device usb-tablet
qb_smp = -smp 4
qb_system_name = qemu-system-x86_64
serial_consoles = 115200;ttyS0 115200;ttyS1
CONF
  stub qemu-system-x86_64 'printf "%s\n" "$@" >"$CALLS/qemu"'
  configure QEMU_ENABLE_KVM=false
}

@test "starts QEMU the way the image asks for" {
  make_image
  "$SCRIPTS/qemu_run.sh"
  called qemu Skylake-Client
  called qemu q35,i8042=off
  called qemu usb-tablet
  called qemu "$DEPLOY/bzImage-1"
  called qemu "root=/dev/vda rw ip=dhcp oprofile.timer=1 swiotlb=0"
  called qemu "user,id=net0,hostfwd=tcp:127.0.0.1:2222-:22"
  run ! called qemu -nographic
  run ! called qemu -enable-kvm
}

@test "unpacks the root filesystem once per build" {
  make_image
  unpacked="$DEPLOY/qemu-core-image-sato-qemux86-64.rootfs.ext4"
  "$SCRIPTS/qemu_run.sh"
  called qemu "file=$unpacked,format=raw,if=virtio"
  [ "$(cat "$unpacked")" = rootfs ]

  echo "changed in the VM" >"$unpacked"
  "$SCRIPTS/qemu_run.sh"
  [ "$(cat "$unpacked")" = "changed in the VM" ]

  touch -d '1 hour ago' "$unpacked"
  "$SCRIPTS/qemu_run.sh"
  [ "$(cat "$unpacked")" = rootfs ]
}

@test "starts an image that is not compressed" {
  make_image
  sed -i 's/ext4.zst/ext4/' "$DEPLOY"/*.qemuboot.conf
  echo plain >"$DEPLOY/core-image-sato-qemux86-64.rootfs.ext4"
  "$SCRIPTS/qemu_run.sh"
  called qemu "file=$DEPLOY/core-image-sato-qemux86-64.rootfs.ext4,format=raw,if=virtio"
}

@test "finds the kernel by its type when the file has no name for it" {
  make_image
  ln -s bzImage-1 "$DEPLOY/bzImage"
  sed -i 's/^qb_default_kernel = .*/qb_default_kernel = ${@bb.utils.contains("A", "1", "bzImage-${B}.bin", "bzImage", d)}/' "$DEPLOY"/*.qemuboot.conf
  "$SCRIPTS/qemu_run.sh"
  called qemu "$DEPLOY/bzImage"
}

@test "uses the drive that the machine asks for" {
  make_image
  echo 'qb_rootfs_opt = -drive id=disk0,file=@ROOTFS@,if=none -device virtio-blk-pci,drive=disk0' >>"$(echo "$DEPLOY"/*.qemuboot.conf)"
  "$SCRIPTS/qemu_run.sh"
  called qemu "id=disk0,file=$DEPLOY/qemu-core-image-sato-qemux86-64.rootfs.ext4,if=none"
  called qemu virtio-blk-pci,drive=disk0
}

@test "headless mode uses the serial console of the machine" {
  make_image
  sed -i 's/ttyS0/ttyAMA0/' "$DEPLOY"/*.qemuboot.conf
  configure QEMU_GRAPHIC_MODE=false QEMU_SSH_PORT= 'QEMU_EXTRA_ARGS=(-snapshot)'
  "$SCRIPTS/qemu_run.sh"
  called qemu -nographic
  called qemu -snapshot
  called qemu user,id=net0
  grep -q 'console=ttyAMA0$' "$CALLS/qemu"
}

@test "says that KVM is missing only when it is required" {
  make_image
  stub uname 'echo another-architecture'
  configure QEMU_ENABLE_KVM=auto
  run "$SCRIPTS/qemu_run.sh"
  [ "$status" -eq 0 ]
  [[ "$output" == *"will be slow"* ]]
  configure QEMU_ENABLE_KVM=true
  run "$SCRIPTS/qemu_run.sh"
  fails_with "KVM is not available"
}

@test "is started after a build" {
  make_image
  configure RUN_QEMU_AFTER_BUILD=true
  "$SCRIPTS/yocto_build.sh"
  [ -e "$CALLS/qemu" ]
}

@test "says what is missing" {
  run "$SCRIPTS/qemu_run.sh"
  fails_with "Directory does not exist"
  make_image
  run "$SCRIPTS/qemu_run.sh" "$DEPLOY" core-image-minimal
  fails_with "No core-image-minimal for qemux86-64"
  rm "$DEPLOY/bzImage-1"
  run "$SCRIPTS/qemu_run.sh"
  fails_with "Kernel not found"
}
