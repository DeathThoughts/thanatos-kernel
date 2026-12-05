#!/bin/bash
# Check that a built kernel can load the phone's prebuilt vendor modules.
#
# usage: thanatos/tools/crcgate.sh <out dir> <module dir> [module dir...]
#   <out dir>     kernel build output, e.g. out/ksun (needs Module.symvers)
#   <module dir>  folders with the phone's .ko files (vendor_boot ramdisk,
#                 /vendor_dlkm/lib/modules, /system_dlkm/lib/modules)
#
# For every symbol a module imports, the CRC the module was built with must
# match the CRC the kernel exports. Symbols that another module in the given
# folders exports are skipped. Needs llvm-nm (in the clang toolchain) and
# modprobe (kmod).
#
# Exit code: 0 when there are no CRC mismatches, 1 otherwise.
# "missing" symbols are listed but do not fail the check: check each one by
# hand (a module that does not load on the stock kernel either is fine).
set -u
[ $# -ge 2 ] || { sed -n '2,15p' "$0"; exit 2; }
O=$1; shift
[ -f "$O/Module.symvers" ] || { echo "no $O/Module.symvers: build the kernel first" >&2; exit 2; }
command -v llvm-nm >/dev/null || { echo "llvm-nm not in PATH (add the clang bin folder)" >&2; exit 2; }
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT

awk '$3=="vmlinux"{print $2, $1}' "$O/Module.symvers" | sort > "$T/kcrc"
find "$@" -name '*.ko' | sort > "$T/mods"
[ -s "$T/mods" ] || { echo "no .ko files found in: $*" >&2; exit 2; }

while read -r m; do
  llvm-nm --defined-only "$m" 2>/dev/null | awk '$3 ~ /^__crc_/{sub("__crc_","",$3); print $3}'
done < "$T/mods" | sort -u > "$T/modexports"

while read -r m; do
  modprobe --dump-modversions "$m" 2>/dev/null | while read -r crc sym; do
    printf '%s 0x%08x %s\n' "$sym" "$crc" "$(basename "$m")"
  done
done < "$T/mods" | sort > "$T/need"

join -a1 "$T/need" "$T/kcrc" | awk -v ex="$T/modexports" '
  BEGIN { while ((getline s < ex) > 0) mod[s] = 1 }
  NF == 3 { if (!($1 in mod)) { print "MISSING " $1 " (" $3 ")"; miss++ } next }
  $2 != $4 { print "CRC " $1 " " $3 " want=" $2 " have=" $4; bad++; next }
  { ok++ }
  END { printf "checked=%d ok=%d crc_mismatch=%d missing=%d\n", ok+bad+miss, ok, bad, miss
        exit (bad > 0) }'
rc=$?
echo "modules=$(wc -l < "$T/mods")"
exit $rc
