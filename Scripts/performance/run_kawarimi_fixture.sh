#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
export KAWARIMI_PERF="${KAWARIMI_PERF:-1}"
PRESET="${PRESET:-small}"
FORMAT="${FORMAT:-yaml}"
# GNU mktemp rejects a -t prefix with no X's; a trailing XXXXXX works on BSD and GNU.
_tmp="${TMPDIR:-/tmp}"
FIXTURE_DIR="${FIXTURE_DIR:-$(mktemp -d "${_tmp%/}/kawarimi-perf-fixture.XXXXXX")}"
OUT_DIR="${OUT_DIR:-$(mktemp -d "${_tmp%/}/kawarimi-perf-out.XXXXXX")}"

cleanup() {
  if [[ "${KEEP_FIXTURE:-}" != "1" ]]; then
    rm -rf "$FIXTURE_DIR" "$OUT_DIR"
  fi
}
trap cleanup EXIT

if [[ "${KEEP_FIXTURE:-}" == "1" ]]; then
  python3 "$ROOT/Scripts/performance/generate_openapi_fixture.py" \
    --preset "$PRESET" \
    --format "$FORMAT" \
    "$FIXTURE_DIR"
else
  python3 "$ROOT/Scripts/performance/generate_openapi_fixture.py" \
    --preset "$PRESET" \
    --format "$FORMAT" \
    "$FIXTURE_DIR" >/dev/null
fi

if [[ "$FORMAT" == "yaml" || "$FORMAT" == "both" ]]; then
  SPEC="$FIXTURE_DIR/openapi.yaml"
elif [[ "$FORMAT" == "json" ]]; then
  SPEC="$FIXTURE_DIR/openapi.json"
else
  echo "unsupported FORMAT=$FORMAT" >&2
  exit 2
fi

mkdir -p "$OUT_DIR"
(cd "$ROOT" && swift run --quiet Kawarimi "$SPEC" "$OUT_DIR")
