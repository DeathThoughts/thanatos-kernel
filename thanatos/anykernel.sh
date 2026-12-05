### AnyKernel3 Ramdisk Mod Script
## Thanatos kernel for Galaxy A55 5G (SM-A556E / SM-A556B, a55x)

### AnyKernel setup
# global properties
properties() { '
kernel.string=Thanatos kernel for Galaxy A55 by Hima (@Hima_Simple)
do.devicecheck=1
do.modules=0
do.systemless=0
do.cleanup=1
do.cleanuponabort=0
device.name1=a55x
device.name2=a55xnsxx
device.name3=a55xxx
device.name4=SM-A556E
device.name5=SM-A556B
supported.versions=
supported.patchlevels=
supported.vendorpatchlevels=
'; } # end properties

### AnyKernel install
## boot shell variables
BLOCK=boot;
IS_SLOT_DEVICE=auto;
RAMDISK_COMPRESSION=auto;
PATCH_VBMETA_FLAG=auto;

# import functions/variables and setup patching - see for reference (DO NOT REMOVE)
. tools/ak3-core.sh;

# GKI layout: the kernel lives in boot, the ramdisk in init_boot and vendor_boot.
# Replace only the kernel Image and keep everything else in boot as it is.
split_boot;
flash_boot;
## end boot install
