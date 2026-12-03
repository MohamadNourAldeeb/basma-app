"""Download a pinned InsightFace model pack (TLS-verified, SHA-256 checked) and keep only the
detection + recognition ONNX files. Usage: python scripts/download_models.py [buffalo_l|antelopev2]
NOTE: InsightFace pretrained models are licensed for non-commercial research use only."""
import hashlib
import os
import sys
import tempfile
import urllib.request
import zipfile
from pathlib import Path

PACKS = {
    "buffalo_l": {
        "url": "https://github.com/deepinsight/insightface/releases/download/v0.7/buffalo_l.zip",
        "sha256": "80ffe37d8a5940d59a7384c201a2a38d4741f2f3c51eef46ebb28218a7b0ca2f",
        "keep": {"det_10g.onnx", "w600k_r50.onnx"},
    },
    "antelopev2": {
        "url": "https://github.com/deepinsight/insightface/releases/download/v0.7/antelopev2.zip",
        "sha256": "8e182f14fc6e80b3bfa375b33eb6cff7ee05d8ef7633e738d1c89021dcf0c5c5",
        "keep": {"scrfd_10g_bnkps.onnx", "glintr100.onnx"},
    },
}
MAX_BYTES = 600 * 1024 * 1024


def ensure(name: str, root: str) -> Path:
    target = Path(root) / "models" / name
    pack = PACKS.get(name)
    if pack is None:
        if target.is_dir() and len(list(target.glob("*.onnx"))) >= 2:
            return target
        sys.exit(f"model '{name}' is not a known pack; place its detection and recognition .onnx files in {target}")
    if all((target / f).is_file() for f in pack["keep"]):
        return target
    print(f"downloading {name} model pack (one time) ...", flush=True)
    target.mkdir(parents=True, exist_ok=True)
    h = hashlib.sha256()
    with tempfile.TemporaryFile() as tmp:
        with urllib.request.urlopen(pack["url"], timeout=60) as resp:  # TLS certificate is verified by default
            total = 0
            while chunk := resp.read(1 << 20):
                total += len(chunk)
                if total > MAX_BYTES:
                    sys.exit("download too large, aborting")
                h.update(chunk)
                tmp.write(chunk)
        if h.hexdigest() != pack["sha256"]:
            sys.exit(f"checksum mismatch for {name}: refusing to use it")
        tmp.seek(0)
        with zipfile.ZipFile(tmp) as z:
            for info in z.infolist():
                base = os.path.basename(info.filename)
                if base in pack["keep"]:  # extract by basename only: no path traversal
                    out = target / base
                    with z.open(info) as src, open(str(out) + ".part", "wb") as dst:
                        while chunk := src.read(1 << 20):
                            dst.write(chunk)
                    os.replace(str(out) + ".part", out)
    missing = [f for f in pack["keep"] if not (target / f).is_file()]
    if missing:
        sys.exit(f"model pack {name} is missing {missing}")
    print(f"model {name} ready in {target}", flush=True)
    return target


if __name__ == "__main__":
    ensure(sys.argv[1] if len(sys.argv) > 1 else os.environ.get("MODEL_NAME", "buffalo_l"),
           os.environ.get("MODEL_ROOT", "/models"))
