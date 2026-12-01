# pyodide-packages-bundle

Wheels of numpy, scipy, pandas, statsmodels and scikit-learn (with all their
dependencies) for [Pyodide](https://pyodide.org), republished as one archive per
Pyodide version in this repo's GitHub Releases.

## Why

The npm package `pyodide` holds only the core: the interpreter and the standard
library. Scientific packages ship in the full distribution `pyodide-<version>.tar.bz2`
(200+ MB) on Pyodide's GitHub Releases, and most of them have no
`pyemscripten` wheels on PyPI. Pyodide's docs ("Working with Bundlers") suggest
copying exactly the `.whl` files you need from that distribution and serving them
next to the core. This repo does that once, in CI, so a closed network that can
reach GitHub Releases gets a small, checked archive instead of the whole
distribution or a public CDN.

## What a release holds

Tag = Pyodide version (for example `314.0.8`). Assets:

- `pyodide-packages-<version>.tar.gz`: the wheels, `SHA256SUMS` and
  `pyodide-lock.json` trimmed to these packages;
- `pyodide-packages-<version>.tar.gz.sha256`: the archive checksum.

Every wheel is checked against the sha256 in the upstream `pyodide-lock.json`
before publishing.

## Use

```bash
V=314.0.8
curl -fsSLO https://github.com/a-simeshin/pyodide-packages-bundle/releases/download/$V/pyodide-packages-$V.tar.gz
curl -fsSLO https://github.com/a-simeshin/pyodide-packages-bundle/releases/download/$V/pyodide-packages-$V.tar.gz.sha256
sha256sum -c pyodide-packages-$V.tar.gz.sha256
mkdir packages && tar -xzf pyodide-packages-$V.tar.gz -C packages
```

Serve `packages/` and pass its URL as `packageBaseUrl` to `loadPyodide`, then
`pyodide.loadPackage(["numpy", "scipy"], { checkIntegrity: true })`. The Pyodide
core must be the same version.

## How it works

`.github/workflows/mirror.yml` runs `scripts/mirror.sh` daily. The script takes
the newest stable Pyodide versions (`KEEP_LAST`, default 3) that have no release
here, downloads the full distribution, resolves the dependency closure with
`scripts/closure.py`, extracts and checks the wheels and publishes the release.

Local dry run (writes `dist/`, publishes nothing):

```bash
DRY_RUN=1 VERSIONS=314.0.8 bash scripts/mirror.sh
```

Other packages: `PACKAGES="numpy matplotlib" bash scripts/mirror.sh`.

Wheels keep their upstream licenses; see each package's metadata.
