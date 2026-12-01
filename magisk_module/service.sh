#!/system/bin/sh
MODDIR="${0%/*}"
MOD_PATH="$MODDIR/system/vendor/lib/modules"

# Wait briefly for USB/system services
sleep 5

for ko in "$MOD_PATH"/*.ko; do
  [ -f "$ko" ] && insmod "$ko" 2>/dev/null || true
done
