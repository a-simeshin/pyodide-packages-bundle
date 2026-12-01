#!/usr/bin/env bash
#
# Mirror a subset of Pyodide's packages into this repo's GitHub Releases.
#
# The npm package `pyodide` holds only the core (the interpreter and the standard
# library). Its scientific packages live in the full distribution
# `pyodide-<version>.tar.bz2` on Pyodide's GitHub Releases (200+ MB). Pyodide's docs
# ("Working with Bundlers", option 2) say to take the specific .whl files you need from
# that distribution and serve them beside the core. This script does exactly that for
# each of the newest stable versions without a release here:
#
# 1. downloads pyodide-<version>.tar.bz2 from github.com/pyodide/pyodide/releases;
# 2. reads its pyodide-lock.json and resolves PACKAGES with all their dependencies;
# 3. extracts those wheels and checks each one against the sha256 in the lock file;
# 4. publishes pyodide-packages-<version>.tar.gz (the wheels plus the trimmed lock file)
#    and its .sha256 as a GitHub Release tagged with the version.
#
# Env:
#   PACKAGES    packages to mirror (default: numpy scipy pandas statsmodels scikit-learn)
#   KEEP_LAST   number of newest stable versions to consider (default 3)
#   VERSIONS    explicit space-separated versions instead of the newest ones
#   DRY_RUN     1 builds and checks the archives into ./dist without publishing
#   GH_TOKEN    GitHub token (provided by Actions); required by `gh`
#
set -euo pipefail

UPSTREAM="pyodide/pyodide"
PACKAGES="${PACKAGES:-numpy scipy pandas statsmodels scikit-learn}"
KEEP_LAST="${KEEP_LAST:-3}"
DRY_RUN="${DRY_RUN:-0}"
HERE="$(cd "$(dirname "$0")" && pwd)"
WORKDIR="$(mktemp -d)"
trap 'rm -rf "$WORKDIR"' EXIT

log() { printf '==> %s\n' "$*"; }

# --- discover versions -------------------------------------------------------
# Stable releases only: x.y.z tags, no pre-releases (315.0.0a2 and the like).
if [[ -n "${VERSIONS:-}" ]]; then
  read -r -a TARGETS <<< "$VERSIONS"
else
  mapfile -t TARGETS < <(
    gh release list -R "$UPSTREAM" --limit 100 --exclude-pre-releases --json tagName --jq '.[].tagName' \
      | grep -E '^[0-9]+\.[0-9]+\.[0-9]+$' \
      | sort -t. -k1,1n -k2,2n -k3,3n -u \
      | tail -n "$KEEP_LAST"
  )
fi
log "Candidate versions: ${TARGETS[*]}"

# --- existing releases -------------------------------------------------------
EXISTING=()
if [[ "$DRY_RUN" != 1 ]]; then
  mapfile -t EXISTING < <(gh release list --limit 1000 --json tagName --jq '.[].tagName' || true)
fi
has_release() {
  local v="$1"
  for e in "${EXISTING[@]:-}"; do [[ "$e" == "$v" ]] && return 0; done
  return 1
}

# --- mirror loop -------------------------------------------------------------
created=0
for ver in "${TARGETS[@]}"; do
  if has_release "$ver"; then
    log "$ver already released, skipping"
    continue
  fi

  full="pyodide-$ver.tar.bz2"
  source="https://github.com/$UPSTREAM/releases/download/$ver/$full"
  log "$ver -> $source"
  work="$WORKDIR/$ver"
  mkdir -p "$work/out"
  curl -fsSL -o "$work/$full" "$source"

  # The distribution unpacks into pyodide/; the lock file names every wheel and its hash.
  tar -xjf "$work/$full" -C "$work" pyodide/pyodide-lock.json
  # shellcheck disable=SC2086 # PACKAGES is a word list on purpose.
  ( cd "$work/out" && python3 "$HERE/closure.py" "$work/pyodide/pyodide-lock.json" $PACKAGES > SHA256SUMS )
  mapfile -t FILES < <(awk '{print "pyodide/" $2}' "$work/out/SHA256SUMS")
  log "$ver: ${#FILES[@]} wheels"
  tar -xjf "$work/$full" -C "$work" "${FILES[@]}"
  for file in "${FILES[@]}"; do mv "$work/$file" "$work/out/"; done
  ( cd "$work/out" && sha256sum -c --quiet SHA256SUMS )
  log "$ver: checksums OK against pyodide-lock.json"
  mv "$work/out/lock-subset.json" "$work/out/pyodide-lock.json"

  bundle="pyodide-packages-$ver.tar.gz"
  tar -czf "$work/$bundle" -C "$work/out" .
  ( cd "$work" && sha256sum "$bundle" > "$bundle.sha256" )

  if [[ "$DRY_RUN" == 1 ]]; then
    mkdir -p dist
    cp "$work/$bundle" "$work/$bundle.sha256" dist/
    log "$ver: dry run, wrote dist/$bundle"
  else
    gh release create "$ver" "$work/$bundle" "$work/$bundle.sha256" \
      --title "Pyodide $ver packages" \
      --notes "Wheels of ${PACKAGES// /, } and their dependencies for Pyodide $ver, taken from $source and checked against the sha256 of its pyodide-lock.json.

Files:
$(awk '{print "- " $2}' "$work/out/SHA256SUMS")

The archive also holds SHA256SUMS and pyodide-lock.json trimmed to these packages."
    created=$((created + 1))
  fi
  rm -rf "$work"
done

log "Done. Created $created new release(s)."
