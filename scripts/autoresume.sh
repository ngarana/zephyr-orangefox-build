#!/usr/bin/env bash
# Keeps the fox-sync4 container going:
#  - restarts it after a failure once the network is back
#  - restarts it if it is running but stalled (see STALL_MIN below)
# Stops by itself once the sync finishes with SYNC_EXIT=0.
W=/home/arch/archlinux/android-tools/zephyr-build
LOG="$W/autoresume.log"
OBJ="$W/work/fox_14.1/.repo/project-objects"
STALL_MIN=10        # minutes with (almost) no network and no disk growth => stalled
MIN_BYTES=$((5*1024*1024))   # "almost no": less than 5 MB in the window
CHECK_SEC=60
log() { echo "$(date '+%F %T') $*" >> "$LOG"; }

rx_bytes() { docker exec fox-sync4 sh -c "grep eth0 /proc/net/dev" 2>/dev/null | awk '{print $2}'; }
obj_bytes() { du -sb "$OBJ" 2>/dev/null | cut -f1; }

log "watcher started (stall window ${STALL_MIN} min)"
last_rx=""; last_obj=""; last_t=0

while true; do
  if docker ps --format '{{.Names}}' | grep -qx fox-sync4; then
    now=$(date +%s)
    if [ "$last_t" -eq 0 ]; then
      last_rx=$(rx_bytes); last_obj=$(obj_bytes); last_t=$now
    elif [ $((now - last_t)) -ge $((STALL_MIN*60)) ]; then
      rx=$(rx_bytes); ob=$(obj_bytes)
      if [ -n "$rx" ] && [ -n "$last_rx" ]; then
        d_rx=$((rx - last_rx)); d_ob=$((ob - last_obj))
        # rx counter resets on a restart, so a negative delta means a fresh container: not a stall
        if [ "$d_rx" -ge 0 ] && [ "$d_rx" -lt "$MIN_BYTES" ] && [ "$d_ob" -lt "$MIN_BYTES" ]; then
          log "STALL: ${d_rx} B received, ${d_ob} B written in $(( (now-last_t)/60 )) min -> restarting"
          docker stop -t 30 fox-sync4 >/dev/null 2>&1
          "$W/scripts/resume_sync.sh" >> "$LOG" 2>&1
          last_t=0
          sleep "$CHECK_SEC"; continue
        fi
      fi
      last_rx=$rx; last_obj=$ob; last_t=$now
    fi
    sleep "$CHECK_SEC"; continue
  fi

  last_t=0
  if docker logs fox-sync4 2>&1 | tail -n 3 | grep -q 'SYNC_EXIT=0'; then
    log "sync finished with SYNC_EXIT=0, watcher exiting"; exit 0
  fi
  if curl -s -o /dev/null -m 10 https://mirrors.tuna.tsinghua.edu.cn/ && curl -s -o /dev/null -m 10 https://github.com/; then
    log "container down and network up, resuming"
    "$W/scripts/resume_sync.sh" >> "$LOG" 2>&1
  else
    log "container down, network still down, waiting"
  fi
  sleep "$CHECK_SEC"
done
