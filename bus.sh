
#!/usr/bin/env bash
# Linux-friendly usbreset helper for Realtek RTL devices
# Usage: ./bus.sh [--dry-run] [--device-name 'Realtek ...']

#!/usr/bin/env bash

# Linux-friendly usbreset helper for Realtek RTL devices
# Emits a JSON array to stdout; informational messages go to stderr.

set -euo pipefail

DRY_RUN=0
NAME_PATTERN='Realtek Semiconductor Corp. RTL'

usage() {
  cat <<'USAGE' >&2
Usage: bus.sh [--dry-run] [--device-name 'pattern']

Find matching USB devices via lsusb and run the bundled ./usbreset on each.
--dry-run, -n   : Do not call usbreset; mark results as dry-run
--device-name,-d: Pattern passed to grep to match device lines (default is Realtek)
--help, -h      : Show this help
USAGE
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --dry-run|-n)
      DRY_RUN=1; shift;;
    --device-name|-d)
      shift; NAME_PATTERN="$1"; shift;;
    --help|-h)
      usage; exit 0;;
    *)
      echo "Unknown arg: $1" >&2; usage; exit 2;;
  esac
done

ensure_lsusb() {
  if ! command -v lsusb >/dev/null 2>&1; then
    echo "Error: lsusb not found. Install usbutils (Debian/Ubuntu: apt install usbutils)." >&2
    exit 3
  fi
}

find_usbreset() {
  USBRESET='./usbreset'
  if [[ ! -x "$USBRESET" ]] && command -v usbreset >/dev/null 2>&1; then
    USBRESET="$(command -v usbreset)"
  fi
  if [[ ! -x "$USBRESET" ]]; then
    echo "Warning: usbreset not found or not executable. Actions will be marked failed/skipped." >&2
  fi
}

# JSON escaping helper (best-effort)
json_escape() {
  printf '%s' "$1" | awk '{ gsub(/\\/,"\\\\"); gsub(/\"/,"\\\""); gsub(/\r/,"\\r"); gsub(/\n/,"\\n"); gsub(/\t/,"\\t"); printf "%s", $0 }'
}

get_targets() {
  # Fields: bus, dev (no ':'), vendor:product, full device name
  mapfile -t TARGETS < <(lsusb | grep -- "$NAME_PATTERN" | awk '{ name=""; for(i=7;i<=NF;i++) name = name (i>7 ? " " : "") $i; printf "%s\t%s\t%s\t%s\n", $2, substr($4,1,length($4)-1), $6, name }')
}

get_serial() {
  local path="$1" bus="$2" dev="$3"
  local sn=""
  if command -v udevadm >/dev/null 2>&1; then
    sn=$(udevadm info -q property -n "$path" 2>/dev/null | awk -F= '/^ID_SERIAL_SHORT=/{print $2; exit} /^ID_SERIAL=/{print $2}') || true
    [[ -n "$sn" ]] && { printf '%s' "$sn"; return; }
  fi
  for d in /sys/bus/usb/devices/*; do
    if [[ -f "$d/busnum" && -f "$d/devnum" ]]; then
      b=$(cat "$d/busnum" 2>/dev/null || echo)
      dn=$(cat "$d/devnum" 2>/dev/null || echo)
      if [[ -n "$b" && -n "$dn" ]]; then
        if ((10#$b == 10#$bus && 10#$dn == 10#$dev)); then
          if [[ -f "$d/serial" ]]; then
            sn=$(cat "$d/serial" 2>/dev/null || echo)
            [[ -n "$sn" ]] && { printf '%s' "$sn"; return; }
          fi
        fi
      fi
    fi
  done
  printf ''
}

process_target() {
  local entry="$1"
  IFS=$'\t' read -r bus dev vp name <<< "$entry"
  local lsusb_name="$name"
  local pathshort="$bus/$dev"
  local vendor="unknown" product="unknown"
  if [[ -n "$vp" && "$vp" == *":"* ]]; then
    IFS=':' read -r vendor product <<< "$vp"
  fi

  local path="/dev/bus/usb/$bus/$dev"
  local serial
  serial=$(get_serial "$path" "$bus" "$dev")

  if [[ -z "$serial" ]]; then
    if [[ "$name" =~ ^(.*?)[_[:space:]-]*([[:alnum:]-]+)$ ]]; then
      left="${BASH_REMATCH[1]}"; parsed="${BASH_REMATCH[2]}"
      [[ -n "$left" ]] && { name="$left"; serial="$parsed"; }
    fi
  else
    if [[ "$name" == *"$serial" ]]; then
      name=${name%$serial}
      name=$(echo "$name" | sed 's/[_[:space:]-]*$//')
    fi
  fi
  [[ -z "$serial" ]] && serial="unknown"

  local result
  if [[ $DRY_RUN -eq 1 ]]; then
    result="dry-run"
  else
    if [[ -x "$USBRESET" ]]; then
      out=$(sudo "$USBRESET" "$path" 2>&1) || rc=$?
      rc=${rc:-0}
      if [[ $rc -ne 0 ]]; then
        result="failed"
      else
        if printf '%s' "$out" | grep -q -i 'reset successful\|resetting usb device'; then
          result="success"
        else
          result="check machine"
        fi
      fi
    else
      result="usbreset not available"
    fi
  fi

  # compute serial numeric suffix
  serial_num=$(printf '%s' "$serial" | sed -n 's/.*[^0-9]\([0-9]\+\)$/\1/p')
  if [[ -z "$serial_num" ]]; then
    if printf '%s' "$serial" | grep -qE '^[0-9]+$'; then serial_num="$serial"; else serial_num="unknown"; fi
  fi

  # type: last two words of original lsusb name
  type_field=$(printf '%s' "$lsusb_name" | awk '{n=NF; if(n>=2) print $(n-1) " " $n; else print $0}')

  # build JSON object (name,type,vendor:product,serial,result,path)
  etype=$(json_escape "$type_field")
  evendorprod=$(json_escape "$vendor:$product")
  esn=$(json_escape "$serial_num")
  eresult=$(json_escape "$result")
  epathshort=$(json_escape "$pathshort")

  printf -v obj '{"result":"%s","serial":"%s","type":"%s","vendor":"%s","path":"%s"}' "$eresult" "$esn" "$etype" "$evendorprod" "$epathshort"
  ITEMS+=("$obj")
}

print_json_array() {
  printf '%s' '['
  local first=1
  for o in "${ITEMS[@]}"; do
    if [[ $first -eq 1 ]]; then first=0; else printf '%s' ','; fi
    printf '%s' "$o"
  done
  printf '%s\n' ']'
}

main() {
  ensure_lsusb
  find_usbreset
  echo "Searching for devices matching: '$NAME_PATTERN'" >&2
  get_targets
  if [[ ${#TARGETS[@]} -eq 0 ]]; then echo "No matching devices found." >&2; exit 0; fi
  ITEMS=()
  for t in "${TARGETS[@]}"; do process_target "$t"; done
  print_json_array
}

main "$@"