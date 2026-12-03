# Basma API contract (v1)

Single source of truth shared by the backend and the Flutter app. If either side needs a change, edit this file first.

- Base path: `/api/v1`. JSON everywhere except file uploads (`multipart/form-data`).
- Auth: `Authorization: Bearer <access_token>` on every route except `/health`, `/auth/login`, `/auth/refresh`.
- Roles: `admin`, `searcher`. Admin can do everything a searcher can.
- IDs are UUID strings. Times are ISO 8601 UTC. Similarity is a number 0–100.
- Pagination: `?page=1&page_size=20` → `{ "items": [...], "total": 0, "page": 1, "page_size": 20 }` (page_size max 100).
- Errors: `{ "error": { "code": "STRING_CODE", "message": "Arabic, user-facing" } }` with 400/401/403/404/409/413/415/422/429.

## Health
`GET /health` (no auth) → `{ "name": "Basma API", "version": "1.0.0", "status": "ok" }`
The app's "test connection" button calls this and checks `name == "Basma API"`.

## Auth
| Route | Body | Response |
|---|---|---|
| `POST /auth/login` | `{username, password}` | `{access_token, refresh_token, token_type:"bearer", expires_in, user}` |
| `POST /auth/refresh` | `{refresh_token}` | same shape as login (refresh token rotates; old one is revoked) |
| `POST /auth/logout` | `{refresh_token}` | 204 |
| `GET /auth/me` | | `user` |
| `POST /auth/change-password` | `{current_password, new_password}` | 204 |

`user = {id, username, full_name, role, is_active}`. Access token lifetime 15 min, refresh 14 days. Wrong credentials → 401 `INVALID_CREDENTIALS`; too many attempts → 429 `TOO_MANY_ATTEMPTS`; disabled account → 403 `ACCOUNT_DISABLED`.

## Search (searcher, admin)
`POST /search` multipart: `file` (JPEG/PNG/WebP, ≤ 8 MB), optional `group_id`.
```json
{
  "search_id": "uuid",
  "status": "match | possible | no_match",
  "similarity": 94.2,
  "threshold": 55,
  "strong_threshold": 80,
  "elapsed_ms": 420,
  "person": { "...Person, filtered by visible-fields for searchers..." },
  "matched_photo_url": "/api/v1/photos/{id}",
  "candidates": [ { "person_id": "uuid", "full_name": "…", "similarity": 61.0 } ]
}
```
- `status=no_match` → `person` is null and `candidates` is empty. No personal data below threshold.
- Image problems → 422 with code `NO_FACE`, `FACE_TOO_SMALL`, `BLURRY`, `BAD_POSE`, `INVALID_IMAGE`. Several faces: the largest is used.
- `POST /search/{search_id}/feedback` `{ "correct": true|false }` → 204 (only the user who ran the search).
- `GET /search/history` (paginated, own searches only) → items `{search_id, created_at, status, similarity, person_name|null, feedback: true|false|null}`.

## Persons (admin)
`Person = {id, full_name, code, group:{id,name}|null, birth_date|null, phone|null, notes|null, photo_count, primary_photo_url|null, created_at, match_count, last_matched_at|null}`

| Route | Notes |
|---|---|
| `GET /persons?q=&group_id=&single_photo=true` | paginated; `q` matches name or code |
| `POST /persons` | `{full_name, code, group_id?, birth_date?, phone?, notes?}` → 201 Person; duplicate code → 409 `CODE_EXISTS` |
| `GET /persons/{id}` | Person + `photos:[{id,url,created_at}]` |
| `PATCH /persons/{id}` | partial update of the same fields |
| `DELETE /persons/{id}` | 204; removes photos and embeddings permanently |
| `POST /persons/{id}/photos` | multipart `file` → 201 `{id, url, quality:{det_score, face_px}, duplicate_warning: {person_id, full_name, similarity}|null}`; rejected photo → 422 with the same image codes as search plus `MULTIPLE_FACES` |
| `DELETE /persons/{id}/photos/{photo_id}` | 204 |

`GET /photos/{id}` (any authenticated user who is allowed to see that person) streams the image. Photos are never public URLs.

## Groups
`GET /groups` (any role) → `[{id,name,person_count}]`. Admin: `POST /groups {name}`, `PATCH /groups/{id}`, `DELETE /groups/{id}`.

## Users (admin)
`GET /users` → `[user + {last_login_at, searches_today}]`; `POST /users {username, full_name, role, password}`; `PATCH /users/{id} {full_name?, role?, is_active?}`; `POST /users/{id}/reset-password {new_password}`. An admin cannot disable or demote themselves.

## Settings (admin write, all read)
`GET /settings` → `{ "visible_fields": {"name_group": true, "code_birth": true, "phone": true, "notes": false}, "threshold": 55, "strong_threshold": 80 }`
`PUT /settings` (admin) same shape. `visible_fields` is enforced on the server when a searcher receives a Person.

## Dashboard (admin)
`GET /stats/dashboard` → `{searches_today, match_rate_today, persons_total, avg_search_ms, week:[{date,count}] (7 items), single_photo_persons}`

## Audit (admin, read-only)
`GET /audit?date=&user_id=&type=` paginated → items `{id, created_at, actor:{id,full_name}, type, summary, similarity|null, status|null}`.
`type ∈ search, person_create, person_update, person_delete, photo_add, photo_delete, user_create, user_update, settings_update, login, login_failed, assistant_query`.

## Assistant (Groq runs on the device)
The Groq API key never reaches this server. The app calls Groq directly with function calling; the tools are thin wrappers over read-only routes above, called with the user's own token, so role limits apply automatically:
`GET /persons` (admin), `GET /groups`, `GET /stats/dashboard` (admin), `GET /audit` (admin), `GET /search/history`.
`POST /audit/assistant {question}` → 204 logs each question (text truncated to 500 chars).

## Backend implementation notes (added by the backend thread, 2026-12-02)
Implemented exactly as above; the generated schema is in `backend/openapi.json`. Details the app should know:
- `GET /health` also answers at the root (`/health`), but the app should keep using `/api/v1/health`.
- Extra error codes besides those listed: `TOKEN_EXPIRED` and `INVALID_TOKEN` (401, try refresh once, then go to login), `LOW_CONFIDENCE` (422 image code: face unclear), `PHOTO_LIMIT` (409, max 5 photos per person), `GROUP_NOT_FOUND` (422), `USERNAME_EXISTS` / `GROUP_EXISTS` (409), `WEAK_PASSWORD` (422: min 10 chars, must not contain the username), `WRONG_PASSWORD` (400 on change-password), `CANNOT_CHANGE_SELF` (400), `RATE_LIMITED` (429, read `Retry-After`), `PAYLOAD_TOO_LARGE` (413), `UNSUPPORTED_MEDIA_TYPE` (415), `SERVICE_UNAVAILABLE` (503), `VALIDATION_ERROR` (422). Every error `message` is Arabic and safe to show.
- `POST /auth/change-password` revokes every session of that user, including the current one: after 204 the app should go to the login screen.
- Disabling a user, changing their role, or resetting their password also revokes their sessions immediately.
- For searchers, fields hidden by `visible_fields` come back as `null` (keys are always present). `created_at`, `match_count`, `last_matched_at` are always `null` for searchers.
- `candidates` lists up to 3 other people whose similarity is at or above `threshold` (names follow `visible_fields.name_group`).
- `GET /photos/{id}?size=thumb` returns a 256 px face thumbnail (`primary_photo_url` already includes it). Searchers can load a photo only of a person returned to them in a search (not `no_match`) in the last 24 h.
- Audit `type` may also be `group_change`, `logout` and `password_change`.
- `POST /search` accepts optional form field `group_id` to search inside one group.
