#!/bin/bash
# Build the Thanatos kernel.
# usage: ./build_thanatos.sh [ksun|vanilla]   (default ksun)
#   ksun     KernelSU Next built in (SUSFS is loaded as a module by ksud)
#   vanilla  no root
# Needs an Android clang in PATH or CLANG_DIR (tested: AOSP clang-r547379, clang 20).
set -e
V=${1:-ksun}
cd "$(dirname "$0")"
[ -n "$CLANG_DIR" ] && export PATH="$CLANG_DIR/bin:$PATH"
command -v clang >/dev/null || { echo "clang not found: set CLANG_DIR" >&2; exit 1; }
export ARCH=arm64 LLVM=1 LLVM_IAS=1
export KBUILD_BUILD_USER=${KBUILD_BUILD_USER:-Hima} KBUILD_BUILD_HOST=${KBUILD_BUILD_HOST:-Thanatos}
[ -f KernelSU-Next/kernel/Kconfig ] || git submodule update --init KernelSU-Next
case "$V" in
  ksun)    FR="ksu.config thanatos.config" ;;
  vanilla) FR="thanatos.config vanilla.config" ;;
  *) echo "unknown variant $V" >&2; exit 1 ;;
esac
O=out/$V
make O=$O a55x_defconfig $FR
make O=$O LOCALVERSION= -j"$(nproc)"
echo "Image: $O/arch/arm64/boot/Image"
