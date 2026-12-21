# SHR-08 — Shared File Upload, Image OCR & Storage

## A. Module Information

| Field | Value |
|---|---|
| **Module ID** | `SHR-08` |
| **Module Name** | Shared Multipart Uploads, Vision OCR, PYQ PDF Storage, Scan/Notes Attachments & Mobile Media Permissions |
| **Persona** | **Shared** — Student (Snap & Solve / Hermes photo OCR; v1 scans/notes out of MVP), SuperAdmin (PYQ PDF upload), Parent (read-only consumer of student results; no direct uploads) |
| **Priority** | **P1** (**Flutter OMR Grader calls nonexistent `POST /api/ai-hub/omr/evaluate` → `404`** `SHR08-GAP-01`; **unbounded `await image.read()` on `/vision/ocr` → RAM-exhaustion DoS** `SHR08-GAP-02`; **PYQ PDFs buffered fully into RAM, written to ephemeral container disk, and never served or given a URL** `ADM10-GAP-02` / `SHR08-GAP-03`; **missing iOS camera/photo usage descriptions → iOS crash** `GAP-05`) |
| **Dependencies** | `SHR-01` (`AUTHENTICATION.md`), `SHR-02` (`FIREBASE_INTEGRATION.md` — Storage bucket gap `SHR02-GAP-03`), `SHR-03` (`API_CLIENT_AND_INTERCEPTORS.md`), `SHR-04` (`ERROR_HANDLING.md`); persona modules `STU-12`, `STU-13`, `STU-16`, `ADM-10`, `ADM-12` |
| **Current implementation status** | **Partially implemented / Broken–inconsistent.** **Backend:** `POST /api/ai-hub/vision/ocr` validates magic bytes & dimensions via `_inspect_image` and calls Gemini Vision in-memory (no disk write), **but has no upload size cap**. `POST /api/superadmin/pyq-documents/upload` checks `.pdf` extension and a 25 MB limit **after** `await file.read()`, saves to `Backend/local_data/uploads/pyq/`, and writes metadata **without any file path/URL** to `pyq_documents`; `StaticFiles` is not mounted anywhere. `/api/ai-hub/omr/evaluate` is documented in `Backend/docs/endpoints.md:1146` **but absent from all routers**. v1 `/api/v1/scans*` & `/notes/{id}/attachments` exist under incompatible `/api/v1` auth (`GAP-01`). **Web:** `StudentMentor.tsx` (image OCR with AbortController) & `SuperAdminQuestions.tsx` (PDF upload). **Flutter:** `image_picker` + Dio `MultipartFile` for OCR & phantom OMR; **iOS `Info.plist` lacks camera/photo keys** |
| **Source files analysed** | `Backend/routers/{sathee_ai_router,superadmin_router,scan_router,notes_router}.py`, `Backend/services/ai_hub_admissions_service.py:282-352`, `Backend/core/config.py:139-140`, `Backend/main.py` (no `StaticFiles` mount), `Backend/Dockerfile:18-19`, `Frontend_Website/src/pages/{student/StudentMentor.tsx,superadmin/SuperAdminQuestions.tsx}`, `Android_App/lib/features/ai_hub/data/datasources/{ai_hub_remote_data_source,image_picker_gateway}.dart`, `Android_App/lib/features/tools/data/datasources/tools_remote_data_source.dart`, `Android_App/android/app/src/main/AndroidManifest.xml`, `Android_App/ios/Runner/Info.plist` |

---

## B. Module Purpose

- **Why this module exists:** To document every place a file (question photo, OMR sheet, PYQ PDF, scan page, note attachment) enters or leaves eKLAVYA, how it is validated, where it is stored, and how Flutter must capture, compress, upload, and download media safely.
- **Who uses it:** Student AI Hub / Hermes / Snap & Solve, SuperAdmin PYQ Content Manager, Exam Tools (OMR/Rank), and QA testing large files, corrupt files, offline uploads, and iOS/Android permissions.
- **Expected outcome:**
  1. Uploads are bounded **before** buffering into RAM (`413` / `415`), verified by magic bytes, and stored durably with retrievable URLs where persistence is required.
  2. OCR images are processed ephemerally with clear confidence/unreadable errors and **no fabricated text**.
  3. Flutter requests only necessary permissions, declares iOS usage strings, compresses photos before upload, and never calls phantom endpoints.

---

## C. Existing Application Analysis (Source-Verified)

### C.1 Backend Upload & Storage Endpoints

| Endpoint | Persona / Auth | Validation & Processing | Storage & Retrieval | Confirmed Gaps |
|---|---|---|---|---|
| `POST /api/ai-hub/vision/ocr` (`sathee_ai_router.py:67-102`) | Any verified principal (`_principal_from_authorization`); Student/P parent-facing AI Hub | Multipart fields: `image` (file), `detectMath` (`true`), `language` (`en`), `textHint?`. `await image.read()` (`:82`) → `_inspect_image` verifies magic bytes & ≥32×32 px (`ai_hub_admissions_service.py:292-296`) → Gemini Vision (`_call_gemini_vision`). Requires `readable`, `len(text) >= 8`, `confidence >= MIN_OCR_CONFIDENCE` (`:321`). `text_hint` is **never** injected as OCR text (`:302-303`) | **Ephemeral** — image bytes held in RAM only, never written to disk/Firestore; returns `OCRResponse{ocrText, confidence, hasEquations, detectedSubject, boundingBoxes: [], requestId}` | **No file-size limit** before `await image.read()` (`SHR08-GAP-02`); `MAX_UPLOAD_MB` (`core/config.py:139`, default 10) is not applied here. `boundingBoxes` always `[]` |
| `POST /api/superadmin/pyq-documents/upload` (`superadmin_router.py:1627-1660`) | SuperAdmin only (`get_current_superadmin`) | Checks `filename.lower().endswith(".pdf")` (`:1635`), then `content = await file.read()` (`:1642`), **then** rejects `> 25 * 1024 * 1024` (`:1643`). Optional `examId`, `year`, `sourceRef` form fields | Writes to `Backend/local_data/uploads/pyq/{doc_id}_{safe_name}` (`:1637-1646`); saves `pyq_documents/{doc_id}` with `{document_id, filename, examId, year, sourceRef, size_bytes, uploaded_at, note}` — **no `path`, `url`, or `storage_ref`** | **1)** Buffers entire body into RAM **before** size check (`ADM10-GAP-02`). **2)** Filename-only PDF check (no `%PDF-` magic bytes). **3)** Container-local disk lost on redeploy & inconsistent across `WEB_WORKERS=2` (`SHR02-GAP-03`). **4)** **No retrieval URL & no `StaticFiles` mount** (`SHR08-GAP-03`) — uploaded PDFs are unreadable by any client. `POST /pyq-documents` (JSON) is a `400` stub (`:1621`) |
| `GET /api/superadmin/pyq-documents` (`superadmin_router.py:1663-1669`) | SuperAdmin only | Streams `pyq_documents` `.limit(200)` | Returns metadata list only | Cannot download/view the uploaded paper |
| `POST /api/ai-hub/omr/evaluate` | *(Documented for Student tools)* | **DOES NOT EXIST** in any backend router (case-insensitive grep for `omr` across `Backend/*.py` finds only a text instruction string in `test_pattern_service.py:564`) | None | **`SHR08-GAP-01` (P1):** Phantom endpoint documented in `Backend/docs/endpoints.md:1146` and called by Flutter `tools_remote_data_source.dart:62` → **`404`** |
| `POST /api/v1/scans`, `/scans/{id}/pages`, `/process`, `/ocr-confirmation`, `/execute` (`scan_router.py:77-160`) | `/api/v1` Firebase principal (`GAP-01`) | `file.file.read()` (sync full-RAM read); uses `MAX_UPLOAD_MB` (10) & `MAX_SCAN_PAGES` (10); OCR confirmation required (`409 OCR_CONFIRMATION_REQUIRED`) before execute | v1 Repository (`scans` / media) | Out of MVP scope (`REC-02`); auth-incompatible with app HS256 JWTs |
| `POST /api/v1/notes/{note_id}/attachments` (`notes_router.py:196-210`) | `/api/v1` Firebase principal (`GAP-01`) | PNG/JPEG/PDF attachment via `file.file.read()` | v1 Repository attachment | Out of MVP scope (`GAP-01`); not used by Flutter Smart Notebooks (`STU-14` uses `/api/notebook*` JSON) |

### C.2 Web Upload Clients

- **`StudentMentor.tsx` (`:238-285`, file input `:646-647` `accept="image/*"`):**
  - Builds `FormData` (`image`, `detectMath=true`, `language`), sends raw `fetch` **without manually setting `Content-Type`** (browser sets multipart boundary correctly).
  - Uses `AbortController` + sequence guard (`ocrSeqRef`) so stale responses never overwrite newer uploads; handles single `401` refresh; checks `data.confidence < 0.45` client-side.
- **`SuperAdminQuestions.tsx` (`handlePdfUpload`, `:139-155`, input `:539-540` `accept="application/pdf"`):**
  - Appends `file`, `examId` (`'all'` coerced to `'jee_main'`), `year` (`new Date().getFullYear() - 1`), `sourceRef`.
  - Calls `api.post('/api/superadmin/pyq-documents/upload', form, { headers: { 'Content-Type': 'multipart/form-data' } })` — manually setting the header risks boundary mismatch in non-XHR adapters (`SHR08-GAP-05`); no upload progress bar; no client-side 25 MB pre-check; no download link after upload.

### C.3 Flutter Pickers, Uploads & Platform Permissions

- **`ImagePickerGatewayImpl` (`image_picker_gateway.dart:10-23`):** `pickImage(source: camera|gallery, imageQuality: 85)` — **no `maxWidth`/`maxHeight`**, so high-resolution sensors produce multi-megabyte JPEGs.
- **`AiHubRemoteDataSourceImpl.extractOcr` (`ai_hub_remote_data_source.dart:32-52`):** `MultipartFile.fromFile(imageFile.path, filename: basename)` + `detectMath: 'true'`, `language`, optional `textHint`. No file-size guard, no explicit `contentType` (`MediaType`), no `CancelToken` (`SHR08-GAP-04`).
- **`ToolsRemoteDataSourceImpl.evaluateOmr` (`tools_remote_data_source.dart:46-66`):** Uploads `omrImage` + `templateId` (`jee_main_paper1_2026`, `jee_advanced_paper1_2026`, `neet_ug_2026`) + optional `scannedAnswersJson` to **nonexistent** `/api/ai-hub/omr/evaluate` (`SHR08-GAP-01`).
- **Android (`AndroidManifest.xml`):** Declares `CAMERA` and `INTERNET`. No `READ_MEDIA_IMAGES` needed for `image_picker` gallery on Android 13+ (uses Photo Picker), which is correct.
- **iOS (`ios/Runner/Info.plist`):** **Missing `NSCameraUsageDescription` and `NSPhotoLibraryUsageDescription`** (`GAP-05`) — invoking camera or gallery on iOS terminates the app at runtime. Also uses `NSAllowsLocalNetworking=true` (`:5-9`) for local dev.

---

## D. Feature Inventory

| Capability | Implementation Status | Backend | Web | Flutter |
|---|---|---|---|---|
| Question photo → Gemini OCR | **Partially implemented** (`SHR08-GAP-02`) | `/api/ai-hub/vision/ocr` (ephemeral) | `StudentMentor.tsx` | `AiHubRemoteDataSource.extractOcr` (iOS blocked `GAP-05`) |
| OCR → SSE step-by-step solution | **Partially implemented** (`SHR04-GAP-03`) | `/api/ai-hub/chat/stream` | `lib/sse.ts` | `SseClient` (drops error frames) |
| SuperAdmin PYQ PDF upload | **Partially implemented / Broken storage** (`ADM10-GAP-02`, `SHR08-GAP-03`) | `/pyq-documents/upload` → local disk, no URL | `SuperAdminQuestions.tsx` | **Not implemented** (Web-only CMS) |
| PYQ PDF download / viewing | **Not implemented** (`SHR08-GAP-03`) | No URL field, no `StaticFiles`, no signed URL | None | None |
| Physical OMR sheet grading | **Not implemented (phantom client call)** (`SHR08-GAP-01`) | **No route** | None | Calls `404` `/api/ai-hub/omr/evaluate` |
| v1 Scans & Note attachments | **Backend-only / Deferred** (`GAP-01`) | `/api/v1/scans*`, `/notes/{id}/attachments` | None | Out of MVP scope |
| Smart Notebooks (text/HTML JSON) | **Separate JSON feature** (`STU-14`) | `/api/notebook*` (JSON, not multipart) | `StudentRevisionAndTools.tsx` | Notebook pages |

---

## E. Upload & Storage Workflows

### E.1 Question Image OCR (Ephemeral Processing — Target Hardened Flow)

```mermaid
sequenceDiagram
    autonumber
    actor U as Student
    participant App as Flutter / Web
    participant BE as FastAPI (/api/ai-hub/vision/ocr)
    participant GM as Gemini Vision

    U->>App: Capture camera photo or pick from gallery
    App->>App: Downscale (max 2048px, JPEG q=85) & verify ≤10 MB
    App->>BE: POST /vision/ocr (multipart: image, detectMath, language, textHint?)<br/>+ Bearer + X-Request-Id + CancelToken
    BE->>BE: Enforce Content-Length / streamed byte cap (10 MB → 413)<br/>Verify magic bytes (JPEG/PNG/WebP) & ≥32×32 px → 415/422
    BE->>GM: Run vision OCR in threadpool (no disk write)
    alt Readable (confidence ≥ threshold & text ≥ 8 chars)
        GM-->>BE: {text, confidence, readable, subject}
        BE-->>App: 200 OCRResponse {ocrText, confidence, hasEquations, detectedSubject, requestId}
        App->>U: Show editable extracted text + confidence → user confirms → SSE solve
    else Unreadable / low confidence / provider failure
        GM-->>BE: Low confidence or error
        BE-->>App: 422 (unreadable) or 503 (provider unavailable)
        App->>U: Honest ErrorState ("Upload a sharper photo") — never fabricate OCR text
    end
```

### E.2 Durable PYQ PDF Storage (Target Flow — Fixes `ADM10-GAP-02` / `SHR08-GAP-03`)

```mermaid
flowchart LR
    A["SuperAdmin selects PDF<br/>(client pre-check ≤25 MB)"] --> B["POST /api/superadmin/pyq-documents/upload<br/>multipart/form-data (no manual Content-Type)"]
    B --> C["Stream to temp file in 1 MB chunks<br/>abort at >25 MB with 413"]
    C --> D{"Verify %PDF- magic bytes<br/>& sanitize filename"}
    D -->|Invalid| E["415 / 400 — delete temp file"]
    D -->|Valid| F["Upload stream to Cloud Storage<br/>pyq/{examId}/{year}/{doc_id}.pdf"]
    F --> G["Write Firestore pyq_documents/{doc_id}<br/>with storage_path + sha256 + size_bytes"]
    G --> H["Authorized GET returns short-lived<br/>signed download URL"]
    H --> I["Student / SuperAdmin views or downloads PDF"]
```

---

## F. Upload API Contract

### F.1 `POST /api/ai-hub/vision/ocr`

- **Headers:** `Authorization: Bearer <JWT>`, `Content-Type: multipart/form-data; boundary=...` (**auto-generated by Dio/browser — never hardcode**).
- **Multipart fields:**

| Field | Type | Required | Notes |
|---|---|---|---|
| `image` | Binary file | **Yes** (`422` if missing/empty) | JPEG/PNG/WebP magic bytes; ≥32×32 px; target cap 10 MB (`SHR08-GAP-02`) |
| `detectMath` | Form string `"true"`/`"false"` | No (default `"true"`) | Controls `hasEquations` heuristic |
| `language` | Form string (`en`, `hi`, `mr`, …) | No (default `"en"`) | Output language hint |
| `textHint` | Form string | No | Context only — **never** substituted into OCR output (`ai_hub_admissions_service.py:302`) |

- **Success (`200`, `OCRResponse`):**

```json
{
  "ocrText": "Find the derivative of $x^2 \\sin x$ with respect to $x$.",
  "confidence": 0.94,
  "hasEquations": true,
  "detectedSubject": "Mathematics",
  "boundingBoxes": [],
  "requestId": "ocr_a1b2c3d4e5f6"
}
```

- **Errors:** `401` (unauthenticated), `413` (target size cap), `415` (unsupported/corrupt image), `422` (missing image, <32×32 px, or low-confidence/unreadable text), `503` (Gemini unconfigured/unavailable — surfaced via `OcrUnreadableError` mapping; verify router maps provider outage to `503` rather than `422`).

### F.2 `POST /api/superadmin/pyq-documents/upload`

- **Headers:** `Authorization: Bearer <superadmin JWT>`, auto multipart boundary.
- **Multipart fields:** `file` (PDF, ≤25 MB), `examId` (default `"jee_main"`), `year` (default `2024`), `sourceRef` (optional string).
- **Current success (`200`):**

```json
{
  "status": true,
  "message": "PYQ paper stored as source reference",
  "document": {
    "document_id": "pyqdoc_a1b2c3d4",
    "filename": "jee_main_2024_paper1.pdf",
    "examId": "jee_main",
    "year": 2024,
    "sourceRef": "Uploaded paper: jee_main_2024_paper1.pdf",
    "size_bytes": 2456789,
    "uploaded_at": "2026-12-16T10:30:00+00:00",
    "note": "Stored as source reference. Questions must be transcribed/verified before being marked contentType=official."
  }
}
```

- **Required additive fields (target — `SHR08-GAP-03`):** `storage_path`, `sha256`, and authorized `download_url` (short-lived signed URL) on `pyq_documents/{doc_id}` and a `GET /api/superadmin/pyq-documents/{doc_id}/download-url` (or authorized Student PYQ paper endpoint if papers are student-visible — owner decision).
- **Errors:** `400` (non-`.pdf` filename today; target `413` >25 MB, `415` bad magic bytes), `401`, `403`, `503` (Storage/Firestore write failure).

### F.3 `POST /api/ai-hub/omr/evaluate` — **NOT IMPLEMENTED**

- Called by Flutter `tools_remote_data_source.dart:62` with `omrImage`, `templateId`, `scannedAnswersJson`; documented in `Backend/docs/endpoints.md:1146` but **no FastAPI route exists** (`SHR08-GAP-01`). Returns `404` today. Do not ship UI claiming OMR grading works until the backend route is implemented and tested (or hide the OMR tab).

---

## G. Storage Layout, Metadata & Security Rules

| Storage Tier | Location | Contents | Retention / Access |
|---|---|---|---|
| Ephemeral OCR RAM | FastAPI worker memory only | Uploaded question image bytes + Gemini response | Discarded at end of request; never persisted (`ai_hub_admissions_service.py:282-352`) |
| Local container disk (current, unsafe) | `Backend/local_data/uploads/pyq/{doc_id}_{filename}` | SuperAdmin PYQ PDFs | Lost on container redeploy; not shared across workers; not served over HTTP (`Dockerfile:18-19` creates `local_data/uploads` & `local_data/media`) |
| Cloud Storage (target — `SHR02-GAP-03`) | `gs://{FIREBASE_STORAGE_BUCKET}/pyq/{examId}/{year}/{doc_id}.pdf` | Durable PYQ source PDFs | Private bucket; access only via short-lived backend-signed URLs after RBAC check |
| Firestore metadata | `pyq_documents/{doc_id}`, `curated_flashcards/{card_id}` | PDF metadata / flashcard JSON (no binary blobs in Firestore) | Server-only (`firestore.rules` default-deny) |
| On-device cache (Flutter) | App cache directory (`image_picker` temp files) | Transient camera/gallery copies | Delete temp compressed copies after upload; never store other users' media in shared external storage |

**Upload security rules:**
1. Enforce byte limits **while streaming** (check `Content-Length` early **and** count streamed bytes; never `await file.read()` unbounded).
2. Sniff magic bytes (`%PDF-`, JPEG `FF D8 FF`, PNG `89 50 4E 47`, WebP `RIFF…WEBP`) — never trust filename extension or client `Content-Type` alone.
3. Sanitize filenames (`os.path.basename`, strip control chars) and generate server-side `doc_id`s to prevent path traversal.
4. Guard against Pillow decompression bombs (`Image.MAX_IMAGE_PIXELS`) and cap dimensions.
5. Authorize every upload and every download against the caller's verified role/ownership (`SHR-01`).

---

## H. Flutter Implementation Specification (No Code at This Stage)

1. **Image capture & pre-upload compression (`image_picker_gateway.dart`):**
   - Pass `maxWidth: 2048, maxHeight: 2048, imageQuality: 85` to `pickImage` so 48 MP photos are downscaled before reading into memory.
   - After picking, check file length: if `> 10 MB` (or undecodable/HEIC on older pipelines), compress/transcode to JPEG via a lightweight utility or re-pick; show an inline validation message before upload (`SHR08-GAP-04`).
   - Request camera permission contextually (only when the user taps "Take Photo"); handle permanently denied permissions with an "Open Settings" prompt.
2. **Multipart data source (`ai_hub_remote_data_source.dart`):**
   - Use `MultipartFile.fromFile(path, filename: ..., contentType: DioMediaType('image', 'jpeg'))` (infer `png`/`webp` from magic/extension) — **do not** set a manual `Content-Type` header on the Dio `Options` (let Dio generate the boundary).
   - Pass `CancelToken` from the controller so navigating away cancels the upload; report `onSendProgress` for large files.
   - Map `413` → "Image too large (max 10 MB)", `415` → "Unsupported image format", `422` → "Could not read a clear question — retake in good lighting", `503` → retryable provider outage (`SHR-04`).
3. **Phantom OMR tool (`tools_remote_data_source.dart`, `SHR08-GAP-01`):**
   - Until `/api/ai-hub/omr/evaluate` is implemented on the backend (or explicitly descoped), hide/disable the OMR Grader tab with an honest "Coming soon" label — never let students upload a sheet into a `404`.
4. **iOS permissions (`ios/Runner/Info.plist` — `GAP-05`):**
   - Add `NSCameraUsageDescription` (*"eKLAVYA uses your camera to scan questions for Snap & Solve and Hermes OCR."*) and `NSPhotoLibraryUsageDescription` (*"eKLAVYA accesses your photo library so you can upload question images for AI solving."*) before any iOS build.
5. **PDF download & viewing (once backend signed URLs exist):**
   - Download authorized PYQ PDFs via authenticated FastAPI download-url endpoint to the app documents/cache directory, then open with a PDF viewer plugin (owner approval required) or system share sheet; never embed Admin credentials in URLs.

---

## I. Implementation Steps

| Step | Task | Expected output | Dependencies |
|---|---|---|---|
| 1 | **Bound `/vision/ocr` uploads (`SHR08-GAP-02`):** In `sathee_ai_router.py:73-97`, check `Content-Length` and stream `image.read(chunk_size)` up to `MAX_UPLOAD_MB` (10 MB → `413`); verify magic bytes & `Image.MAX_IMAGE_PIXELS`; map `AIProviderUnavailableError` to `503` distinctly from `422` unreadable image | Oversized/malicious uploads rejected before RAM exhaustion; honest `413`/`415`/`422`/`503` codes | `SHR-03` Step 2 |
| 2 | **Resolve phantom OMR endpoint (`SHR08-GAP-01`):** Either implement `POST /api/ai-hub/omr/evaluate` in `sathee_ai_router.py` per `Backend/docs/endpoints.md:1146` with real image/JSON grading tests, or remove/hide the Flutter OMR tab (`tools_remote_data_source.dart:62`) | Zero client calls to nonexistent endpoints | Owner scope decision |
| 3 | **Move PYQ PDFs to Cloud Storage with streaming & signed URLs (`ADM10-GAP-02`, `SHR08-GAP-03`, `SHR02-GAP-03`):** Stream upload to temp file with 25 MB cap + `%PDF-` check; upload to `FIREBASE_STORAGE_BUCKET`; persist `storage_path` + `sha256` in `pyq_documents`; add authorized signed download-url endpoint; remove or implement `POST /pyq-documents` `400` stub | Uploaded PDFs survive redeploys and can be opened by authorized users | `SHR-02` Steps 2 & 6 |
| 4 | **Harden Flutter picker & multipart uploads (`SHR08-GAP-04`):** Add `maxWidth`/`maxHeight: 2048`, file-size pre-check, explicit `DioMediaType`, `CancelToken`, and upload progress in `image_picker_gateway.dart` & `ai_hub_remote_data_source.dart` | Fast, cancellable mobile uploads without OOM or boundary bugs | Step 1 |
| 5 | **Fix Web PDF upload & add progress/download (`SHR08-GAP-05`):** Remove manual `'Content-Type': 'multipart/form-data'` in `SuperAdminQuestions.tsx:148`; add client-side 25 MB check, upload progress bar, real exam/year selectors, and "View PDF" link | Reliable Web PDF upload with visible progress and retrieval | Step 3 |
| 6 | **Add iOS usage descriptions (`GAP-05`):** Add `NSCameraUsageDescription` & `NSPhotoLibraryUsageDescription` to `Android_App/ios/Runner/Info.plist` | Camera & gallery work on iOS without crash | None |
| 7 | **Run upload & storage test matrix (§J):** Test oversized/corrupt files, path traversal, OCR confidence, offline cancel, PDF persistence across restart, and iOS/Android permissions | Evidence recorded per `STU-24`, `PAR-20`, `ADM-22` | Steps 1–6 |

---

## J. Testing & Acceptance Criteria

| ID | Scenario | Type | Pass Criteria |
|---|---|---|---|
| `SHR08-T01` | Oversized OCR image (>10 MB) & oversized PDF (>25 MB) | Backend API | Rejected with `413` **before** full body is buffered into worker RAM (`SHR08-GAP-02`, `ADM10-GAP-02`) |
| `SHR08-T02` | Spoofed extension (`evil.pdf` containing text/EXE; `x.png` containing GIF/script) | Backend API | Magic-byte check rejects with `415`; zero files written to Storage/disk |
| `SHR08-T03` | Path-traversal filename (`../../etc/passwd.pdf`) | Backend API | Sanitized to basename + server UUID; cannot escape upload prefix |
| `SHR08-T04` | Valid question photo OCR | Backend + Android/iOS device | Returns real `ocrText`, `confidence`, `detectedSubject`, `requestId`; **no** file left in `local_data` or Firestore |
| `SHR08-T05` | Blurry / blank / <32×32 image & Gemini outage | Backend + widget | `422` unreadable message for bad image; `503` retryable error for provider outage; never fabricates question text |
| `SHR08-T06` | Cancel OCR upload mid-flight | Flutter widget + Web test | `CancelToken` / `AbortController` aborts request; no late setState or stale result overwrite |
| `SHR08-T07` | PYQ PDF upload → restart → download (`SHR08-GAP-03`) | 2-worker staging + Web | Upload PDF on worker 1 → restart both workers → retrieve signed URL on worker 2 → downloads identical bytes (`sha256` match) |
| `SHR08-T08` | Non-admin PYQ upload / download | Backend RBAC | Student/Parent/unauthenticated → `403`/`401` on admin upload; download URL requires authorized principal |
| `SHR08-T09` | OMR Grader contract (`SHR08-GAP-01`) | Contract test | Either `/api/ai-hub/omr/evaluate` returns real graded results for all 3 templates, or Flutter UI exposes no OMR upload entry point |
| `SHR08-T10` | iOS camera & gallery permissions (`GAP-05`) | iOS simulator/device | Tapping camera/gallery shows system prompt with eKLAVYA description and opens picker without crash |
| `SHR08-T11` | Android camera & high-res photo | Physical Android device | 48 MP photo downscaled to ≤2048 px; upload completes over throttled 3G without OOM |
| `SHR08-T12` | Web Axios multipart boundary (`SHR08-GAP-05`) | Web DOM + staging | `SuperAdminQuestions` PDF upload sends valid `multipart/form-data; boundary=...` header automatically |

---

## K. Gaps & Recommendations

### Confirmed Issues

1. **`SHR08-GAP-01` (P1 — Flutter OMR Grader calls nonexistent `POST /api/ai-hub/omr/evaluate`):**
   - **Evidence:** `Android_App/lib/features/tools/data/datasources/tools_remote_data_source.dart:62` POSTs to `/api/ai-hub/omr/evaluate`; `sathee_ai_router.py` (202 lines) registers only `/vision/ocr`, `/chat/stream`, `/qa/generate-similar-questions`, `/rank/predict`, `/colleges/cutoffs`. Grep across `Backend/*.py` finds zero OMR routes despite `Backend/docs/endpoints.md:1146`.
   - **Required fix:** Step 2 (implement or hide).

2. **`SHR08-GAP-02` (P1 — `/api/ai-hub/vision/ocr` buffers unbounded uploads into RAM):**
   - **Evidence:** `sathee_ai_router.py:82` executes `img_bytes = await image.read()` with no size check; `MAX_UPLOAD_MB` (`core/config.py:139`) is never applied to this route.
   - **Required fix:** Step 1.

3. **`ADM10-GAP-02` / `SHR08-GAP-03` (P1 — PYQ PDF upload buffers before size check, uses ephemeral local disk, and stores no retrievable URL):**
   - **Evidence:** `superadmin_router.py:1642-1646` reads full body before the 25 MB check; writes to `local_data/uploads/pyq/`; `meta` (`:1647-1656`) has no `path`/`url`; `main.py` has no `StaticFiles` mount.
   - **Required fix:** Step 3.

4. **`GAP-05` (P1 — Missing iOS camera/photo permission strings):**
   - **Evidence:** `Android_App/ios/Runner/Info.plist` contains neither `NSCameraUsageDescription` nor `NSPhotoLibraryUsageDescription` while `image_picker` is used.
   - **Required fix:** Step 6.

5. **`SHR08-GAP-04` / `SHR08-GAP-05` (P2 — Uncompressed high-res Flutter uploads without cancel/MIME; manual multipart header in Web PDF upload):**
   - **Evidence:** `image_picker_gateway.dart:18, 22` omits `maxWidth`/`maxHeight`; `ai_hub_remote_data_source.dart:38-50` lacks `CancelToken`, size guard, and explicit `contentType`; `SuperAdminQuestions.tsx:147-149` sets `'Content-Type': 'multipart/form-data'` manually.
   - **Required fix:** Steps 4–5.

### Recommendations & Assumptions (Not Confirmed Bugs)

- **Recommendation:** Keep question OCR images **ephemeral** (never store student photos of handwritten work unless the student explicitly saves them to a notebook with consent — DPDP data-minimization).
- **Recommendation:** Re-encode uploaded images to strip EXIF GPS/device metadata before any persistent storage or third-party vision call where feasible.
- **Assumption:** Smart Notebooks (`STU-14`) store rich text/HTML via JSON `/api/notebook*`, not multipart file attachments; v1 `/scans` and `/notes/{id}/attachments` remain out of MVP scope until `GAP-01` is resolved.
- **Recommendation:** Add a shared `UploadValidator` utility on the backend so every current and future multipart route enforces streaming byte caps, magic-byte checks, and filename sanitization consistently.
