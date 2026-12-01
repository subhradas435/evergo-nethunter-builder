### AnyKernel3 Ramdisk Mod Script
## osm0sis @ xda-developers

properties() { '
kernel.string=Kali NetHunter Kernel for evergo (MT6833 / 4.14.186)
do.devicecheck=1
do.modules=0
do.systemless=0
do.cleanup=1
do.cleanuponabort=0
device.name1=evergo
device.name2=everpal
device.name3=evergreen
device.name4=opal
supported.versions=11 - 14
supported.patchlevels=
supported.vendorpatchlevels=
'; }

### AnyKernel setup
BLOCK=/dev/block/by-name/boot;
IS_SLOT_DEVICE=1;
RAMDISK_COMPRESSION=auto;
PATCH_VBMETA_FLAG=auto;

### AnyKernel methods (DO NOT CHANGE)
. tools/ak3-core.sh;

### AnyKernel install
dump_boot;

# Copy RTL .ko modules to /sdcard/NetHunter-evergo-modules for easy manual insmod if needed
if [ -d "$home/rtl_modules" ] && [ -d /sdcard ]; then
  ui_print "- Copying RTL AU/BU .ko modules to /sdcard/NetHunter-evergo-modules/";
  mkdir -p /sdcard/NetHunter-evergo-modules;
  cp -f "$home"/rtl_modules/*.ko /sdcard/NetHunter-evergo-modules/ 2>/dev/null || true;
fi;

# Also stage modules into NetHunter chroot module dir if present
if [ -d "$home/rtl_modules" ] && [ -d /data/local/nhsystem ]; then
  ui_print "- Staging RTL AU/BU .ko modules to /data/local/nhsystem/modules/";
  mkdir -p /data/local/nhsystem/modules;
  cp -f "$home"/rtl_modules/*.ko /data/local/nhsystem/modules/ 2>/dev/null || true;
fi;

write_boot;
## end install
