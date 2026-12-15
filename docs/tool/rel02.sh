#!/usr/bin/env bash
# REL-02: compare the candidate against a baseline revision with alternating
# macOS profile runs of the scroll and interaction harnesses.
#
# Usage, from anywhere inside the repository:
#   docs/tool/rel02.sh [baseline-revision]      (default 74b4d64)
#
# Environment:
#   RUNS=5   measured runs per side (one extra discarded warm-up run is added)
#   OUT=...  output directory (default example/build/rel02, ignored by git)
#
# Do not use the machine while this runs. Keep it on AC power with no other
# apps open, and do not let it sleep. Each side is built once per run.
set -euo pipefail

BASE_REV=${1:-74b4d64}
RUNS=${RUNS:-5}
ROOT=$(git rev-parse --show-toplevel)
OUT=${OUT:-$ROOT/example/build/rel02}
BASE_DIR=$(mktemp -d)/baseline

if [ -n "$(git -C "$ROOT" status --porcelain --untracked-files=no)" ]; then
  echo "warning: tracked files are modified; results are labelled +dirty" >&2
fi

mkdir -p "$OUT" "$BASE_DIR"
git -C "$ROOT" archive "$BASE_REV" | tar -x -C "$BASE_DIR"
(cd "$BASE_DIR/example" && flutter pub get >/dev/null)
(cd "$ROOT/example" && flutter pub get >/dev/null)

{
  echo "baseline: $BASE_REV"
  echo "candidate: $(git -C "$ROOT" rev-parse --short HEAD)"
  echo "started: $(date -u +%Y-%m-%dT%H:%M:%SZ)"
  flutter --version | head -1
  sysctl -n machdep.cpu.brand_string
} >"$OUT/meta.txt"

# drive <side> <checkout> <run-label-suffix>
drive() {
  local side=$1 dir=$2 tag=$3
  local label="rel02_${side}_${tag}"
  echo "== $side run $tag"
  (
    cd "$dir/example"
    rm -f build/scroll_perf.json
    flutter drive --profile -d macos \
      --driver=test_driver/perf_driver.dart \
      --target=integration_test/scroll_perf_test.dart \
      --dart-define=RUN_LABEL="$label" \
      >"$OUT/${side}_scroll_${tag}.log" 2>&1
    cp build/scroll_perf.json "$OUT/${side}_scroll_${tag}.json"
    RUN_LABEL="$label" flutter drive --profile -d macos \
      --driver=test_driver/interaction_driver.dart \
      --target=integration_test/interaction_profile_test.dart \
      --dart-define=RUN_LABEL="$label" \
      >"$OUT/${side}_interaction_${tag}.log" 2>&1
    cp "build/interaction_runs/${label}.json" "$OUT/${side}_interaction_${tag}.json"
  )
}

# Run 0 is a warm-up (discarded). Alternate which side goes first so drift
# does not favour either.
for i in $(seq 0 "$RUNS"); do
  tag=$i
  [ "$i" -eq 0 ] && tag=warmup
  if [ $((i % 2)) -eq 0 ]; then
    drive base "$BASE_DIR" "$tag"
    drive cand "$ROOT" "$tag"
  else
    drive cand "$ROOT" "$tag"
    drive base "$BASE_DIR" "$tag"
  fi
done

cd "$ROOT/example"
for side in base cand; do
  dart tool/summarize_perf_runs.dart "$OUT"/${side}_scroll_[0-9]*.json \
    >"$OUT/${side}_scroll_summary.txt"
  dart tool/summarize_interaction_runs.dart "$OUT"/${side}_interaction_[0-9]*.json \
    >"$OUT/${side}_interaction_summary.txt"
done

echo "done: $OUT"
echo "Send the *_summary.txt files (or tell Claude the directory) to record REL-02."
