# Student Module — Snap & Solve (Vision OCR & Question Capture)

## A. Module Information

| Field | Value |
|---|---|
| **Module name** | Snap & Solve (Camera/Gallery Question Capture, Strict Gemini Vision OCR & Editable LaTeX Review) |
| **Persona** | Student |
| **Module ID** | `STU-13` |
| **Priority** | **P1** |
| **Dependencies** | `STU-01` (`01_STUDENT_AUTHENTICATION.md` — JWT), `STU-03` (language preference), `STU-12` (`12_STUDENT_AI_HUB.md` — hosts the Snap & Solve tab and streams the extracted question), `STU-16` (`16_STUDENT_HERMES_AI.md` — optional handoff to syllabus-aware mentor), Phase 5 Shared Modules (`FILE_UPLOAD_AND_STORAGE.md`, `AI_INTEGRATION.md`) |
| **Current implementation status** | **Backend:** Implemented with strict validation (`POST /api/ai-hub/vision/ocr`), but **requires live `HERMES_MOCK=false` + `GOOGLE_API_KEY`** (`422` in mock mode) and **masks provider/config failures as `422` instead of `503`** · **Web:** Camera/gallery OCR in `StudentMentor.tsx` · **Flutter:** **Partially implemented** (`ImagePickerGateway` + `_SnapSolveTab` + `extractText()` work on Android, but **stale previous OCR text persists across new image picks** (`STU13-GAP-01`, P2), **no client-side downscaling/HEIC conversion** (`STU13-GAP-02`, P2), **no camera-permission rationale/settings handling** (`STU13-GAP-03`, P2), and **iOS `Info.plist` lacks camera/photo usage keys** (`GAP-05`, P1 — crash on iOS)) |
| **Source files analysed** | `Backend/routers/sathee_ai_router.py`, `Backend/services/ai_hub_admissions_service.py`, `Backend/models/marks_sathee_models.py`, `Frontend_Website/src/pages/student/StudentMentor.tsx`, `Android_App/lib/features/ai_hub/data/datasources/{image_picker_gateway,ai_hub_remote_data_source}.dart`, `Android_App/lib/features/ai_hub/data/dtos/ai_hub_dtos.dart`, `Android_App/lib/features/ai_hub/data/repositories/ai_hub_repository_impl.dart`, `Android_App/lib/features/ai_hub/presentation/controllers/ai_hub_controller.dart`, `Android_App/lib/features/ai_hub/presentation/pages/ai_hub_page.dart`, `Android_App/android/app/src/main/AndroidManifest.xml`, `Android_App/ios/Runner/Info.plist` |

---

## B. Module Purpose

- **Why it exists:** Students solving JEE/NEET problems on paper, coaching handouts, or printed books should not have to type complex equations (`\int`, `\frac`, matrices, organic structures) into a phone keyboard.
- **Problem it solves:** Converts a photo of a printed or handwritten question into editable LaTeX text via a **strict transcription-only** Gemini Vision call, lets the student verify/correct the text before sending it to the AI solver, and prevents hallucinated OCR (unreadable/blurry/low-confidence images are rejected rather than guessed).
- **Who uses it:** Authenticated students (Free and Premium — `/api/ai-hub/vision/ocr` has **no** Premium entitlement check on the backend; it only requires a valid JWT).
- **Expected outcome:** A clear photo is captured (camera or gallery), validated on-device for size/format, uploaded as multipart form-data, transcribed with LaTeX intact, reviewed by the student in an editable field, and passed to `POST /api/ai-hub/chat/stream` (`STU-12`) for step-by-step or Socratic explanation.

---

## C. Existing Application Analysis

### C.1 Backend Router (`Backend/routers/sathee_ai_router.py:69-103`)
- **`POST /api/ai-hub/vision/ocr`** (`vision_ocr`):
  - **Auth:** `_principal_from_authorization(authorization)` — accepts any valid Student/Parent/Admin JWT; **no** `require_premium_feature` check (Free students can use OCR).
  - **Multipart fields:**
    - `image`: `Optional[UploadFile] = File(default=None)` — required in practice. Missing or empty file → `422 "No image received. Upload a photo in the multipart 'image' field — a text hint alone cannot be OCR'd."` (`lines 84-88`).
    - `detectMath`: `bool = Form(default=True)`.
    - `language`: `str = Form(default="en")`.
    - `textHint`: `Optional[str] = Form(default=None)`.
  - **Execution:** `run_in_threadpool(service.extract_ocr, image_bytes=img_bytes, filename=fname, detect_math=detectMath, language=language, text_hint=textHint)`.
  - **Error mapping:** `OcrUnreadableError` (subclass of `ValueError`, `ai_hub_admissions_service.py:184`) and any `ValueError` from `_inspect_image` → **`422 Unprocessable Entity`** with `detail = str(exc)`.

### C.2 Backend Service (`Backend/services/ai_hub_admissions_service.py`)
- **Mock-mode gate (`line 41`, `lines 299-300`):**
  - `AI_HUB_MOCK = os.getenv("HERMES_MOCK", "false").lower() == "true"`.
  - If `HERMES_MOCK=true`, `extract_ocr` raises `OcrUnreadableError("Vision OCR is unavailable. Please try again later.")` → **`422`**.
  - **OCR cannot succeed in mock mode.** Live testing requires `HERMES_MOCK=false` and a valid `GOOGLE_API_KEY`.
- **Image inspection (`_inspect_image`, `lines 191-235`; size gate `lines 293-296`):**
  - Minimum byte length **24 bytes** (`< 24` → *"The uploaded file is empty or truncated. Upload a clear PNG or JPEG photo."*).
  - Magic-byte format detection (no extension trust):
    - **PNG** (`\x89PNG\r\n\x1a\n`, requires `IHDR` chunk).
    - **JPEG** (`\xff\xd8\xff`, walks SOF0–SOF15 markers for width/height; truncated JPEGs rejected).
    - **GIF** (`GIF87a` / `GIF89a`).
    - **WebP** (`RIFF....WEBP` with `VP8X`, `VP8 `, or `VP8L`; other encodings rejected).
    - **BMP** (`BM`).
  - **Not supported:** HEIC/HEIF (iOS camera default), PDF, TIFF, SVG → `422 "Unsupported file format. Upload a PNG, JPEG, WebP, GIF, or BMP image."`
  - Minimum dimensions: **width ≥ 32 px and height ≥ 32 px** (`lines 293-296`).
- **Gemini Vision call (`_call_gemini_vision`, `lines 247-280`):**
  - Model: `os.getenv("GEMINI_MODEL", "gemini-2.5-flash-lite")`, `temperature=0.0`, `response_mime_type="application/json"`.
  - Prompt is strictly **transcription-only**: *"Do not solve it, do not add outside facts, and do not guess illegible words. Preserve mathematical expressions in LaTeX (`$...$` inline, `$$...$$` display)."* Returns `{readable, confidence, subject, text}`.
  - **`textHint` is intentionally ignored** (`lines 302-303`): *"text_hint is intentionally never injected into the OCR prompt or used as a fallback: the uploaded image is the sole source of truth."*
- **Quality gate & response (`lines 304-353`):**
  - Confidence clamped to `[0.0, 1.0]`.
  - Rejected with `422` if `readable == false`, `len(extracted_text.strip()) < 8`, or `confidence < MIN_OCR_CONFIDENCE` (`0.45`, line 188).
  - **Provider/config exception handling (`lines 304-312`):** Any Gemini exception (missing `GOOGLE_API_KEY`, quota, network, invalid model) is caught and re-raised as `OcrUnreadableError("Could not read text from this image. Please upload a sharper, well-lit photo of the full question.")` → **`422`** (unlike `/chat/stream`, there is **no `503` provider preflight** here — `STU13-GAP-04`).
  - `hasEquations`: true when `detectMath` is true and text contains `$`, `\`, `=`, `^`, `/`, `+`, or `-`.
  - `detectedSubject`: normalized Gemini subject (`Physics` | `Chemistry` | `Mathematics` | `Biology`), falling back to keyword heuristic `detect_subject_from_text` (`lines 43-52`, which defaults to `"Physics"` if no keyword matches).
  - Returns `OCRResponse` (`marks_sathee_models.py:467-477`): `ocrText`, `confidence` (rounded to 3 decimals), `hasEquations`, `detectedSubject`, `boundingBoxes=[]` (always empty), `requestId="ocr_<hex12>"`, `imageSha256`.

### C.3 Existing Flutter Implementation
- **Image picking (`image_picker_gateway.dart`):**
  - `pickFromCamera()` → `ImagePicker().pickImage(source: ImageSource.camera, imageQuality: 85)`.
  - `pickFromGallery()` → `ImagePicker().pickImage(source: ImageSource.gallery, imageQuality: 85)`.
  - **No `maxWidth`/`maxHeight` constraints** (a 48 MP camera photo can be ~4000×3000 px and several MB), and **no HEIC→JPEG conversion** (iOS camera/gallery may return `.heic`, which backend `_inspect_image` rejects).
- **Remote data source (`ai_hub_remote_data_source.dart:32-52`):**
  - Builds `FormData` with `MultipartFile.fromFile(imageFile.path, filename: basename)`, `'detectMath': 'true'`, `'language': language` (defaults to `'en'`), and optional `'textHint'` if non-empty.
  - Posts to `/api/ai-hub/vision/ocr` and parses `OcrResultDto.fromJson`.
- **DTO (`ai_hub_dtos.dart:11-33`):**
  - Keeps `ocrText` (camel/snake fallback), `confidence` (`_toDouble`), `hasEquations` (bool), `detectedSubject` (defaults to `'Physics'` if null).
  - Drops `requestId`, `imageSha256`, `success`, `status`, `message`, `boundingBoxes`.
- **Controller (`ai_hub_controller.dart:127-165`):**
  - `pickImage({required bool fromCamera})`: calls gateway; if non-null, sets `selectedImagePath`, clears `ocrResult` and `ocrError` — **does not clear `editableText`, `streamBuffer`, or `streamStatus`** (`STU13-GAP-01`).
  - `extractText()`: guards `path == null || state.isExtractingOcr`; sets `isExtractingOcr = true`; calls `repository.extractOcr(imageFile: File(path), textHint: state.editableText)`; on success sets `ocrResult`, `editableText = data.ocrText`, `subject = data.detectedSubject`; on failure sets `ocrError = error.message`.
- **UI (`ai_hub_page.dart:107-222`, `_SnapSolveTab`):**
  - `Take Photo` & `Choose from Gallery` `GlassButton`s.
  - 180 px `Image.file(..., fit: BoxFit.cover)` preview with `errorBuilder` fallback.
  - `Extract Text (Vision OCR)` primary button (loading state `Extracting…`).
  - `ErrorState(title: 'OCR failed', message: state.ocrError!, onRetry: controller.extractText)`.
  - Subject `StatusPill` + confidence % + `• equations detected` caption.
  - Editable `TextField(maxLines: 4)` bound to `ocrTextController` (`onChanged: controller.onEditableTextChanged`), visible **only when `state.ocrResult != null`**.
- **Platform permissions:**
  - `Android_App/android/app/src/main/AndroidManifest.xml`: declares `android.permission.INTERNET` and `android.permission.CAMERA`.
  - `Android_App/ios/Runner/Info.plist`: **missing `NSCameraUsageDescription` and `NSPhotoLibraryUsageDescription`** → immediate iOS crash on camera/gallery access (`GAP-05`).

---

## D. Feature Inventory

| Feature | Description | User action | Expected behaviour | Status | Backend dependency | Permission | Known gaps |
|---|---|---|---|---|---|---|---|
| Camera Capture | Photograph a question from textbook/paper | Tap `Take Photo` | Camera opens; captured JPEG attached for preview | Partially implemented | `image_picker` + `POST /api/ai-hub/vision/ocr` | Student JWT + OS camera permission | iOS crashes (missing `Info.plist` keys, `GAP-05`); no permission-denied rationale/settings deep-link |
| Gallery Pick | Select existing photo/screenshot | Tap `Choose from Gallery` | Photo picker returns image for preview | Partially implemented | `image_picker` + `/vision/ocr` | Student JWT | iOS plist key missing; HEIC files rejected by backend (`STU13-GAP-02`) |
| Client-Side Image Validation | Check file size/format/dimensions before upload | Pick image | Warn immediately on tiny (<32×32) or unsupported format; downscale huge images | **Not implemented** | `_inspect_image` rules (`≥32×32`, PNG/JPEG/WebP/GIF/BMP) | — | Full-res upload wastes bandwidth/memory; HEIC fails late on server (`STU13-GAP-02`) |
| Vision OCR Transcription | Extract printed/handwritten question + LaTeX | Tap `Extract Text (Vision OCR)` | Returns `ocrText`, `confidence ≥ 0.45`, `detectedSubject`, `hasEquations` | Fully implemented (live key only) | Gemini `gemini-2.5-flash-lite` (`temperature=0.0`) | Student JWT | Mock mode (`HERMES_MOCK=true`) always returns `422`; missing key returns `422` instead of `503` (`STU13-GAP-04`) |
| Stale-Text Prevention | Ensure extracted text always matches current photo | Pick a second photo after a successful OCR | Previous `ocrText`/stream cleared until new OCR succeeds | **Broken (P2)** | Client state | — | `pickImage` keeps old `editableText` while hiding text field → Explain can send previous question (`STU13-GAP-01`) |
| Editable LaTeX Review | Inspect and correct OCR transcription before solving | Edit extracted text | Changes update `effectiveQuery` without cursor jump | Partially implemented | `effectiveQuery` → `/chat/stream` (`STU-12`) | Student JWT | Cursor reset on sync (`STU12-GAP-03`, fixed in `STU-12`) |
| Confidence & Subject Feedback | Show OCR confidence and detected subject | View post-OCR metadata | Display subject pill + confidence % + equations badge | Fully implemented | `OCRResponse.{confidence,detectedSubject,hasEquations}` | — | Heuristic fallback defaults unknown subjects to `Physics` (P3) |
| Solve Handoff | Stream explanation for reviewed question | Tap `Explain Doubt` | Sends reviewed `editableText` to `/api/ai-hub/chat/stream` | Partially implemented | `POST /api/ai-hub/chat/stream` (`STU-12`) | Student JWT | Blocked by `STU12-GAP-01` (SSE `error` events swallowed) until `STU-12` fix |
| Save to Notebook / Hermes | Persist question or continue in syllabus chat | Tap Save / Ask Hermes | Saves reviewed question to notebook (`STU-14`) or pre-fills Hermes (`STU-16`) | **Not implemented (in Snap tab)** | `smart_notebooks` / `hermes_sessions` | Student JWT | No direct handoff button in `_SnapSolveTab` |

---

## E. Screen-by-Screen Documentation

### E.1 Snap & Solve Workspace (`/child/ai-hub`, tab index `0`)

1. **Screen name & purpose:** `AiHubPage` → `_SnapSolveTab` — capture a question image, extract verified LaTeX via Vision OCR, review/edit, and stream an explanation.
2. **Entry point:**
   - `ChildShellPage` → `More` sheet → `AI Hub` (defaults to `activeTab = 0`).
   - Proposed: deep link `/child/ai-hub?tab=snap&autocapture=true` from Dashboard quick action (`STU-02`).
3. **Navigation destinations:**
   - Back → `/child/dashboard`.
   - `Ask Hermes with this question` (proposed) → `/child/mentor` (`STU-16`) with `editableText` pre-filled.
   - `Save to Smart Notebook` (proposed) → `/child/notebooks` (`STU-14`).
4. **UI layout (Light Lavender Luxury theme):**
   - **Capture card (frosted white glass):** two equal-width buttons `Take Photo` (camera icon) and `Choose from Gallery` (gallery icon); subtle dashed drop-zone placeholder when no image is selected.
   - **Preview card:** rounded (`borderRadius: 16`) image preview (`height: 220`, `BoxFit.contain` inside soft lavender backdrop so full equations aren't cropped — current `BoxFit.cover` at 180 px crops top/bottom of tall questions), with a `Retake` / `Remove` icon button in the top-right corner.
   - **Primary action:** full-width gradient `Extract Text (Vision OCR)` button (`Icons.document_scanner_rounded`).
   - **Metadata row (after OCR):** `StatusPill(subject)` + `Confidence: 94%` + `• equations detected` chip.
   - **Review card:** label `Review & edit extracted question` + multiline `GlassTextField` (`minLines: 4`, `maxLines: 10`, monospace/LaTeX-aware) + live LaTeX preview toggle (optional).
   - **Solver controls (shared with `STU-12`):** Mode (`Step-by-Step` | `Socratic Hint`) + gradient `Explain Doubt` / `Stop` button.
   - **Stream viewer (shared with `STU-12`):** staged SSE response with LaTeX rendering.
5. **Header & app bar:** `AppBar` title `AI Doubt Hub`; segmented control `Snap & Solve` | `Text Doubt` pinned below app bar.
6. **Buttons & actions:**
   - `Take Photo`, `Choose from Gallery`: invoke picker; show permission rationale sheet first if needed.
   - `Retake` / `Remove`: clears `selectedImagePath`, `ocrResult`, `ocrError`, `editableText`, and prior `streamBuffer`.
   - `Extract Text`: disabled while `isExtractingOcr` or no image selected.
   - `Explain Doubt`: enabled only when `!isExtractingOcr && effectiveQuery.isNotEmpty` **and** (`ocrResult != null` when on Snap tab, or user explicitly typed manual text in review field).
7. **Forms & validation rules:**
   - **File format (client pre-check):** allow JPEG, PNG, WebP; if `.heic`/`.heif` (iOS), transcode to JPEG (`imageQuality: 85`) before setting `selectedImagePath`.
   - **Dimensions:** reject `< 32×32` px client-side with *"Image is too small. Please take a closer, clearer photo."*
   - **File size (client target):** downscale longest edge to `≤ 2048 px` before upload (keeps text sharp while avoiding multi-MB uploads and `Image.file` memory spikes); backend accepts any size ≥ 32×32, but mobile data/memory safety requires a cap.
   - **OCR review:** `effectiveQuery` must be ≥ 8 trimmed characters before `Explain Doubt` (matches backend `len(extracted) < 8` OCR rejection).
8. **Loading state:**
   - During OCR: button shows spinner + `Extracting…`, preview gets a subtle scanning shimmer overlay, inputs remain scrollable but `Explain` is disabled.
   - During stream: `analyzing` shimmer → token-by-token LaTeX rendering (`STU-12`).
9. **Empty state:**
   - Before capture: soft lavender illustration + *"Snap a clear, well-lit photo of your question — equations and handwriting supported."*
   - After capture, before OCR: preview shown; hint *"Tap Extract Text to read the question."*
10. **Error state (map backend `detail` verbatim + actionable hint):**
    - **Permission denied (first time):** inline banner *"Camera access is needed to snap questions. You can also choose from Gallery."*
    - **Permission permanently denied:** dialog with `Open Settings` (`openAppSettings()`) and `Choose from Gallery` fallback.
    - **`422` — Mock mode** (`"Vision OCR is unavailable. Please try again later."`): show service-unavailable message; **do not** tell the student to retake a perfectly good photo (see `STU13-GAP-04`).
    - **`422` — Blurry / low confidence / < 8 chars** (`"No clear question could be read…"`): show error banner, keep preview, offer `Retake Photo` and `Edit manually` (lets student type into the review field even when OCR fails — currently impossible because `TextField` is hidden when `ocrResult == null`).
    - **`422` — Unsupported format (HEIC):** auto-convert before upload; if conversion fails, explain *"This photo format isn't supported. Please save as JPEG and retry."*
    - **Offline / timeout:** *"No internet connection. Check your network and retry."* Keep selected image in memory for one-tap retry.
    - **iOS crash (missing plist keys):** fixed via `Info.plist` (`GAP-05`), not a runtime UI state.
11. **Success state:**
    - OCR success → subject pill + confidence + editable LaTeX text populated; focus remains out of keyboard until student taps field.
    - Solve success → `[DONE]` → `Completed` pill + `Copy`, `Save to Notebook`, `Ask Follow-up`.
12. **Responsive behaviour:**
    - **Phone (<600 dp):** single scrollable column; Capture → Preview → Extract → Review → Controls → Stream.
    - **Tablet / landscape (≥900 dp):** left pane (40%) = capture, preview, and solver controls; right pane (60%) = review field + streamed solution.
13. **Accessibility requirements:**
    - `Take Photo` / `Choose from Gallery` / `Extract Text` touch targets ≥ 48×48 dp with semantic labels.
    - Confidence percentage exposed as text (`Semantics(label: 'OCR confidence 94 percent')`).
    - OCR error banner uses `Semantics(liveRegion: true)` so screen readers announce rejection reasons.
    - Editable review field has explicit `labelText: 'Extracted question (editable)'` and sufficient contrast (`#30204F` on white glass).
14. **API calls triggered:**
    - `POST /api/ai-hub/vision/ocr` (multipart upload).
    - `POST /api/ai-hub/chat/stream` (SSE, when `Explain Doubt` tapped — see `STU-12`).
15. **Data displayed:** local image preview; `detectedSubject`, `confidence`, `hasEquations`, editable `ocrText`; streamed `reasoning`/`solution` markdown+LaTeX.
16. **Permission requirements:**
    - App-level: authenticated Student JWT (`Authorization: Bearer <token>`). **Free plan allowed** (no Premium gate on `/vision/ocr`).
    - OS-level: Camera permission (for `Take Photo`); Photo Library permission on iOS / Photo Picker on Android 13+.

### E.2 Snap & Solve State Machine (Required Fix for `STU13-GAP-01`)

```mermaid
stateDiagram-v2
    [*] --> Empty
    Empty --> PermissionPrompt: Tap "Take Photo"
    PermissionPrompt --> SettingsDialog: Permanently denied
    PermissionPrompt --> Empty: Denied once (banner + Gallery fallback)
    PermissionPrompt --> PreviewReady: Camera returns JPEG
    Empty --> PreviewReady: Gallery pick (HEIC converted to JPEG)
    PreviewReady --> PreviewReady: Retake / Remove (clears old OCR text & stream!)
    PreviewReady --> Extracting: Tap "Extract Text"
    Extracting --> ReviewReady: 200 OK (confidence >= 0.45, len >= 8)
    Extracting --> ReviewError: 422 blurry / mock unavailable / offline
    ReviewError --> Extracting: Retry (same image)
    ReviewError --> PreviewReady: Retake / Manual edit enabled
    ReviewReady --> ReviewReady: Student edits LaTeX
    ReviewReady --> Streaming: Tap "Explain Doubt" (STU-12 SSE)
    Streaming --> Solved: [DONE] without error event
    Streaming --> StreamError: stage: "error" (STU-12 fix)
```

---

## F. API Documentation

| Method | Endpoint | Auth & role | Params / body | Success response | Error responses | Screen | Failure behavior |
|---|---|---|---|---|---|---|---|
| `POST` | `/api/ai-hub/vision/ocr` | Any valid JWT (`Authorization: Bearer <token>`); Student (Free & Premium) | **Multipart/form-data:** `image` (file, required in practice; PNG/JPEG/WebP/GIF/BMP, ≥24 bytes, ≥32×32 px), `detectMath` (`bool`, default `true`), `language` (`string`, default `"en"`), `textHint` (`string?`, accepted but **ignored by backend**) | `200 OK` → `OCRResponse` (see JSON below) | `401` (missing/invalid token), `422` (no image, <24 bytes, corrupt/truncated image, unsupported format incl. HEIC, <32×32 px, `HERMES_MOCK=true`, Gemini/API-key failure, `readable=false`, `<8` chars, or `confidence < 0.45`) | `AiHubPage` (`_SnapSolveTab`) | Show `detail` message in `ErrorState`; keep image for retry; enable manual text entry fallback |
| `POST` | `/api/ai-hub/chat/stream` | Student JWT | JSON `{ query, subject, exam, language, mode, conversationId? }` | `200 text/event-stream` (`analyzing` → `reasoning` → `solution` → `[DONE]`) | `503` preflight, `401`, `422`, in-stream `stage: "error"` | `AiHubPage` (shared stream viewer, `STU-12`) | Surface `error` event (never silent `done`) |

### Actual Success Response (`200 OK`, `OCRResponse` — `Backend/models/marks_sathee_models.py:467-477`)

```json
{
  "success": true,
  "status": 200,
  "message": "OCR text extraction completed.",
  "ocrText": "Find the derivative of $f(x) = x^3 - 3x^2 + 2$ at $x = 2$.",
  "confidence": 0.96,
  "hasEquations": true,
  "detectedSubject": "Mathematics",
  "boundingBoxes": [],
  "requestId": "ocr_a1b2c3d4e5f6",
  "imageSha256": "9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08"
}
```

### Actual Error Responses

| Scenario | Status | Response body (`detail`) | Source |
|---|---|---|---|
| Missing/empty `image` | `422` | `{"detail": "No image received. Upload a photo in the multipart 'image' field — a text hint alone cannot be OCR'd."}` | `sathee_ai_router.py:84-88` |
| File `< 24` bytes / truncated PNG or JPEG | `422` | `{"detail": "The uploaded file is empty or truncated. Upload a clear PNG or JPEG photo."}` (or `"Invalid or truncated JPEG image…"`) | `ai_hub_admissions_service.py:193-217` |
| HEIC / TIFF / unknown format | `422` | `{"detail": "Unsupported file format. Upload a PNG, JPEG, WebP, GIF, or BMP image."}` | `ai_hub_admissions_service.py:235` |
| Width or height `< 32` px | `422` | `{"detail": "The image is too small or blank to read a question. Upload a clearer, larger photo."}` | `ai_hub_admissions_service.py:293-296` |
| `HERMES_MOCK=true` | `422` | `{"detail": "Vision OCR is unavailable. Please try again later."}` | `ai_hub_admissions_service.py:299-300` |
| Missing `GOOGLE_API_KEY` / Gemini network or quota error | `422` | `{"detail": "Could not read text from this image. Please upload a sharper, well-lit photo of the full question."}` | `ai_hub_admissions_service.py:308-312` |
| Blurry, blank, unreadable, `< 8` chars, or `confidence < 0.45` | `422` | `{"detail": "No clear question could be read from this image. Please upload a sharper, well-lit photo showing the complete question."}` | `ai_hub_admissions_service.py:321-324` |

### End-to-End Sequence Diagram

```mermaid
sequenceDiagram
    autonumber
    participant S as Student
    participant UI as _SnapSolveTab
    participant C as AiHubController
    participant IP as ImagePickerGateway
    participant DS as AiHubRemoteDataSource
    participant API as FastAPI /api/ai-hub/vision/ocr
    participant G as Gemini Vision (gemini-2.5-flash-lite)

    S->>UI: Tap "Take Photo" (or "Choose from Gallery")
    UI->>IP: pickFromCamera() / pickFromGallery()
    alt Permission permanently denied
        IP-->>UI: null / denied
        UI-->>S: Rationale dialog + "Open Settings" (or Gallery fallback)
    else Image returned
        IP-->>C: XFile (downscale to <=2048px, convert HEIC->JPEG [FIX])
        C->>C: pickImage: set path, clear ocrResult, ocrError, editableText & stream [FIX]
        C-->>UI: 220px BoxFit.contain preview
        S->>UI: Tap "Extract Text (Vision OCR)"
        UI->>C: extractText()
        C->>DS: extractOcr(imageFile, language)
        DS->>API: POST multipart (image, detectMath=true, language)
        API->>API: _inspect_image: bytes>=24, format, width/height>=32
        alt HERMES_MOCK=true or invalid image
            API-->>DS: 422 { detail }
            DS-->>C: ApiFailure(message)
            C-->>UI: ErrorState(detail) + Retake / Manual edit
        else Live Gemini call
            API->>G: Strict transcription prompt + image bytes (temp=0.0)
            G-->>API: { readable, confidence, subject, text (LaTeX) }
            alt readable=false or len<8 or confidence<0.45
                API-->>DS: 422 { detail: "No clear question could be read..." }
                DS-->>C: ApiFailure(message)
                C-->>UI: ErrorState + keep image for retry
            else Valid transcription
                API-->>DS: 200 OCRResponse { ocrText, confidence, hasEquations, detectedSubject, requestId }
                DS-->>C: OcrResultDto
                C-->>UI: Subject pill + confidence + editable LaTeX field
                S->>UI: Verify/edit text -> Tap "Explain Doubt"
                UI->>UI: Stream via POST /api/ai-hub/chat/stream (STU-12)
            end
        end
    end
```

---

## G. Database Documentation

- **Stateless OCR endpoint:** `POST /api/ai-hub/vision/ocr` performs **no Firestore reads or writes**. It computes `imageSha256` and `requestId` in memory and returns them without persisting the image or extracted text.
- **No Firebase Storage usage:** Images are uploaded directly as multipart bytes in the HTTPS request body to FastAPI and forwarded in-memory to Gemini Vision. They are **not** written to Firebase Cloud Storage.
- **Where data is persisted downstream (only on explicit user action):**
  - `smart_notebooks` / `smart_notebook_pages` — if the student saves the reviewed question (`STU-14`).
  - `error_notebook` — if the student later gets a linked practice question wrong (`STU-08` / `STU-14`).
  - `hermes_sessions` / `hermes_messages` — only if handed off to Hermes AI Mentor (`STU-16`), **not** by `/api/ai-hub/chat/stream` (stateless SSE).
- **Data ownership & privacy:**
  - Any valid JWT can call `/vision/ocr`; no per-user quota document is written on this endpoint (unlike Premium `hermes_usage` metering on Similar Questions / Rank Prediction).
  - **Local files:** `image_picker` stores captures in the app's temporary/cache directory. Flutter must not move raw question photos into permanent documents storage without user consent, and must delete temporary crops/compressed copies when the tab is disposed or `Remove` is tapped.

---

## H. Flutter Implementation Specification (No Code)

- **Fix stale OCR text (`AiHubController.pickImage`, `STU13-GAP-01`):**
  - When a new image is picked (or `Remove` tapped), reset `ocrResult`, `ocrError`, **`editableText = ''`**, **`streamBuffer = ''`**, **`streamStatus = SseStreamStatus.idle`**, and `streamError = null`.
  - Also reset the shared `_ocrTextController` in `AiHubPage` so the hidden old text cannot reappear.
- **Add manual fallback entry (`_SnapSolveTab`):**
  - Render the editable question `TextField` whenever `state.hasImage` is true (not only when `state.ocrResult != null`), or provide an explicit `Enter question manually` toggle on `ocrError` so a failed OCR never dead-ends the student.
- **Client-side image preparation (`ImagePickerGateway` / new `ImagePreprocessor`):**
  - Pass `maxWidth: 2048, maxHeight: 2048, imageQuality: 85` to `ImagePicker.pickImage` (note: `image_picker` on iOS converts camera HEIC to JPEG when `imageQuality` is set, but gallery picks can still return `.heic` on some iOS versions — verify MIME/extension and transcode via `flutter_image_compress` or platform channel if HEIC is detected; **do not add a dependency without checking `Android_App/pubspec.yaml` first**).
  - Validate `width >= 32 && height >= 32` before upload; show an immediate client-side error for tiny images.
  - Confirm required packages in `Android_App/pubspec.yaml` before proposing any new package; otherwise use `image_picker`'s built-in `maxWidth`/`maxHeight`/`imageQuality`.
- **Fix `textHint` usage (`AiHubController.extractText`):**
  - Stop sending `textHint: state.editableText` on re-extract, or leave it null — the backend explicitly ignores it (`ai_hub_admissions_service.py:302-303`), and sending stale prior-question text in `textHint` is misleading even though unused.
- **Surface DTO diagnostics (`OcrResultDto`):**
  - Optionally retain `requestId` and `imageSha256` for support/debug logging (never log raw image bytes or student photos).
- **Language preference:**
  - Pass the student's preferred language from `studentPreferencesProvider` into `extractOcr(language: ...)` instead of relying on default `'en'`.
- **Platform permission configuration:**
  - **iOS (`Android_App/ios/Runner/Info.plist`):** add `NSCameraUsageDescription` (*"eKLAVYA uses the camera to snap photos of your questions for AI OCR."*) and `NSPhotoLibraryUsageDescription` (*"eKLAVYA accesses your photo library so you can select a question image for AI OCR."*) (`GAP-05`).
  - **Android:** keep `CAMERA` in `AndroidManifest.xml`; handle `CameraAccessDenied` / permanently denied via `permission_handler` (verify if already in `pubspec.yaml`) or `ImagePicker` error catch + `openAppSettings()`.
- **UI polish (Light Lavender Luxury):**
  - Replace `BoxFit.cover` (180 px) with `BoxFit.contain` inside a 220–260 px frosted preview container so tall multi-line questions aren't visually cropped.
  - Add `Retake` / `Remove` icon button on the preview card.
  - Apply `STU-12` SSE error fix so OCR→Explain failures are surfaced honestly.

---

## I. Implementation Steps

| Step | Task | Expected output | Dependencies |
|---|---|---|---|
| 1 | Add `NSCameraUsageDescription` & `NSPhotoLibraryUsageDescription` to `Android_App/ios/Runner/Info.plist` (`GAP-05`) | Camera and gallery open on iOS without crashing | `STU-01` |
| 2 | Update `AiHubController.pickImage` (and add `clearImage()`) to clear `editableText`, `streamBuffer`, `streamStatus`, and `streamError` alongside `ocrResult` | Picking a second photo never retains or streams the first photo's question (`STU13-GAP-01`) | Step 1 |
| 3 | Update `_SnapSolveTab` to show `BoxFit.contain` preview, `Retake`/`Remove` button, and manual-edit fallback when OCR fails | Tall questions are fully visible; students can type/edit even after a `422` OCR rejection | Step 2 |
| 4 | Add image pre-validation/downscaling (`maxWidth: 2048`, `maxHeight: 2048`, `imageQuality: 85`, min `32×32` check, HEIC handling after checking `pubspec.yaml`) | Uploads are fast (<1–2 MB), memory-safe, and never rejected for HEIC format (`STU13-GAP-02`) | Step 3 |
| 5 | Remove misleading `textHint: state.editableText` from `extractText()` and pass student `language` preference into `extractOcr` | OCR request matches backend's image-only truth contract | `STU-03`, Step 4 |
| 6 | Add camera-permission rationale & permanently-denied `Open Settings` flow | Denied permission shows helpful recovery UI instead of silent no-op | Step 1 |
| 7 | Extend `OcrResultDto` with optional `requestId` & `imageSha256`; distinguish mock-unavailable `422` from blurry-photo `422` in UI copy | Support traceability; mock-mode outage doesn't blame photo quality (`STU13-GAP-04`) | Step 5 |
| 8 | Wire `Explain Doubt` guard (disable while `isExtractingOcr` or when a newly picked image has not been OCR'd/edited) and `Save to Notebook` / `Ask Hermes` handoffs | Reviewed question flows cleanly to `STU-12` / `STU-14` / `STU-16` | `STU-12` (SSE error fix), `STU-14`, `STU-16` |
| 9 | Apply Light Lavender Luxury glass cards, shimmer scanning overlay, and accessibility semantics | Consistent premium light-lavender UI; ≥48 dp targets and live-region error announcements | Phase 5 theme |
| 10 | Execute unit, widget, and real-device camera/gallery tests on Android & iOS with `HERMES_MOCK=false` (§J) | All §J criteria pass | Steps 1–9 |

---

## J. Testing & Acceptance Criteria

| Test case | Type | Pass criteria |
|---|---|---|
| Clear printed Physics/Math question via camera (live `HERMES_MOCK=false` + valid `GOOGLE_API_KEY`) | Positive E2E | `200 OK`; subject pill populated; LaTeX `$...$` preserved; confidence `≥ 45%`; editable text shown |
| Handwritten multi-line equation via gallery | Positive | Equations transcribed with LaTeX; `hasEquations = true` when math symbols present |
| Student edits extracted LaTeX before tapping Explain | Review | `effectiveQuery` reflects edited text (not raw OCR); cursor does not jump (`STU-12` fix) |
| **Backend started with `HERMES_MOCK=true`** | Negative / Env | `POST /vision/ocr` returns `422 "Vision OCR is unavailable…"`; UI shows service-unavailable copy (never fabricates OCR text) |
| **Backend missing `GOOGLE_API_KEY` (or Gemini quota exceeded)** | API failure | Request fails cleanly with `422` detail; no app crash; manual text entry remains usable (`STU13-GAP-04`) |
| Blurry, dark, blank desk photo, or text `< 8` characters | Negative | `422` low-confidence message shown; selected image kept; `Retake` and manual edit available |
| Tiny image (`20×20` px) | Boundary | Rejected client-side (and by backend `_inspect_image` if sent directly) with clear size message |
| **iOS camera & gallery access** | Platform (P1) | No crash after `Info.plist` keys added; prompts show clear usage descriptions |
| **iOS HEIC gallery photo** | Format (P2) | Converted to JPEG before upload; backend never returns `"Unsupported file format"` (`STU13-GAP-02`) |
| **Pick Question A → OCR succeeds → Pick Question B → OCR fails → tap Explain** | Regression (`STU13-GAP-01`) | Old Question A text is cleared on pick; Explain is disabled (or uses only what student types for B) — **never** streams Question A |
| Camera permission denied once / permanently denied | Permission | First denial shows inline banner + Gallery fallback; permanent denial shows `Open Settings` dialog |
| Airplane mode during `Extract Text` | Network failure | Offline error shown; image retained; retry succeeds after reconnecting |
| Large 48 MP photo (4000×3000+) | Performance | Downscaled before upload; no OOM/jank on mid-range Android device; upload < 5 s on 4G |
| Free-plan student uses Snap & Solve | Entitlement | `200 OK` on OCR and `200` SSE stream (Free users are allowed; not redirected to Premium) |
| Invalid/expired JWT | Auth | `401` triggers existing auth interceptor / re-login flow (`STU-01`) |
| Phone 360×800 & tablet 1024×768; screen reader | Responsive / a11y | No overflow; `BoxFit.contain` shows full question; error banner announced via live region |

---

## K. Gaps and Recommendations

### Confirmed Issues
1. **GAP-05 / STU13-GAP-00 (P1 — iOS camera/photo crash):**
   - **Evidence:** `Android_App/ios/Runner/Info.plist` lacks `NSCameraUsageDescription` and `NSPhotoLibraryUsageDescription` while `ImagePickerGateway` requests both sources.
   - **Impact:** App terminates immediately on iOS when tapping `Take Photo` or `Choose from Gallery`.
2. **STU13-GAP-01 (P2 — stale previous OCR question persists across image picks):**
   - **Evidence:** `AiHubController.pickImage` (`ai_hub_controller.dart:127-137`) clears `ocrResult` and `ocrError` but leaves `editableText` intact. `_SnapSolveTab` hides the `TextField` when `ocrResult == null` (`ai_hub_page.dart:179`), yet `AiHubState.effectiveQuery` (`lines 61-62`) still returns the old `editableText`.
   - **Impact:** After OCR-ing Question A and picking Question B, if B's OCR fails (or before B's OCR runs), tapping `Explain Doubt` silently sends Question A's text while Question B is on screen.
3. **STU13-GAP-02 (P2 — no downscaling, memory guard, or HEIC handling):**
   - **Evidence:** `ImagePickerGateway` calls `pickImage(source: ..., imageQuality: 85)` with no `maxWidth`/`maxHeight`; backend `_inspect_image` (`ai_hub_admissions_service.py:191-235`) rejects HEIC/HEIF.
   - **Impact:** Multi-megapixel photos waste mobile data and risk memory pressure; iOS HEIC gallery picks fail with `422 "Unsupported file format"`.
4. **STU13-GAP-03 (P2 — dead-end UI on OCR failure & misleading `textHint`):**
   - **Evidence:** `_SnapSolveTab` only renders the editable `TextField` when `state.ocrResult != null` (`ai_hub_page.dart:179-218`), and `extractText()` sends `textHint: state.editableText` (`ai_hub_controller.dart:147`) even though the backend deliberately ignores `text_hint` (`ai_hub_admissions_service.py:302-303`).
   - **Impact:** Students cannot manually type a correction when OCR fails; client sends stale hint text that has no effect.
5. **STU13-GAP-04 (P2 — provider/config errors masked as `422` photo-quality errors; mock mode cannot OCR):**
   - **Evidence:** `extract_ocr` raises `422` whenever `HERMES_MOCK=true` (`ai_hub_admissions_service.py:299-300`) and catches all Gemini exceptions (including missing `GOOGLE_API_KEY`, line 251) into `OcrUnreadableError("Could not read text from this image. Please upload a sharper, well-lit photo…")` (`lines 308-312`). Unlike `/chat/stream`, there is no `require_provider` `503` preflight in `vision_ocr`.
   - **Impact:** A backend configuration outage tells the student their photo is blurry; automated OCR success tests cannot run in mock mode.
6. **STU13-GAP-05 (P3 — `BoxFit.cover` preview crops tall questions & heuristic subject defaults to Physics):**
   - **Evidence:** `Image.file(..., height: 180, fit: BoxFit.cover)` (`ai_hub_page.dart:144-147`) crops top/bottom of portrait question photos; `detect_subject_from_text` (`ai_hub_admissions_service.py:52`) falls back to `"Physics"` when Gemini omits `subject` and no keyword matches.
   - **Impact:** Students may not see the full question in preview; non-Physics questions lacking keywords can be mislabeled `Physics`.

### Recommendations (Not Confirmed Bugs)
- Keep Snap & Solve **Free** (matching current backend) as an acquisition/engagement feature, and enforce any future rate-limiting on the backend rather than hiding the button in Flutter.
- Do not send raw photos to Firebase Storage from Flutter; keep the existing stateless multipart → Gemini flow unless cross-device notebook image sync is explicitly approved as a new feature.
- When implementing Step 4, check `Android_App/pubspec.yaml` before adding any image-compression or permission package; prefer built-in `image_picker` parameters where sufficient.
