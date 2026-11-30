# Project Context: Dental Caries Screening App

## 1. Tech Stack & Architecture
- **Frontend:** Flutter (Dart), Dio (HTTP Client), Firebase Auth
- **Backend:** Go (Gin Framework) running on `localhost:8000`, GORM ORM
- **Database:** PostgreSQL (Docker port `5432`, Adminer port `8080`)
- **Auth Flow:** Flutter sends `Authorization: Bearer <Firebase_ID_Token>` -> Go Middleware verifies token & injects `currentUser` (`models.User`) into Gin Context.

## 2. Database Entities (GORM Models)
- `User`: `id`, `uid` (Firebase UID), `email`, `username`, `created_at`
- `Record`: `id`, `user_id`, `score` (0-100), `total_initial`, `total_moderate`, `total_advance`, `created_at`
- `RecordImage`: `id`, `record_id`, `image_url`, `created_at`
- `ToothAssessment`: `id`, `record_id`, `number` (1-32), `severity` (`initial`, `moderate`, `advance`), `confidence`, `created_at`
- `ExportedRecord`: `id`, `record_id`, `type` (`pdf` | `link`), `url`, `token`, `expires_at`, `created_at`

## 3. Coding Constraints & Current Phase Rules
- **AI Model Status (IMPORTANT):** Do NOT integrate real Python AI inference yet. Use a modular `mockPredictCaries()` function in Go Backend that returns mock bounding boxes & ADA CCS severities (`initial`, `moderate`, `advance`).
- **Clinical Compliance:** Every scan result screen and exported PDF report MUST display a clear Medical Disclaimer stating this is a preliminary screening tool, not a clinical diagnosis.
- **API Conventions:** All protected routes sit under `/api/v1` and use `middleware.AuthRequired()`.

## 4. Project Folder
- **Frontend Root Folder:** frontend\
- **Backend Root Folder:** backend\
- **Do not manage any other folder that not in this project**