"""Measure accuracy and speed of face models on YOUR photos, and suggest a threshold/calibration.

Data layout:  DATA/<person>/<photo>.jpg   (at least 2 people, ideally 30+ people with 3+ photos each)
Run (inside the api container):
  docker compose run --rm -v ./eval-data:/eval:ro api python scripts/evaluate_models.py --data /eval \
      --models buffalo_l antelopev2
"""
import argparse
import itertools
import os
import sys
import time
from pathlib import Path

import cv2
import numpy as np

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
os.environ.setdefault("DATABASE_URL", "postgresql+asyncpg://unused@localhost/unused")
os.environ.setdefault("REDIS_URL", "redis://localhost")
os.environ.setdefault("JWT_SECRET", "evaluation-only-" + "x1y2z3w4v5u6t7s8r9q0")

from scripts.download_models import ensure  # noqa: E402


def load(name: str, root: str):
    from insightface.app import FaceAnalysis

    ensure(name, root)
    app = FaceAnalysis(name=name, root=root, providers=["CPUExecutionProvider"],
                       allowed_modules=["detection", "recognition"])
    app.prepare(ctx_id=-1, det_size=(640, 640))
    return app


def embed(app, path: Path):
    img = cv2.imread(str(path))
    if img is None:
        return None, 0.0
    t = time.perf_counter()
    faces = app.get(img)
    ms = (time.perf_counter() - t) * 1000
    if not faces:
        return None, ms
    f = max(faces, key=lambda f: (f.bbox[2] - f.bbox[0]) * (f.bbox[3] - f.bbox[1]))
    return f.normed_embedding.astype(np.float32), ms


def evaluate(app, data: Path):
    embs, times, failed = {}, [], 0
    for person in sorted(p for p in data.iterdir() if p.is_dir()):
        for photo in sorted(person.iterdir()):
            if photo.suffix.lower() not in {".jpg", ".jpeg", ".png", ".webp"}:
                continue
            e, ms = embed(app, photo)
            times.append(ms)
            if e is None:
                failed += 1
                continue
            embs.setdefault(person.name, []).append(e)
    gen, imp = [], []
    people = list(embs)
    for p in people:
        gen += [float(a @ b) for a, b in itertools.combinations(embs[p], 2)]
    for p, q in itertools.combinations(people, 2):
        imp += [float(a @ b) for a in embs[p] for b in embs[q]]
    return np.array(gen), np.array(imp), np.array(times), failed


def report(name, gen, imp, times, failed):
    print(f"\n=== {name} ===")
    print(f"photos: {len(times)}  no face: {failed}  avg {times.mean():.0f} ms  p95 {np.percentile(times, 95):.0f} ms")
    if len(gen) == 0 or len(imp) == 0:
        print("need at least 2 people with 2+ photos each")
        return
    print(f"same person   cos: mean {gen.mean():.3f}  min {gen.min():.3f}  p5 {np.percentile(gen, 5):.3f}")
    print(f"different     cos: mean {imp.mean():.3f}  max {imp.max():.3f}  p99.9 {np.percentile(imp, 99.9):.3f}")
    ts = np.arange(0.05, 0.9, 0.005)
    accs = np.array([((gen >= t).sum() + (imp < t).sum()) / (len(gen) + len(imp)) for t in ts])
    best_acc = accs.max()
    best_range = ts[accs >= best_acc - 1e-9]
    best_t = float(best_range.mean())  # middle of the best range, not its edge
    far_t = max(float(np.percentile(imp, 99.9)), 0.0)
    print(f"best accuracy {best_acc * 100:.2f}% for cos in [{best_range.min():.3f}, {best_range.max():.3f}];  "
          f"TAR at FAR 0.1%: {(gen >= far_t).mean() * 100:.1f}% (cos {far_t:.3f})")
    # Safety clamps: tiny datasets separate perfectly at any threshold, so never go below 0.25.
    t = float(np.clip(max(best_t, far_t + 0.05), 0.25, 0.60))
    strong = float(np.clip(t + 0.15, t + 0.05, 0.80))
    top = min(strong + 0.15, 0.97)
    print("suggested .env line (55% = acceptance threshold, 80% = strong match):")
    print(f"CALIBRATION=-1:0,{t / 2:.2f}:25,{t:.2f}:55,{strong:.2f}:80,{top:.2f}:95,1:100")

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--data", required=True, type=Path)
    ap.add_argument("--models", nargs="+", default=["buffalo_l"])
    ap.add_argument("--root", default=os.environ.get("MODEL_ROOT", "/models"))
    args = ap.parse_args()
    for m in args.models:
        report(m, *evaluate(load(m, args.root), args.data))
    print("\nNOTE: InsightFace pretrained models are for non-commercial research use only.")


if __name__ == "__main__":
    main()
