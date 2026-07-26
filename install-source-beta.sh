#!/bin/sh
set -eu

MANIFEST_URL=${ZULONG_MANIFEST_URL:-https://raw.githubusercontent.com/ji-yuan-tian-gong/zulong_memory_install/main/source-runtime-manifest.json}
TARGETS=${ZULONG_HOST_TARGETS:-codex}
PLAN_ONLY=0
ARCHIVE_PATH=""
INSTALL_DIR="${HOME}/Library/Application Support/Zulong Memory Source Beta"
DATA_DIR="${HOME}/Library/Application Support/ZulongMemory/data"

while [ $# -gt 0 ]; do
  case "$1" in
    --manifest-url) MANIFEST_URL=$2; shift 2 ;;
    --archive-path) ARCHIVE_PATH=$2; shift 2 ;;
    --install-directory) INSTALL_DIR=$2; shift 2 ;;
    --data-directory) DATA_DIR=$2; shift 2 ;;
    --targets) TARGETS=$2; shift 2 ;;
    --plan-only) PLAN_ONLY=1; shift ;;
    --help|-h) echo "Usage: install-source-beta.sh [--targets codex,claude-code,vscode] [--plan-only]"; exit 0 ;;
    *) echo "Unknown argument: $1" >&2; exit 2 ;;
  esac
done

[ "$(uname -s)" = "Darwin" ] || { echo "This installer only supports macOS." >&2; exit 2; }
command -v curl >/dev/null 2>&1 || { echo "curl is required." >&2; exit 2; }
command -v shasum >/dev/null 2>&1 || { echo "shasum is required." >&2; exit 2; }
command -v unzip >/dev/null 2>&1 || { echo "unzip is required." >&2; exit 2; }

PYTHON=""
for candidate in python3.12 python3; do
  if command -v "$candidate" >/dev/null 2>&1 && "$candidate" -c 'import sys; raise SystemExit(0 if sys.version_info[:2] == (3,12) else 1)' >/dev/null 2>&1; then
    PYTHON=$(command -v "$candidate")
    break
  fi
done
[ -n "$PYTHON" ] || { echo "Python 3.12 is required." >&2; exit 2; }

case "$INSTALL_DIR" in
  ""|"/"|"$HOME"|"$HOME/") echo "Install directory must be a private application directory." >&2; exit 2 ;;
esac
case "$DATA_DIR" in
  "$INSTALL_DIR"|"$INSTALL_DIR"/*) echo "Data directory must not overlap install directory." >&2; exit 2 ;;
esac

TMP=$(mktemp -d "${TMPDIR:-/tmp}/zulong-source.XXXXXX")
trap 'rm -rf "$TMP"' EXIT INT TERM
MANIFEST="$TMP/source-runtime-manifest.json"
case "$MANIFEST_URL" in https://*) ;; *) echo "Only HTTPS URLs are accepted." >&2; exit 2 ;; esac
curl -fsSL --retry 3 "$MANIFEST_URL" -o "$MANIFEST"

META=$($PYTHON - "$MANIFEST" <<'PY'
import json
import pathlib
import sys
payload = json.loads(pathlib.Path(sys.argv[1]).read_text(encoding="utf-8"))
if payload.get("schema") != "zulong_source_runtime_release_v1" or payload.get("published") is not True or payload.get("native") is not False or payload.get("python") != "3.12":
    raise SystemExit("manifest is not a published Python 3.12 source beta")
artifact = payload.get("artifact") or {}
if not str(artifact.get("file_name", "")).endswith(".zip") or len(str(artifact.get("sha256", ""))) != 64 or int(artifact.get("size_bytes") or 0) <= 0:
    raise SystemExit("manifest artifact integrity metadata is incomplete")
print(artifact["file_name"], artifact["sha256"].lower(), artifact["size_bytes"], payload["download_base_url"])
PY
)
set -- $META
NAME=$1
EXPECTED_SHA=$2
EXPECTED_SIZE=$3
BASE_URL=$4
if [ -z "$ARCHIVE_PATH" ]; then
  ARCHIVE_PATH="$TMP/$NAME"
  curl -fsSL --retry 3 "${BASE_URL}${NAME}" -o "$ARCHIVE_PATH"
fi
ACTUAL_SIZE=$(wc -c < "$ARCHIVE_PATH" | tr -d ' ')
ACTUAL_SHA=$(shasum -a 256 "$ARCHIVE_PATH" | awk '{print tolower($1)}')
[ "$ACTUAL_SIZE" = "$EXPECTED_SIZE" ] && [ "$ACTUAL_SHA" = "$EXPECTED_SHA" ] || { echo "source archive integrity check failed" >&2; exit 1; }

if [ "$PLAN_ONLY" = 1 ]; then
  printf '%s\n' "{\"success\":true,\"native\":false,\"python\":\"3.12\",\"archive\":\"$ARCHIVE_PATH\",\"install_directory\":\"$INSTALL_DIR\",\"data_directory\":\"$DATA_DIR\",\"aimami_proxy\":\"disabled\"}"
  exit 0
fi

STAGE="$TMP/stage"
mkdir -p "$STAGE"
unzip -q "$ARCHIVE_PATH" -d "$STAGE"
PAYLOAD=$(find "$STAGE" -mindepth 1 -maxdepth 1 -type d | head -n 1)
[ -n "$PAYLOAD" ] || { echo "archive payload is missing" >&2; exit 1; }
NEW="$TMP/install"
mkdir -p "$(dirname "$INSTALL_DIR")"
cp -R "$PAYLOAD" "$NEW"
"$PYTHON" -m venv "$NEW/.venv"
VENV_PY="$NEW/.venv/bin/python"
"$VENV_PY" -m pip install --require-hashes -r "$NEW/requirements-dev.lock"
"$VENV_PY" -m pip install --no-deps --no-build-isolation "$NEW"

BACKUP=""
if [ -e "$INSTALL_DIR" ]; then
  BACKUP="$INSTALL_DIR.backup.$(date +%s)"
  mv "$INSTALL_DIR" "$BACKUP"
fi
if ! mv "$NEW" "$INSTALL_DIR"; then
  if [ -n "$BACKUP" ] && [ -e "$BACKUP" ]; then mv "$BACKUP" "$INSTALL_DIR" 2>/dev/null || true; fi
  echo "final swap failed; previous installation was restored when available" >&2
  exit 1
fi
VENV_PY="$INSTALL_DIR/.venv/bin/python"

rollback_after_swap() {
  FAILED="$INSTALL_DIR.failed.$(date +%s)"
  if [ -e "$INSTALL_DIR" ]; then mv "$INSTALL_DIR" "$FAILED" 2>/dev/null || true; fi
  if [ -n "$BACKUP" ] && [ -e "$BACKUP" ]; then mv "$BACKUP" "$INSTALL_DIR" 2>/dev/null || true; fi
  echo "final swap failed; previous installation was restored when available" >&2
  exit 1
}

if ! (
  export ZULONG_MEMORY_DATA_DIR="$DATA_DIR" ZULONG_MEMORY_MODEL_ROOT="$INSTALL_DIR/models" ZULONG_MEMORY_PLUGIN_DIR="$INSTALL_DIR"
  "$VENV_PY" -m zulong_memory_mcp.cli runtime install --data-dir "$DATA_DIR" &&
  "$VENV_PY" -m zulong_memory_mcp.cli runtime start --data-dir "$DATA_DIR" &&
  OLD_IFS=$IFS &&
  IFS=',; ' &&
  for target in $TARGETS; do
    [ -n "$target" ] || continue
    "$VENV_PY" -m zulong_memory_mcp.cli host install --target "$target" --data-dir "$DATA_DIR" || exit 1
  done &&
  IFS=$OLD_IFS &&
  "$VENV_PY" -m zulong_memory_mcp.cli doctor --all --data-dir "$DATA_DIR"
); then
  rollback_after_swap
fi

printf '%s\n' "Zulong Memory source-runtime beta installed. AIMAMI proxy remains disabled by default."
