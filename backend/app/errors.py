"""Uniform error envelope: {"error": {"code": "...", "message": "..."}} with Arabic, user-facing messages."""
import logging

from fastapi import FastAPI, Request
from fastapi.exceptions import RequestValidationError
from fastapi.responses import JSONResponse
from starlette.exceptions import HTTPException as StarletteHTTPException

log = logging.getLogger("basma.errors")

MESSAGES = {
    "INVALID_CREDENTIALS": "اسم المستخدم أو كلمة المرور غير صحيحة.",
    "TOO_MANY_ATTEMPTS": "محاولات كثيرة. انتظر قليلاً ثم حاول مجدداً.",
    "RATE_LIMITED": "طلبات كثيرة خلال وقت قصير. انتظر قليلاً ثم حاول مجدداً.",
    "ACCOUNT_DISABLED": "هذا الحساب موقوف.",
    "UNAUTHORIZED": "يجب تسجيل الدخول.",
    "TOKEN_EXPIRED": "انتهت الجلسة. سجّل الدخول مجدداً.",
    "INVALID_TOKEN": "الجلسة غير صالحة. سجّل الدخول مجدداً.",
    "FORBIDDEN": "ليست لديك صلاحية لهذه العملية.",
    "NOT_FOUND": "العنصر غير موجود.",
    "METHOD_NOT_ALLOWED": "العملية غير مدعومة.",
    "VALIDATION_ERROR": "البيانات المرسلة غير صحيحة.",
    "CODE_EXISTS": "هذا الرقم مستخدم لشخص آخر.",
    "USERNAME_EXISTS": "اسم المستخدم مستخدم مسبقاً.",
    "GROUP_EXISTS": "توجد مجموعة بهذا الاسم.",
    "GROUP_NOT_FOUND": "المجموعة غير موجودة.",
    "CANNOT_CHANGE_SELF": "لا يمكنك إيقاف حسابك أو تغيير دورك.",
    "WRONG_PASSWORD": "كلمة المرور الحالية غير صحيحة.",
    "WEAK_PASSWORD": "كلمة المرور ضعيفة. استخدم 10 أحرف على الأقل ولا تجعلها مثل اسم المستخدم.",
    "PHOTO_LIMIT": "وصل هذا الشخص إلى الحد الأعلى من الصور (5).",
    "FEEDBACK_EXISTS": "تم تسجيل التأكيد لهذا البحث مسبقاً.",
    "PAYLOAD_TOO_LARGE": "حجم الملف أكبر من المسموح.",
    "UNSUPPORTED_MEDIA_TYPE": "نوع الملف غير مدعوم. استخدم JPEG أو PNG أو WebP.",
    "INVALID_IMAGE": "تعذّرت قراءة الصورة. جرّب صورة أخرى.",
    "NO_FACE": "لم يُعثر على وجه في الصورة.",
    "MULTIPLE_FACES": "في الصورة أكثر من وجه. استخدم صورة فيها شخص واحد.",
    "FACE_TOO_SMALL": "الوجه صغير جداً. اقترب من الكاميرا.",
    "LOW_CONFIDENCE": "الوجه غير واضح. التقط صورة أخرى بإضاءة أفضل.",
    "BLURRY": "الصورة غير واضحة. ثبّت الكاميرا والتقط صورة أخرى بإضاءة أفضل.",
    "BAD_POSE": "الوجه مائل كثيراً. انظر مباشرة إلى الكاميرا.",
    "SERVICE_UNAVAILABLE": "الخدمة غير متاحة مؤقتاً. حاول بعد قليل.",
    "INTERNAL_ERROR": "حدث خطأ غير متوقع.",
}


class ApiError(Exception):
    def __init__(self, status: int, code: str, message: str | None = None, headers: dict | None = None):
        self.status = status
        self.code = code
        self.message = message or MESSAGES.get(code, MESSAGES["INTERNAL_ERROR"])
        self.headers = headers


def error_response(status: int, code: str, message: str | None = None, headers: dict | None = None) -> JSONResponse:
    return JSONResponse(
        status_code=status,
        content={"error": {"code": code, "message": message or MESSAGES.get(code, MESSAGES["INTERNAL_ERROR"])}},
        headers=headers,
    )


_HTTP_CODES = {401: "UNAUTHORIZED", 403: "FORBIDDEN", 404: "NOT_FOUND", 405: "METHOD_NOT_ALLOWED",
               413: "PAYLOAD_TOO_LARGE", 415: "UNSUPPORTED_MEDIA_TYPE", 429: "RATE_LIMITED"}


def install_error_handlers(app: FastAPI) -> None:
    @app.exception_handler(ApiError)
    async def _api_error(_: Request, exc: ApiError):
        return error_response(exc.status, exc.code, exc.message, exc.headers)

    @app.exception_handler(RequestValidationError)
    async def _validation(_: Request, exc: RequestValidationError):
        # Report which fields failed, never echo submitted values back.
        fields = sorted({".".join(str(p) for p in e.get("loc", [])[1:]) for e in exc.errors()} - {""})
        msg = MESSAGES["VALIDATION_ERROR"]
        if fields:
            msg += " الحقول: " + "، ".join(fields[:10])
        return error_response(422, "VALIDATION_ERROR", msg)

    @app.exception_handler(StarletteHTTPException)
    async def _http(_: Request, exc: StarletteHTTPException):
        code = _HTTP_CODES.get(exc.status_code, "VALIDATION_ERROR" if exc.status_code < 500 else "INTERNAL_ERROR")
        return error_response(exc.status_code, code, headers=getattr(exc, "headers", None))

    @app.exception_handler(Exception)
    async def _unhandled(request: Request, exc: Exception):
        log.exception("unhandled error on %s %s", request.method, request.url.path)
        return error_response(500, "INTERNAL_ERROR")
