#!/sbin/sh
SKIPUNZIP=0

ui_print "***********************************************"
ui_print " Evergo NetHunter RTL8812AU + RTL88x2BU Modules"
ui_print "***********************************************"
ui_print "- Kernel: $(uname -r)"
ui_print "- Installing 88XXau.ko and 88x2bu.ko to /system/vendor/lib/modules/"

set_perm_recursive "$MODPATH" 0 0 0755 0644
set_perm "$MODPATH/service.sh" 0 0 0755
