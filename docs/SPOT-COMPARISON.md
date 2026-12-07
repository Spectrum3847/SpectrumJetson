# NAPA vs Spot (team581) on public tag corpora (2026-12-07)

[team581/spot](https://github.com/team581/spot) (commit `6bc5877`) is a Rust AprilTag service for Jetson
(jetpack-nixos). Its detector samples a dense pyramid on the GPU, then finds blobs, fits edges and decodes on
the CPU. Its CPU build gives the same bits as the GPU build. Its defaults (min_tag_px 32, contrast 20,
hamming 1, border 22, sharpening 0.25) are NAPA's, and it credits NAPA and 971 for ideas.

## Method

- **Corpora:** ICRA forward (HF `NoeFontana/apriltag-validation-data` rev `6c76533`, 100 frames 2448x2048,
  154 tags a board) and Locus-Tag Bench (`NoeFontana/locus-tag-bench` rev `5346835`, 600 frames), converted
  with Spot's `tools/prepare-apriltag-corpus.py`.
- **Scorer:** Spot's `apps/vision/src/corpus.rs`: one-to-one match on quad IoU >= 0.5 with the right ID;
  recall, precision, corner error.
- **NAPA:** `detector/napa/napa_far.cc` (far search off; hamming 1, contrast 20, border 22, sharpening 0.25)
  with `patches/napa-*`, called through a C shim. `kMaxOut` was raised to 1024 for the harness only: at 128
  it dropped 26 of the 154 tags on every ICRA board. 128 is fine on a field.
- **Spot:** its CPU build, same `Config` with `min_tag_px` changed.
- **Machine:** one thread of an i9-12900K in WSL, not a Jetson.

The harness is not in the repo: Spot has no license file, so its scorer can't be copied here. It
reproduced Spot's published numbers exactly at min 32 (ICRA 3,895/15,400, Locus 3,296/8,743).

## Results at min_tag_px 22

| Detector | ICRA pure-tag recall | ICRA corner err p50 / max | Locus recall | Locus wrong IDs | Locus corner err p50 | ms p50 ICRA pure / Locus |
|---|---|---|---|---|---|---|
| NAPA (blob gate 7, NAPA's) | 56.6% | 0.162 / 0.59 px | **72.6%** | 36 | **0.039 px** | **5.0 / 1.8** |
| NAPA, `min_blob0` 5 (napa-05) | **66.8%** | 0.187 / 0.88 px | **72.6%** | 36 | **0.039 px** | 5.2 / 1.8 |
| Spot | 66.2% | 0.166 / 0.79 px | 52.4% | **0** | 0.754 px | 9.9 / 4.8 |

- **Why Spot found more on ICRA.** At min 22 both sample every 2 px. NAPA keeps a dark blob of 7 or more
  samples on the finest level (`(7W+4)/8`, about 14 px). Spot keeps 5 (about 10 px). At 14 px and up NAPA
  finds everything Spot does, plus 16 more. Spot's extra finds were all 10-14 px tags.
  `patches/napa-05-min-blob0.patch` makes the gate a setting (`napa_far::Config::min_blob0`, 0 = NAPA's).
  At 5 it matches Spot on ICRA for about 4% more time at p50 (18% at p95). It made no change on Locus, added
  no wrong IDs, and `Begin/Feed/Finish` gave the same bits as `Detect()` on all 4,200 frames, in 16-row
  bands. The new finds are small tags, so ICRA's corner error rises a little.
- **NAPA's wrong IDs** (36, 0.4%) are all on Locus's AprilGrid images, where a board's ID isn't in the
  frame. There were none on the single-tag sets or ICRA. Spot had none.
- **Speed.** On this CPU NAPA is 2-2.7x faster. On a Jetson Spot runs its dense stage on the GPU. That stage
  is 71% (ICRA) and 62% (Locus) of Spot's CPU time. What Spot leaves on the CPU is about the same as NAPA's
  whole detect, and Spot also pays for the GPU stage and the upload. Only a Jetson run settles the margin.
- **Relevance to us.** 10-14 px tags are about 11-15 m away on our cameras, past TXMAN1's 99th-percentile
  sighting range (7.9 m). So `min_blob0` stays 0 until a TXMAN1 replay shows it helps without adding bad
  sightings: on the Jetson, `tests/napa-eval/run.sh /data/scratch/txman1 napa22 napa22_b5 napa22_b6`, then
  `judge.py ... --base d15s_far --variants napa22,napa22_b5,napa22_b6`, and `timing.sh` for ms/frame.

## Other ideas from Spot

- **CPU JPEG decode.** Spot decodes with zune-jpeg and removed NVJPG on 2026-11-25 because of contention on
  one engine. We use both NVJPG engines plus streaming decode, so this doesn't apply.
- **uvcvideo payload cap.** Spot caps it at 1536 B per microframe; we already have
  `kernel/uvcvideo-payload-cap.patch`.
- **Timestamps.** Spot takes the V4L2 buffer time with no mid-exposure correction. Ours (photonvision-13 plus
  a camera delay measured with an LED) is more exact.
- **Pose.** Spot solves pose with Levenberg-Marquardt, a soft floor prior and a primary/alternate pair.
  That belongs with the robot-side pose work, not the detector.
