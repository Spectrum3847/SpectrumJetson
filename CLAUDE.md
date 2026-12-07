# SpectrumJetson: notes for coding agents

Jetson Orin Nano Super AprilTag coprocessor for FRC 3847/8515: the native detectors, the Jetson's setup,
and the tests. The 2027 PhotonVision app is the fork `Spectrum3847/photonvision`, branch `spectrum-2027`.
`README.md` is the current state; `docs/TECHNICAL.md` is the dated reference (older sections describe
JetPack 6). Docs with a **Historical** banner are records, not instructions.

Current setup: **NAPA (CPU) is the primary tag detector**, the GPU detector is the fallback, and far
search is off. The newest fork work is on `sc/mjpeg-napa`, not yet merged into `spectrum-2027`.

## Map
- `config.env`: team settings the scripts source (TEAM_NUMBER, L4T_VERSION, ...).
- `scripts/host/`: run on the x86 laptop (BSP, flash, backup/restore, `setup-jetson.sh`).
  `03-build-photonvision-fork.sh` builds the **2026** jar (4143 fork + `patches/photonvision-*`).
- `scripts/jetson/`: run on the Jetson, numbered in install order; `install.sh` runs them all.
- `detector/`: GPU detector JNI (971/bos), far search, NVJPG, stream decoder, TensorRT YOLO.
  `detector/napa/`: NAPA CPU detector wrapper (`napa_far.cc`) and its JNI.
- `third_party/napa/`: vendored NAPA v0.5.1 (GPL-3.0-only). Never edit it; change it with a patch.
- `patches/` (applied in file-name order; take the next free number, never renumber):
  - `detector-NN`: `git apply`'d onto frc971/bos at `BOS_SHA` by `scripts/jetson/07-build-gpu-detector.sh`.
  - `napa-NN`: `patch -p3` onto `third_party/napa` by `scripts/jetson/napa-src.sh DIR`. To make one, run
    napa-src.sh into two dirs, edit one, `diff -u` with `a/third_party/napa/...` labels.
  - `photonvision-00..87`: frozen 2026 stack. Newer PhotonVision work (photonvision-88+ in the docs) is
    commits in the fork, not files here.
- `tests/<name>/`: one folder per experiment or check; `run.sh` header = usage; results in its README.
  `tests/run-all.sh` = unattended bench suite (rsyncs this checkout to the Jetson).
- `robot-vision/`: robot-side Java library. `training/`: static course site bundled into the jar.

## Build and test
- Before committing: `scripts/ci/lint.sh` (shellcheck -S warning + pyflakes; CI runs it on every push).
- Any Linux, no Jetson: `scripts/jetson/07-build-napa-detector.sh` (runs `napa_test`), `robot-vision/build.sh`.
- Jetson only (CUDA, NVJPG, V4L2): `07-build-gpu-detector.sh`, `tests/regression`, most `tests/*`.
  TXMAN1 field-recording replays live at `/data/scratch/txman1` on the Jetson (`tests/napa-eval`,
  `tests/field-replay`).
- After a detector change: `tests/regression/run.sh` on the Jetson.

## Conventions
- Every long command has a hard deadline (`timeout --kill-after=N SECS ...`) and prints `TIMEOUT` when
  it hits it; many scripts wrap themselves (see `tests/napa-eval/run.sh`).
- Scripts: `set -euo pipefail`, header comment = usage, where it runs and what it changes.
- Destructive host scripts ask first; `YES=1` skips the question for unattended runs.
- Record measurements with date, hardware and numbers in the test's README and a dated TECHNICAL.md
  section; update README.md when a default changes.

## Gotchas
- Windows checkouts: `.gitattributes` forces LF. A checkout made before it may still have CRLF
  scripts; `git rm -r --cached -q . && git reset --hard` (clean tree only) rewrites them.
- Old names (bos, 971, lib971apriltag, `SPECTRUM_971_*`) still appear and are still accepted.
- `napa_far.cc` caps output at `kMaxOut` = 128 tags a call: fine on a field, not on dense test boards.
