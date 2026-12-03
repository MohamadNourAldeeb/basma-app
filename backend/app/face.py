"""Face detection + recognition with InsightFace (detection and recognition models only)."""
import logging
import math
import os
import time
from dataclasses import dataclass

import anyio
import cv2
import numpy as np

from .config import get_settings
from .errors import ApiError
from .imaging import DETECT_MAX_SIDE, limit_side

log = logging.getLogger("basma.face")




@dataclass
class FaceResult:
    embedding: np.ndarray  # L2-normalised, float32, 512-d
    bbox: tuple[float, float, float, float]
    det_score: float
    face_px: int
    sharpness: float
    yaw: float
    pitch: float
    faces_found: int
    other_large_faces: int


@dataclass
class Gate:
    min_face_px: int
    min_det_score: float
    min_sharpness: float
    max_yaw: float
    max_pitch: float
    reject_multiple: bool


def enroll_gate() -> Gate:
    s = get_settings()
    return Gate(s.enroll_min_face_px, s.enroll_min_det_score, s.enroll_min_sharpness, s.enroll_max_yaw,
                s.enroll_max_pitch, True)


def search_gate() -> Gate:
    s = get_settings()
    return Gate(s.search_min_face_px, 0.5, s.search_min_sharpness, s.search_max_yaw, s.search_max_pitch, False)


def pose_from_kps(kps: np.ndarray) -> tuple[float, float]:
    """Rough yaw/pitch from the 5 detector landmarks (eyes, nose, mouth corners), roll-compensated.
    yaw: horizontal nose offset from the eye midpoint / eye distance (0 = frontal).
    pitch: deviation of the nose's vertical position between eyes and mouth from the frontal ratio."""
    le, re, nose, ml, mr = kps.astype(np.float64)
    angle = math.atan2(re[1] - le[1], re[0] - le[0])
    c, s = math.cos(-angle), math.sin(-angle)
    rot = np.array([[c, -s], [s, c]])
    le, re, nose, ml, mr = [rot @ p for p in (le, re, nose, ml, mr)]
    eye_mid = (le + re) / 2
    mouth_mid = (ml + mr) / 2
    eye_dist = max(np.linalg.norm(re - le), 1e-6)
    yaw = (nose[0] - eye_mid[0]) / eye_dist
    span = mouth_mid[1] - eye_mid[1]
    ratio = (nose[1] - eye_mid[1]) / span if span > 1e-6 else 0.0
    pitch = (ratio - 0.6) / 0.6
    return float(yaw), float(pitch)


class FaceEngine:
    def __init__(self) -> None:
        self._app = None
        self._det = None
        self._rec = None
        self._limiter: anyio.CapacityLimiter | None = None
        self.model_name = get_settings().model_name

    @property
    def ready(self) -> bool:
        return self._rec is not None

    def load(self) -> None:
        from insightface.app import FaceAnalysis

        s = get_settings()
        providers = ["CUDAExecutionProvider", "CPUExecutionProvider"] if s.use_gpu else ["CPUExecutionProvider"]
        t0 = time.perf_counter()
        app = FaceAnalysis(name=s.model_name, root=s.model_root, providers=providers,
                           allowed_modules=["detection", "recognition"])
        app.prepare(ctx_id=0 if s.use_gpu else -1, det_size=(s.det_size, s.det_size), det_thresh=0.5)
        self._app = app
        self._det = app.det_model
        self._rec = app.models["recognition"]
        log.info("face model %s loaded in %.1fs (providers=%s)", s.model_name, time.perf_counter() - t0, providers)
        # warm-up so the first real request is not slow
        self._analyze(np.zeros((256, 256, 3), dtype=np.uint8))

    def _analyze(self, img: np.ndarray) -> list:
        from insightface.app.common import Face

        bboxes, kpss = self._det.detect(img, max_num=0, metric="default")
        faces = []
        for i in range(bboxes.shape[0]):
            faces.append(Face(bbox=bboxes[i, :4], kps=kpss[i] if kpss is not None else None,
                              det_score=float(bboxes[i, 4])))
        return faces

    def _process(self, img: np.ndarray, gate: Gate) -> FaceResult:
        from insightface.utils import face_align

        img = limit_side(img, DETECT_MAX_SIDE)
        faces = self._analyze(img)
        if not faces:
            raise ApiError(422, "NO_FACE")

        def area(f):
            x1, y1, x2, y2 = f.bbox
            return max(x2 - x1, 0) * max(y2 - y1, 0)

        faces.sort(key=area, reverse=True)
        face = faces[0]  # largest face, never faces[0] of detector order
        big = area(face)
        others = sum(1 for f in faces[1:] if area(f) >= big * get_settings().multiple_face_ratio)
        if gate.reject_multiple and others:
            raise ApiError(422, "MULTIPLE_FACES")

        x1, y1, x2, y2 = face.bbox
        face_px = int(min(x2 - x1, y2 - y1))
        if face_px < gate.min_face_px:
            raise ApiError(422, "FACE_TOO_SMALL")
        if face.det_score < gate.min_det_score:
            raise ApiError(422, "LOW_CONFIDENCE")
        yaw, pitch = pose_from_kps(face.kps)
        if abs(yaw) > gate.max_yaw or abs(pitch) > gate.max_pitch:
            raise ApiError(422, "BAD_POSE")
        aligned = face_align.norm_crop(img, landmark=face.kps, image_size=112)
        sharp = float(cv2.Laplacian(cv2.cvtColor(aligned, cv2.COLOR_BGR2GRAY), cv2.CV_64F).var())
        if sharp < gate.min_sharpness:
            raise ApiError(422, "BLURRY")

        emb = self._rec.get_feat(aligned).flatten().astype(np.float32)
        norm = float(np.linalg.norm(emb))
        if not math.isfinite(norm) or norm < 1e-6:
            raise ApiError(422, "INVALID_IMAGE")
        emb /= norm
        return FaceResult(emb, (float(x1), float(y1), float(x2), float(y2)), float(face.det_score), face_px, sharp,
                          yaw, pitch, len(faces), others)

    async def process(self, img: np.ndarray, gate: Gate) -> FaceResult:
        """Run inference in a worker thread so the event loop keeps serving other requests."""
        if not self.ready:
            raise ApiError(503, "SERVICE_UNAVAILABLE")
        if self._limiter is None:
            self._limiter = anyio.CapacityLimiter(get_settings().inference_threads)
        return await anyio.to_thread.run_sync(self._process, img, gate, limiter=self._limiter)


engine = FaceEngine()


def configure_threads() -> None:
    # keep onnxruntime from oversubscribing CPU cores when several requests run in parallel
    os.environ.setdefault("OMP_NUM_THREADS", str(max(1, (os.cpu_count() or 2) // get_settings().inference_threads)))
