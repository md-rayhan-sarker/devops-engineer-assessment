#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat <<'EOF'
Usage: system_health.sh [--json] [--disk PCT] [--cpu PCT] [--mem PCT]
                       [--log FILE] [--help]

Options:
  --json          Append and print one JSON object
  --disk PCT      Warning threshold for mounted filesystem usage (default: 80)
  --cpu PCT       Warning threshold for CPU usage (default: 90)
  --mem PCT       Warning threshold for memory usage (default: 85)
  --log FILE      Health log path (default: health_log.txt)
  --help          Show this help

Exit codes:
  0  Healthy
  1  Warning threshold exceeded
  2  Critical usage (95 percent or higher), invalid arguments, or fatal error
EOF
}

json_output=false
DISK_THRESHOLD=80
CPU_THRESHOLD=90
MEM_THRESHOLD=85
LOG_FILE="health_log.txt"
CRITICAL_THRESHOLD=95

fail_usage() {
  echo "Error: $1" >&2
  usage >&2
  exit 2
}

validate_percent() {
  [[ "$1" =~ ^[0-9]+([.][0-9]+)?$ ]] || return 1
  awk -v value="$1" 'BEGIN { exit !(value >= 0 && value <= 100) }'
}

while (($#)); do
  case "$1" in
    --json) json_output=true ;;
    --disk)
      (($# >= 2)) || fail_usage "--disk requires a value"
      DISK_THRESHOLD="$2"
      shift
      ;;
    --cpu)
      (($# >= 2)) || fail_usage "--cpu requires a value"
      CPU_THRESHOLD="$2"
      shift
      ;;
    --mem)
      (($# >= 2)) || fail_usage "--mem requires a value"
      MEM_THRESHOLD="$2"
      shift
      ;;
    --log)
      (($# >= 2)) || fail_usage "--log requires a value"
      LOG_FILE="$2"
      shift
      ;;
    --help)
      usage
      exit 0
      ;;
    *) fail_usage "unknown option: $1" ;;
  esac
  shift
done

validate_percent "$DISK_THRESHOLD" || fail_usage "invalid disk threshold: $DISK_THRESHOLD"
validate_percent "$CPU_THRESHOLD" || fail_usage "invalid CPU threshold: $CPU_THRESHOLD"
validate_percent "$MEM_THRESHOLD" || fail_usage "invalid memory threshold: $MEM_THRESHOLD"

json_escape() {
  local value="$1"
  value=${value//\\/\\\\}
  value=${value//\"/\\\"}
  value=${value//$'\n'/\\n}
  value=${value//$'\r'/\\r}
  value=${value//$'\t'/\\t}
  printf '%s' "$value"
}

timestamp=$(date -u +'%Y-%m-%dT%H:%M:%SZ')

read -r _ user nice system idle iowait irq softirq steal _guest _guest_nice \
  </proc/stat
cpu_total_one=$((user + nice + system + idle + iowait + irq + softirq + steal))
cpu_idle_one=$((idle + iowait))
sleep 1
read -r _ user nice system idle iowait irq softirq steal _guest _guest_nice \
  </proc/stat
cpu_total_two=$((user + nice + system + idle + iowait + irq + softirq + steal))
cpu_idle_two=$((idle + iowait))
cpu_delta=$((cpu_total_two - cpu_total_one))
idle_delta=$((cpu_idle_two - cpu_idle_one))
if ((cpu_delta > 0)); then
  cpu=$(awk -v used="$((cpu_delta - idle_delta))" -v total="$cpu_delta" 'BEGIN { printf "%.2f", used * 100 / total }')
else
  cpu="0.00"
fi

mem=$(awk '/^MemTotal:/ {total=$2} /^MemAvailable:/ {available=$2} END {if (total > 0) printf "%.2f", (total-available)*100/total; else print "0.00"}' /proc/meminfo)
load=$(uptime | awk -F'load average:' '{gsub(/^[[:space:]]+/, "", $2); print $2}')

mapfile -t disks < <(
  df -P -x tmpfs -x devtmpfs -x squashfs 2>/dev/null |
    awk 'NR > 1 {used=$5; gsub(/%/, "", used); print $6"="used}'
)

top_processes=$(ps -eo comm,rss --sort=-rss | awk 'NR > 1 && NR <= 6 {printf "%s:%skB%s", $1, $2, (NR < 6 ? ", " : "")}')

status=0
messages=()
add_warning() {
  messages+=("[WARNING] $1")
  if ((status < 2)); then
    status=1
  fi
}
add_critical() {
  messages+=("[CRITICAL] $1")
  status=2
}

if awk -v value="$cpu" -v threshold="$CPU_THRESHOLD" 'BEGIN { exit !(value >= threshold) }'; then
  if awk -v value="$cpu" 'BEGIN { exit !(value >= 95) }'; then
    add_critical "CPU usage ${cpu}% exceeds ${CRITICAL_THRESHOLD}%"
  else
    add_warning "CPU usage ${cpu}% exceeds ${CPU_THRESHOLD}%"
  fi
fi

if awk -v value="$mem" -v threshold="$MEM_THRESHOLD" 'BEGIN { exit !(value >= threshold) }'; then
  if awk -v value="$mem" 'BEGIN { exit !(value >= 95) }'; then
    add_critical "Memory usage ${mem}% exceeds ${CRITICAL_THRESHOLD}%"
  else
    add_warning "Memory usage ${mem}% exceeds ${MEM_THRESHOLD}%"
  fi
fi

for disk in "${disks[@]}"; do
  mountpoint=${disk%%=*}
  used=${disk##*=}
  if awk -v value="$used" -v threshold="$DISK_THRESHOLD" 'BEGIN { exit !(value >= threshold) }'; then
    if awk -v value="$used" 'BEGIN { exit !(value >= 95) }'; then
      add_critical "Disk ${mountpoint} usage ${used}% exceeds ${CRITICAL_THRESHOLD}%"
    else
      add_warning "Disk ${mountpoint} usage ${used}% exceeds ${DISK_THRESHOLD}%"
    fi
  fi
done

mkdir -p "$(dirname "$LOG_FILE")"

if [[ "$json_output" == true ]]; then
  disk_json="{"
  disk_separator=""
  for disk in "${disks[@]}"; do
    mountpoint=${disk%%=*}
    used=${disk##*=}
    escaped_mount=$(json_escape "$mountpoint")
    disk_json+="${disk_separator}\"${escaped_mount}\":${used}"
    disk_separator="," 
  done
  disk_json+="}"

  escaped_load=$(json_escape "$load")
  escaped_processes=$(json_escape "$top_processes")
  line=$(printf '{"timestamp":"%s","cpu_percent":%s,"memory_percent":%s,"disk":%s,"load_average":"%s","top_processes":"%s","exit_code":%d}' \
    "$timestamp" "$cpu" "$mem" "$disk_json" "$escaped_load" "$escaped_processes" "$status")
else
  line="${timestamp} CPU=${cpu}% MEM=${mem}% LOAD=${load} DISKS=${disks[*]} TOP_MEMORY=${top_processes}"
fi

printf '%s\n' "$line" >> "$LOG_FILE"

if (( $(stat -c%s "$LOG_FILE" 2>/dev/null || printf '0') > 10485760 )); then
  mv -f "$LOG_FILE" "${LOG_FILE}.1"
fi

printf '%s\n' "${messages[@]:-}"
printf '%s\n' "$line"

exit "$status"
