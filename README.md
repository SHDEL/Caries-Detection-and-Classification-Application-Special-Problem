# Dental Caries & Tongue Screening App

แอปพลิเคชันคัดกรองสุขภาพฟันผุและสุขภาพลิ้นเบื้องต้นด้วย AI (Flutter + Go Gin + PostgreSQL + TongueDx FastAPI)

---

## 1. สิ่งที่ต้องติดตั้ง (Prerequisites)

- **Docker & Docker Compose** (สำหรับรัน Go Backend, PostgreSQL และ Adminer)
- **Flutter SDK** (รองรับ Dart `^3.10.1`)
- **Android Studio / Xcode** (สำหรับ Emulator หรือรันบนมือถือจริง)
- **TongueDx FastAPI Service** (แยกรันอีก Docker Compose สำหรับโมเดลตรวจลิ้น)

---

## 2. การตั้งค่าและรัน Backend (`backend/`)

### 2.1 เตรียมไฟล์ Config (ไฟล์ความลับที่ไม่ได้อยู่บน Git)
1. สร้างไฟล์ `backend/.env` ตามตัวอย่างด้านล่าง:
   ```env
   PORT=8080
   DB_HOST=localhost
   DB_PORT=5432
   DB_USER=dev_user
   DB_PASSWORD=dev_password
   DB_NAME=dental_caries_db
   FIREBASE_CREDENTIALS=firebaseServiceAccountKey.json
   TONGUEDX_API_URL=http://tonguedx-api:8000
   ```
2. นำไฟล์ Service Account Key จาก Firebase Console มาวางที่:
   `backend/firebaseServiceAccountKey.json`

### 2.2 สร้าง Docker Network และรัน Container
`docker-compose.yaml` เชื่อมต่อกับ External Network ชื่อ `app-shared-net` เพื่อคุยกับ TongueDx FastAPI:

```bash
# สร้าง network 1 ครั้ง (ข้ามได้ถ้าเปิด TongueDx Compose ไว้แล้ว)
docker network create app-shared-net

# รัน Postgres, Adminer และ Go Gin Backend
cd backend
docker compose up -d
```

### 2.3 ตรวจสอบหลังรัน
- **Go Gin API Health:** `http://localhost:8080/health`
- **TongueDx Connection Check:** `http://localhost:8080/health/tonguedx`
- **Adminer (จัดการ DB):** `http://localhost:8000` (Server: `postgres`)

---

## 3. การตั้งค่าและรัน Frontend (`frontend/mobile/caries_scan_app/`)

### 3.1 เตรียมไฟล์ Firebase (กรณีเครื่องใหม่ยังไม่มี)
ตรวจสอบว่ามีไฟล์ตั้งค่า Firebase ของโปรเจกต์ครบถ้วน:
- `lib/firebase_options.dart`
- `android/app/google-services.json` (Android)
- `ios/Runner/GoogleService-Info.plist` (iOS)

### 3.2 ติดตั้ง Dependencies และรันแอป
```bash
cd frontend/mobile/caries_scan_app
flutter pub get
```

เลือกคำสั่งรันตามอุปกรณ์ที่ใช้งาน:

- **Android Emulator** *(เชื่อม `http://10.0.2.2:8080` ให้อัตโนมัติ)*:
  ```bash
  flutter run
  ```

- **มือถือ Android จริง (เสียบสาย USB):**
  ```bash
  adb reverse tcp:8080 tcp:8080
  flutter run --dart-define=API_ORIGIN=http://localhost:8080
  ```

- **iOS Simulator / Web / Desktop:**
  ```bash
  flutter run
  ```
