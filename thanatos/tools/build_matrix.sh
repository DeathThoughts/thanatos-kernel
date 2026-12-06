#!/usr/bin/env bash
# Build one isolated Thanatos variant. Run from a disposable checkout only.
set -euo pipefail
cd "$(git rev-parse --show-toplevel)"
root=${1:?root variant required}
mode=${2:?SELinux mode required}
[[ "$mode" == enforcing || "$mode" == permissive ]]
case "$root" in
  ksun|vanilla)
    git submodule update --init --recursive KernelSU-Next
    root_repo=KernelSU-Next/KernelSU-Next
    root_sha=$(git -C KernelSU-Next rev-parse HEAD)
    ;;
  kernelsu|sukisu|bakasu)
    case "$root" in
      kernelsu) root_repo=tiann/KernelSU; root_sha=3435170b47730b49f13ef7523db479bb6ea727d0 ;;
      sukisu) root_repo=SukiSU-Nova/SukiSU-Nova; root_sha=1439545f12bffe0263690ba862139b70ee5f20cf ;;
      bakasu) root_repo=Baka-SU/BakaSU; root_sha=8b98ae9133db451b18069e162fd888742f7d2dd3 ;;
    esac
    # Keep upstream history and tags for the root framework's version generation.
    test ! -e .thanatos-root
    git clone --no-checkout "https://github.com/$root_repo.git" .thanatos-root
    git -C .thanatos-root checkout --detach "$root_sha"
    git -C .thanatos-root submodule update --init --recursive
    test -L drivers/kernelsu
    ln -sfn ../.thanatos-root/kernel drivers/kernelsu
    ;;
  *) echo "Unknown root variant: $root" >&2; exit 2 ;;
esac
test -f drivers/kernelsu/Kconfig
test -f drivers/kernelsu/Makefile

export ARCH=arm64 LLVM=1 LLVM_IAS=1 TARGET_SOC=s5e8845
export KBUILD_BUILD_USER=Hima KBUILD_BUILD_HOST=Thanatos
out="$PWD/out/matrix-$root-$mode"
dist="$PWD/dist"
mkdir -p "$out" "$dist"
mk=(make "O=$out" ARCH=arm64 LLVM=1 LLVM_IAS=1 TARGET_SOC=s5e8845 "CC=ccache clang")
"${mk[@]}" a55x_defconfig thanatos.config
cfg=(scripts/config --file "$out/.config")
"${cfg[@]}" --enable SECURITY_SELINUX --enable SECURITY_SELINUX_DEVELOP
if [[ "$root" == vanilla ]]; then
    "${cfg[@]}" --disable KSU
else
    "${cfg[@]}" --enable KSU --disable KSU_DEBUG
    if [[ "$root" == bakasu ]]; then
        "${cfg[@]}" --enable KSU_TRACEPOINT_HOOK
    fi
fi

# Preserve the normal Android-controlled enforcing boot behavior in the
# enforcing variants. The existing ALWAYS_PERMISSIVE option also blocks
# runtime transitions to enforcing, but hooks.c needs to start permissive
# even if an enforcing=1 boot parameter is supplied.
"${cfg[@]}" --disable SECURITY_SELINUX_ALWAYS_ENFORCE
if [[ "$mode" == permissive ]]; then
    "${cfg[@]}" --enable SECURITY_SELINUX_ALWAYS_PERMISSIVE
    python3 - <<'PY'
from pathlib import Path
p = Path("security/selinux/hooks.c")
s = p.read_text()
old = "\tenforcing_set(&selinux_state, selinux_enforcing_boot);"
assert s.count(old) == 1, "SELinux init changed: review permissive boot patch"
s = s.replace(old, "#ifdef CONFIG_SECURITY_SELINUX_ALWAYS_PERMISSIVE\n\tselinux_enforcing_boot = 0;\n#endif\n" + old)
p.write_text(s)
PY
else
    "${cfg[@]}" --disable SECURITY_SELINUX_ALWAYS_PERMISSIVE
fi
"${mk[@]}" olddefconfig
grep -qx 'CONFIG_SECURITY_SELINUX=y' "$out/.config"
grep -qx 'CONFIG_SECURITY_SELINUX_DEVELOP=y' "$out/.config"
if [[ "$mode" == permissive ]]; then
    grep -qx 'CONFIG_SECURITY_SELINUX_ALWAYS_PERMISSIVE=y' "$out/.config"
else
    grep -qx '# CONFIG_SECURITY_SELINUX_ALWAYS_PERMISSIVE is not set' "$out/.config"
fi
if [[ "$root" == vanilla ]]; then
    grep -qx '# CONFIG_KSU is not set' "$out/.config"
else
    grep -qx 'CONFIG_KSU=y' "$out/.config"
fi
grep -qx 'CONFIG_MODVERSIONS=y' "$out/.config"
"${mk[@]}" -j"$(nproc)" LOCALVERSION=
img="$out/arch/arm64/boot/Image"
test -s "$img"
test -s "$out/Module.symvers"
# Real stock vendor modules are required for a meaningful CRC gate.
gate=NOT_RUN_NO_STOCK_MODULES
if [[ -d thanatos/vendor-modules ]] && [[ -n "$(find thanatos/vendor-modules -name '*.ko' -print -quit)" ]]; then
    bash thanatos/tools/crcgate.sh "$out" thanatos/vendor-modules | tee "$dist/crcgate.txt"
    gate=CRC_CHECKED_REVIEW_MISSING_SYMBOLS
fi
# Reuse Hima's installer; do not package bootloader, dtbo or vendor_boot.
ak_sha=41f04bdb4ee30a44e429c2c1131d5e8bb32b15f1
stage=$(mktemp -d)
trap 'rm -rf "$stage"' EXIT
git clone --no-checkout https://github.com/osm0sis/AnyKernel3.git "$stage"
git -C "$stage" checkout --detach "$ak_sha"
rm -rf "$stage/.git" "$stage/.github" "$stage/README.md"
cp thanatos/anykernel.sh "$stage/anykernel.sh"
cp "$img" "$stage/Image"
version=$(git rev-parse --short HEAD)
name="Thanatos-A55-$root-$mode-$version-EXPERIMENTAL"
(cd "$stage" && zip -q -r -1 "$dist/$name.zip" .)
unzip -tq "$dist/$name.zip"
unzip -p "$dist/$name.zip" Image | cmp - "$img"
cp "$out/.config" "$dist/kernel.config"
cp "$out/Module.symvers" "$dist/Module.symvers"
{
    echo "kernel_commit=$(git rev-parse HEAD)"
    echo "root=$root"
    echo "root_repository=$root_repo"
    echo "root_source_commit=$root_sha"
    echo "selinux=$mode"
    echo "anykernel_commit=$ak_sha"
    echo "crc_gate=$gate"
    echo "device_boot_test=NOT_RUN"
    echo "status=EXPERIMENTAL_DO_NOT_AUTO_PUBLISH"
    clang --version
} > "$dist/build-info.txt"
(cd "$dist" && sha256sum "$name.zip" > SHA256SUMS)
ccache --show-stats
