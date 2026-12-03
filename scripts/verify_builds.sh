#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

MACOS_BUNDLED_CLI="/Applications/Arduino IDE.app/Contents/Resources/app/lib/backend/resources/arduino-cli"

usage() {
  cat <<'EOF'
Usage: ./scripts/verify_builds.sh [--libraries <path>] [-h|--help]

Compile-verify the ETH-IP-24 firmware across all supported Arduino Uno targets
(arduino:avr:uno, arduino:renesas_uno:minima, arduino:renesas_uno:unor4wifi),
plus all sketches in tools/ and prototypes/ against arduino:avr:uno.

Options:
  --libraries <path>  Path to a directory of Arduino libraries (repeatable).
  -h, --help          Show this help message and exit.

Environment:
  ARDUINO_CLI         Explicit path to the arduino-cli binary.
EOF
}

LIB_PATHS=()

while [[ $# -gt 0 ]]; do
  case "$1" in
    --libraries)
      if [[ $# -lt 2 || -z "$2" ]]; then
        echo "Error: --libraries requires a directory path." >&2
        usage >&2
        exit 2
      fi
      LIB_PATHS+=("$2")
      shift 2
      ;;
    --libraries=*)
      lib_val="${1#*=}"
      if [[ -z "$lib_val" ]]; then
        echo "Error: --libraries requires a directory path." >&2
        usage >&2
        exit 2
      fi
      LIB_PATHS+=("$lib_val")
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "Error: unknown option '$1'." >&2
      usage >&2
      exit 2
      ;;
  esac
done

# Resolve arduino-cli binary
resolve_arduino_cli() {
  if [[ -n "${ARDUINO_CLI:-}" ]]; then
    if [[ -x "$ARDUINO_CLI" ]]; then
      printf '%s\n' "$ARDUINO_CLI"
      return 0
    elif command -v "$ARDUINO_CLI" >/dev/null 2>&1; then
      command -v "$ARDUINO_CLI"
      return 0
    else
      echo "Error: ARDUINO_CLI='$ARDUINO_CLI' is not executable or not found." >&2
      return 1
    fi
  fi

  if command -v arduino-cli >/dev/null 2>&1; then
    command -v arduino-cli
    return 0
  fi

  if [[ -x "$MACOS_BUNDLED_CLI" ]]; then
    printf '%s\n' "$MACOS_BUNDLED_CLI"
    return 0
  fi

  echo "Error: arduino-cli not found. Install arduino-cli on PATH, install Arduino IDE, or set ARDUINO_CLI." >&2
  return 1
}

ARDUINO_CLI_BIN="$(resolve_arduino_cli)"

# Validate and canonicalize --libraries paths
LIB_ARGS=()
if [[ ${#LIB_PATHS[@]} -gt 0 ]]; then
  for lib_dir in "${LIB_PATHS[@]}"; do
    if [[ ! -d "$lib_dir" ]]; then
      echo "Error: libraries directory does not exist: $lib_dir" >&2
      exit 1
    fi
    abs_lib_dir="$(cd "$lib_dir" && pwd)"
    LIB_ARGS+=(--libraries "$abs_lib_dir")
  done
fi

# Temporary build directory (always cleaned up on exit)
TMP_BUILD_ROOT="$(mktemp -d "${TMPDIR:-/tmp}/eth-ip-24-verify.XXXXXX")"
cleanup() {
  rm -rf "$TMP_BUILD_ROOT"
}
trap cleanup EXIT INT TERM

# Extract concise flash / RAM usage from arduino-cli output
extract_usage() {
  local log_file="$1"
  awk '
    /Sketch uses [0-9]+ bytes \([0-9]+%\)/ {
      for (i = 1; i <= NF; i++) {
        if ($i == "uses") {
          flash_bytes = $(i + 1)
          flash_pct = $(i + 3)
          gsub(/[()]/, "", flash_pct)
        }
      }
    }
    /Global variables use [0-9]+ bytes \([0-9]+%\)/ {
      for (i = 1; i <= NF; i++) {
        if ($i == "use") {
          ram_bytes = $(i + 1)
          ram_pct = $(i + 3)
          gsub(/[()]/, "", ram_pct)
        }
      }
    }
    END {
      if (flash_bytes != "" && ram_bytes != "") {
        printf "flash: %s B (%s), RAM: %s B (%s)", flash_bytes, flash_pct, ram_bytes, ram_pct
      } else if (flash_bytes != "") {
        printf "flash: %s B (%s)", flash_bytes, flash_pct
      }
    }
  ' "$log_file"
}

TOTAL=0
PASSED=0
FAILED=0
FAILED_TARGETS=()

compile_target() {
  local rel_sketch="$1"
  local fqbn="$2"
  local abs_sketch="${REPO_ROOT}/${rel_sketch}"

  TOTAL=$((TOTAL + 1))
  local build_dir="${TMP_BUILD_ROOT}/build_${TOTAL}"
  local log_file="${TMP_BUILD_ROOT}/log_${TOTAL}.txt"
  mkdir -p "$build_dir"

  local cmd=("$ARDUINO_CLI_BIN" compile --fqbn "$fqbn" --build-path "$build_dir")
  if [[ ${#LIB_ARGS[@]} -gt 0 ]]; then
    cmd+=("${LIB_ARGS[@]}")
  fi
  cmd+=("$abs_sketch")

  if "${cmd[@]}" >"$log_file" 2>&1; then
    PASSED=$((PASSED + 1))
    local usage_str
    usage_str="$(extract_usage "$log_file")"
    if [[ -n "$usage_str" ]]; then
      printf '[PASS] %-34s %-30s %s\n' "$rel_sketch" "($fqbn)" "$usage_str"
    else
      printf '[PASS] %-34s %-30s\n' "$rel_sketch" "($fqbn)"
    fi
  else
    FAILED=$((FAILED + 1))
    FAILED_TARGETS+=("${rel_sketch} (${fqbn})")
    printf '[FAIL] %-34s %-30s\n' "$rel_sketch" "($fqbn)"
    sed 's/^/       /' "$log_file" >&2
  fi
}

CLI_VERSION="$("$ARDUINO_CLI_BIN" version 2>/dev/null | head -n 1 || true)"
echo "Using arduino-cli: ${ARDUINO_CLI_BIN}"
if [[ -n "$CLI_VERSION" ]]; then
  echo "Version:           ${CLI_VERSION}"
fi
if [[ ${#LIB_PATHS[@]} -gt 0 ]]; then
  echo "Libraries:         ${LIB_PATHS[*]}"
fi
echo ""

# 1. Main competition firmware across all 3 Arduino Uno targets
MAIN_SKETCH="firmware/IP24-Skript"
for fqbn in arduino:avr:uno arduino:renesas_uno:minima arduino:renesas_uno:unor4wifi; do
  compile_target "$MAIN_SKETCH" "$fqbn"
done

# 2. Bench & calibration tools (arduino:avr:uno)
shopt -s nullglob
for dir in "${REPO_ROOT}/tools"/*/; do
  sketch_name="$(basename "$dir")"
  compile_target "tools/${sketch_name}" "arduino:avr:uno"
done

# 3. R&D prototypes (arduino:avr:uno)
for dir in "${REPO_ROOT}/prototypes"/*/; do
  sketch_name="$(basename "$dir")"
  compile_target "prototypes/${sketch_name}" "arduino:avr:uno"
done
shopt -u nullglob

echo ""
echo "Summary: ${PASSED}/${TOTAL} passed, ${FAILED} failed."

if [[ "$FAILED" -ne 0 ]]; then
  echo "Failed targets:" >&2
  for target in "${FAILED_TARGETS[@]}"; do
    echo "  - ${target}" >&2
  done
  exit 1
fi
