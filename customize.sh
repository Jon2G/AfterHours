#!/system/bin/sh
# Seed persistent config for AfterHours.

ui_print "- AfterHours"

PERSIT_DIR="/data/adb/AfterHours"
mkdir -p "$PERSIT_DIR"

if [ ! -f "$PERSIT_DIR/config" ]; then
    cp "$MODPATH/config.prop" "$PERSIT_DIR/config"
    ui_print "- Seeded config (18:00–07:00, weekdays only)"
fi

# Migrate / ensure keys on upgrade
grep -q '^enabled=' "$PERSIT_DIR/config" 2>/dev/null || echo 'enabled=true' >> "$PERSIT_DIR/config"
grep -q '^freeze_time=' "$PERSIT_DIR/config" 2>/dev/null || echo 'freeze_time=18:00' >> "$PERSIT_DIR/config"
grep -q '^unfreeze_time=' "$PERSIT_DIR/config" 2>/dev/null || echo 'unfreeze_time=07:00' >> "$PERSIT_DIR/config"
grep -q '^weekdays_only=' "$PERSIT_DIR/config" 2>/dev/null || echo 'weekdays_only=true' >> "$PERSIT_DIR/config"
grep -q '^override=' "$PERSIT_DIR/config" 2>/dev/null || echo 'override=none' >> "$PERSIT_DIR/config"

if [ ! -f "$PERSIT_DIR/packages" ]; then
    touch "$PERSIT_DIR/packages"
    ui_print "- Created empty packages list (configure in WebUI)"
fi
[ -f "$PERSIT_DIR/pkg_overrides" ] || touch "$PERSIT_DIR/pkg_overrides"
mkdir -p "$PERSIT_DIR/icons"

ui_print "- Open KernelSU / Magisk WebUI to pick apps and schedule"
ui_print "- Reboot so service.sh starts"
