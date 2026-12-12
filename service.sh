#!/system/bin/sh
# AfterHours late-start service: suspend selected packages inside the freeze window.

MODDIR="${0%/*}"
PERSIT_DIR="/data/adb/AfterHours"
CONFIG_FILE="$PERSIT_DIR/config"
PACKAGES_FILE="$PERSIT_DIR/packages"
OVERRIDES_FILE="$PERSIT_DIR/pkg_overrides"
STATE_FILE="$PERSIT_DIR/state"
STATUS_FILE="$PERSIT_DIR/status"
LOG_FILE="$PERSIT_DIR/service.log"
PID_FILE="$PERSIT_DIR/service.pid"
MODULE_CONFIG="$MODDIR/config.prop"

# Magisk/KSU busybox standalone mode may hide /system/bin — use absolute paths.
export PATH="/system/bin:/system/xbin:/vendor/bin:/data/adb/ksu/bin:$PATH"
CMD="/system/bin/cmd"
PM="/system/bin/pm"
AM="/system/bin/am"
DUMPSYS="/system/bin/dumpsys"

mkdir -p "$PERSIT_DIR"

log() {
    if [ -f "$LOG_FILE" ]; then
        size=$(wc -c <"$LOG_FILE" 2>/dev/null || echo 0)
        [ "$size" -gt 65536 ] && mv "$LOG_FILE" "$LOG_FILE.1" 2>/dev/null
    fi
    echo "[$(date '+%Y-%m-%d %H:%M:%S')] $1" >>"$LOG_FILE"
}

ensure_key() {
    key=$1
    default=$2
    if ! grep -q "^${key}=" "$CONFIG_FILE" 2>/dev/null; then
        echo "${key}=${default}" >>"$CONFIG_FILE"
    fi
}

ensure_config() {
    if [ ! -f "$CONFIG_FILE" ]; then
        if [ -f "$MODULE_CONFIG" ]; then
            cp "$MODULE_CONFIG" "$CONFIG_FILE"
        else
            cat >"$CONFIG_FILE" <<'EOF'
enabled=true
freeze_time=18:00
unfreeze_time=07:00
weekdays_only=true
override=none
EOF
        fi
    fi
    ensure_key enabled true
    ensure_key freeze_time 18:00
    ensure_key unfreeze_time 07:00
    ensure_key weekdays_only true
    ensure_key override none
    [ -f "$PACKAGES_FILE" ] || touch "$PACKAGES_FILE"
    [ -f "$OVERRIDES_FILE" ] || touch "$OVERRIDES_FILE"
}

cfg() {
    sed -n "s/^${1}=//p" "$CONFIG_FILE" 2>/dev/null | tail -n 1
}

# HH:MM → minutes since midnight. Empty/invalid → -1.
to_minutes() {
    t=$1
    case "$t" in
        [0-2][0-9]:[0-5][0-9])
            h=${t%%:*}
            m=${t##*:}
            h=$((10#$h))
            m=$((10#$m))
            echo $((h * 60 + m))
            ;;
        *)
            echo -1
            ;;
    esac
}

is_weekday() {
    d=$(date +%u 2>/dev/null)
    case "$d" in
        [1-5]) return 0 ;;
        *) return 1 ;;
    esac
}

in_freeze_window() {
    freeze_m=$1
    unfreeze_m=$2
    now_m=$3
    if [ "$freeze_m" -lt 0 ] || [ "$unfreeze_m" -lt 0 ] || [ "$now_m" -lt 0 ]; then
        return 1
    fi
    if [ "$freeze_m" -eq "$unfreeze_m" ]; then
        return 0
    fi
    if [ "$freeze_m" -lt "$unfreeze_m" ]; then
        [ "$now_m" -ge "$freeze_m" ] && [ "$now_m" -lt "$unfreeze_m" ]
        return $?
    fi
    [ "$now_m" -ge "$freeze_m" ] || [ "$now_m" -lt "$unfreeze_m" ]
    return $?
}

# Schedule desire ignoring overrides: freeze | thaw
schedule_mode() {
    enabled=$(cfg enabled)
    weekdays_only=$(cfg weekdays_only)
    freeze_time=$(cfg freeze_time)
    unfreeze_time=$(cfg unfreeze_time)

    if [ "$enabled" != "true" ] && [ "$enabled" != "1" ]; then
        echo thaw
        return
    fi
    if [ "$weekdays_only" = "true" ] || [ "$weekdays_only" = "1" ]; then
        if ! is_weekday; then
            echo thaw
            return
        fi
    fi
    freeze_m=$(to_minutes "$freeze_time")
    unfreeze_m=$(to_minutes "$unfreeze_time")
    now_m=$(to_minutes "$(date +%H:%M)")
    if in_freeze_window "$freeze_m" "$unfreeze_m" "$now_m"; then
        echo freeze
    else
        echo thaw
    fi
}

# Per-app override: freeze | thaw | empty (exact package match, not regex)
pkg_override() {
    pkg=$1
    [ -f "$OVERRIDES_FILE" ] || return 0
    while IFS= read -r oline || [ -n "$oline" ]; do
        key=${oline%%=*}
        val=${oline#*=}
        key=$(printf '%s' "$key" | tr -d '\r\n \t')
        val=$(printf '%s' "$val" | tr -d '\r\n \t')
        if [ "$key" = "$pkg" ]; then
            case "$val" in
                freeze|thaw)
                    echo "$val"
                    return
                    ;;
            esac
        fi
    done <"$OVERRIDES_FILE"
}

# Final desire for one package: freeze | thaw
want_for_pkg() {
    pkg=$1
    po=$(pkg_override "$pkg")
    if [ -n "$po" ]; then
        echo "$po"
        return
    fi
    go=$(cfg override)
    [ -z "$go" ] && go=none
    case "$go" in
        force_freeze)
            echo freeze
            return
            ;;
        force_unfreeze)
            echo thaw
            return
            ;;
    esac
    schedule_mode
}

is_blocked() {
    pkg=$1
    case "$pkg" in
        ""|android|com.android.systemui|com.android.settings|com.android.launcher*|com.google.android.apps.nexuslauncher|com.android.phone|com.android.dialer|com.google.android.dialer|com.android.server.telecom|com.android.mms*|com.google.android.apps.messaging|com.android.permissioncontroller|com.google.android.permissioncontroller|com.android.providers.settings|com.android.keychain|com.android.shell|me.weishu.kernelsu*|com.topjohnwu.magisk*|io.github.huskydg.magisk*|com.rifsxd.ksunext*|com.jon2g.afterhours)
            return 0
            ;;
    esac
    return 1
}

pkg_suspended() {
    pkg=$1
    "$DUMPSYS" package "$pkg" </dev/null 2>/dev/null | grep -A2 'User 0:' | grep -q 'suspended=true'
}

force_stop_pkg() {
    pkg=$1
    # Kill resident process; suspend alone leaves RAM users (issue #2 / Teams).
    "$CMD" activity force-stop --user 0 "$pkg" </dev/null 2>/dev/null \
        || "$AM" force-stop --user 0 "$pkg" </dev/null 2>/dev/null \
        || true
}

suspend_pkg() {
    pkg=$1
    if is_blocked "$pkg"; then
        log "skip blocked package $pkg"
        return 1
    fi
    # </dev/null required: while-read on packages steals stdin and breaks binder.
    out=$("$CMD" package suspend --user 0 "$pkg" </dev/null 2>&1)
    rc=$?
    if [ "$rc" -ne 0 ]; then
        out=$("$PM" suspend --user 0 "$pkg" </dev/null 2>&1)
        rc=$?
    fi
    if [ "$rc" -eq 0 ]; then
        # Re-run every apply cycle while frozen so jobs cannot leave a PID.
        force_stop_pkg "$pkg"
        return 0
    fi
    case "$out" in
        *Unknown*package*|*not\ installed*|*No\ such*)
            log "skip missing package $pkg"
            ;;
        *)
            log "suspend failed $pkg rc=$rc out=$out"
            ;;
    esac
    return 1
}

unsuspend_pkg() {
    pkg=$1
    if is_blocked "$pkg"; then
        return 1
    fi
    out=$("$CMD" package unsuspend --user 0 "$pkg" </dev/null 2>&1)
    rc=$?
    if [ "$rc" -ne 0 ]; then
        out=$("$PM" unsuspend --user 0 "$pkg" </dev/null 2>&1)
        rc=$?
    fi
    if [ "$rc" -eq 0 ]; then
        return 0
    fi
    case "$out" in
        *Unknown*package*|*not\ installed*|*No\ such*) return 0 ;;
    esac
    log "unsuspend failed $pkg rc=$rc out=$out"
    return 1
}

# Apply per-package desires; write status + state summary.
apply_all() {
    sched=$(schedule_mode)
    go=$(cfg override)
    [ -z "$go" ] && go=none

    status_tmp="${STATUS_FILE}.tmp"
    {
        echo "schedule=$sched"
        echo "global_override=$go"
        echo "time=$(date '+%Y-%m-%d %H:%M:%S')"
    } >"$status_tmp"

    count=0
    frozen=0
    ok=0
    fingerprint=

    while IFS= read -r line || [ -n "$line" ]; do
        pkg=${line%%#*}
        pkg=$(printf '%s' "$pkg" | tr -d '\r\n \t')
        [ -z "$pkg" ] && continue
        count=$((count + 1))
        want=$(want_for_pkg "$pkg")
        fingerprint="${fingerprint}${pkg}=${want};"
        echo "${pkg}=${want}" >>"$status_tmp"
        if [ "$want" = "freeze" ]; then
            frozen=$((frozen + 1))
            suspend_pkg "$pkg" && ok=$((ok + 1))
        else
            unsuspend_pkg "$pkg" && ok=$((ok + 1))
        fi
    done <"$PACKAGES_FILE"

    mv "$status_tmp" "$STATUS_FILE" 2>/dev/null || cp "$status_tmp" "$STATUS_FILE"
    rm -f "$status_tmp" 2>/dev/null
    echo "schedule=$sched global_override=$go frozen=$frozen/$count applied=$ok time=$(date '+%Y-%m-%d %H:%M:%S')" >"$STATE_FILE"
    echo "$fingerprint"
}

# --- boot ---
i=0
while [ "$(getprop sys.boot_completed)" != "1" ] && [ "$i" -lt 120 ]; do
    sleep 2
    i=$((i + 1))
done
j=0
while [ "$j" -lt 60 ]; do
    if "$PM" path com.android.settings >/dev/null 2>&1; then
        break
    fi
    sleep 2
    j=$((j + 1))
done
sleep 2

ensure_config
echo $$ >"$PID_FILE"
log "service start pid=$$ pm_wait=${j:-0}"

prev_fp=
while true; do
    if [ -f "$MODDIR/disable" ]; then
        sleep 10
        continue
    fi

    ensure_config
    fp=$(apply_all)
    if [ "$fp" != "$prev_fp" ]; then
        log "apply $(cat "$STATE_FILE" 2>/dev/null)"
        prev_fp=$fp
    fi
    sleep 45
done
