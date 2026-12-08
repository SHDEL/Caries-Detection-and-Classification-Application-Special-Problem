package service

import (
	"bytes"
	"encoding/base64"
	"encoding/json"
	"fmt"
	"io"
	"mime/multipart"
	"net/http"
	"os"
	"path/filepath"
	"strings"
	"time"
)

// TongueDxAPIError ข้อผิดพลาดที่มีโครงสร้างชัดเจนจากฝั่ง TongueDx FastAPI
type TongueDxAPIError struct {
	StatusCode int
	Code       string
	Message    string
	RawDetail  string
}

func (e *TongueDxAPIError) Error() string {
	if e.RawDetail != "" {
		return fmt.Sprintf("%s (%s)", e.Message, e.RawDetail)
	}
	return e.Message
}

// TongueDxPositiveLabel ข้อมูลคุณลักษณะที่ผ่านเกณฑ์ optimal threshold
type TongueDxPositiveLabel struct {
	Label       string  `json:"label"`
	Probability float64 `json:"probability"`
	Threshold   float64 `json:"threshold"`
}

// TongueDxDetection ข้อมูลแต่ละกรอบลิ้นที่ตรวจพบจาก Stage 1 & Stage 2
type TongueDxDetection struct {
	DetectionIndex     int                     `json:"detection_index"`
	DetectorLabel      string                  `json:"detector_label"`
	DetectorConfidence float64                 `json:"detector_confidence"`
	RawBBoxXYXY        []float64               `json:"raw_bbox_xyxy"`
	PaddedBBoxXYXY     []int                   `json:"padded_bbox_xyxy"`
	PaddingRatio       float64                 `json:"padding_ratio"`
	CropWidth          int                     `json:"crop_width"`
	CropHeight         int                     `json:"crop_height"`
	Probabilities      map[string]float64      `json:"probabilities"`
	Thresholds         map[string]float64      `json:"thresholds"`
	Predictions        map[string]bool         `json:"predictions"`
	PositiveLabels     []TongueDxPositiveLabel `json:"positive_labels"`
	CropImageBase64    string                  `json:"crop_image_base64,omitempty"`
}

// TongueDxTiming ข้อมูลเวลาประมวลผลแต่ละ Stage
type TongueDxTiming struct {
	TotalMs                float64 `json:"total_ms"`
	Stage1DetectionMs      float64 `json:"stage1_detection_ms"`
	Stage2ClassificationMs float64 `json:"stage2_classification_ms"`
}

// TongueDxPredictResponse Schema ของ POST /predict จาก TongueDx FastAPI
type TongueDxPredictResponse struct {
	Filename              string              `json:"filename"`
	Device                string              `json:"device"`
	InferenceTimeMs       float64             `json:"inference_time_ms"`
	Timing                TongueDxTiming      `json:"timing"`
	Detected              bool                `json:"detected"`
	UsedFallbackFullImage bool                `json:"used_fallback_full_image"`
	NumDetections         int                 `json:"num_detections"`
	Detections            []TongueDxDetection `json:"detections"`
	AnnotatedImageBase64  string              `json:"annotated_image_base64,omitempty"`
}

// GetTongueDxBaseURL คืนค่า Base URL ของ TongueDx FastAPI
// - ใน Docker Compose (app-shared-net): TONGUEDX_API_URL=http://tonguedx-api:8000
// - รันบนเครื่อง Local นอก Docker: fallback เป็น http://localhost:8001
func GetTongueDxBaseURL() string {
	url := strings.TrimSpace(os.Getenv("TONGUEDX_API_URL"))
	if url == "" {
		url = "http://localhost:8001"
	}
	return strings.TrimRight(url, "/")
}

// CheckTongueDxHealth ตรวจสอบความพร้อมของโมเดลผ่าน GET /health
func CheckTongueDxHealth() (map[string]any, error) {
	client := &http.Client{Timeout: 10 * time.Second}
	endpoint := GetTongueDxBaseURL() + "/health"

	resp, err := client.Get(endpoint)
	if err != nil {
		return nil, fmt.Errorf("ไม่สามารถเชื่อมต่อ TongueDx API (%s): %w", endpoint, err)
	}
	defer resp.Body.Close()

	bodyBytes, err := io.ReadAll(resp.Body)
	if err != nil {
		return nil, err
	}

	var result map[string]any
	if err := json.Unmarshal(bodyBytes, &result); err != nil {
		return nil, fmt.Errorf("อ่านข้อมูล Health Check ไม่สำเร็จ (HTTP %d): %s", resp.StatusCode, string(bodyBytes))
	}

	if resp.StatusCode != http.StatusOK {
		return result, fmt.Errorf("TongueDx API สถานะไม่พร้อม (HTTP %d)", resp.StatusCode)
	}
	return result, nil
}

// PredictTongueFromFile ส่งไฟล์รูปภาพลิ้นไปวิเคราะห์ที่ POST /predict ของ TongueDx FastAPI
func PredictTongueFromFile(filePath string) (*TongueDxPredictResponse, error) {
	file, err := os.Open(filePath)
	if err != nil {
		return nil, fmt.Errorf("ไม่สามารถเปิดไฟล์รูปภาพเพื่อส่งวิเคราะห์: %w", err)
	}
	defer file.Close()

	var requestBody bytes.Buffer
	writer := multipart.NewWriter(&requestBody)

	part, err := writer.CreateFormFile("file", filepath.Base(filePath))
	if err != nil {
		return nil, fmt.Errorf("สร้าง multipart form ไม่สำเร็จ: %w", err)
	}
	if _, err := io.Copy(part, file); err != nil {
		return nil, fmt.Errorf("คัดลอกข้อมูลรูปภาพไม่สำเร็จ: %w", err)
	}

	_ = writer.WriteField("padding_ratio", "0.05")
	_ = writer.WriteField("det_threshold", "0.40")
	_ = writer.WriteField("include_images", "true")
	_ = writer.WriteField("all_detections", "false")
	_ = writer.WriteField("fallback_full_image", "false")

	if err := writer.Close(); err != nil {
		return nil, fmt.Errorf("ปิด multipart writer ไม่สำเร็จ: %w", err)
	}

	endpoint := GetTongueDxBaseURL() + "/predict"
	req, err := http.NewRequest(http.MethodPost, endpoint, &requestBody)
	if err != nil {
		return nil, err
	}
	req.Header.Set("Content-Type", writer.FormDataContentType())
	req.Header.Set("Accept", "application/json")

	// ตั้ง Timeout 60 วินาที ตามคำแนะนำของ TongueDx FastAPI (รองรับคิว Thread Lock บน CPU)
	client := &http.Client{Timeout: 60 * time.Second}
	resp, err := client.Do(req)
	if err != nil {
		return nil, &TongueDxAPIError{
			StatusCode: http.StatusBadGateway,
			Code:       "TONGUEDX_UNREACHABLE",
			Message:    "ไม่สามารถเชื่อมต่อบริการวิเคราะห์ภาพลิ้น AI (TongueDx) ได้ กรุณาตรวจสอบว่าเปิดเซิร์ฟเวอร์โมเดลแล้ว",
			RawDetail:  err.Error(),
		}
	}
	defer resp.Body.Close()

	respBytes, err := io.ReadAll(resp.Body)
	if err != nil {
		return nil, fmt.Errorf("อ่านผลลัพธ์จาก TongueDx ไม่สำเร็จ: %w", err)
	}

	if resp.StatusCode != http.StatusOK {
		return nil, mapFastAPIError(resp.StatusCode, respBytes)
	}

	var predictResp TongueDxPredictResponse
	if err := json.Unmarshal(respBytes, &predictResp); err != nil {
		return nil, fmt.Errorf("แปลงข้อมูล JSON จาก TongueDx ไม่สำเร็จ: %w", err)
	}

	return &predictResp, nil
}

func mapFastAPIError(statusCode int, body []byte) *TongueDxAPIError {
	raw := strings.TrimSpace(string(body))

	switch statusCode {
	case http.StatusBadRequest: // 400
		return &TongueDxAPIError{
			StatusCode: http.StatusBadRequest,
			Code:       "INVALID_IMAGE",
			Message:    "ไฟล์รูปภาพว่างเปล่าหรือเสียหาย ไม่สามารถอ่านภาพได้ กรุณาถ่ายภาพใหม่",
			RawDetail:  raw,
		}
	case http.StatusRequestEntityTooLarge: // 413
		return &TongueDxAPIError{
			StatusCode: http.StatusRequestEntityTooLarge,
			Code:       "IMAGE_TOO_LARGE",
			Message:    "ไฟล์รูปภาพมีขนาดเกิน 15 MB กรุณาใช้รูปที่มีขนาดเล็กลง",
			RawDetail:  raw,
		}
	case http.StatusUnsupportedMediaType: // 415
		return &TongueDxAPIError{
			StatusCode: http.StatusUnsupportedMediaType,
			Code:       "UNSUPPORTED_MEDIA_TYPE",
			Message:    "รูปแบบไฟล์รูปภาพไม่รองรับ (รองรับเฉพาะ .jpg, .png, .webp, .bmp)",
			RawDetail:  raw,
		}
	case http.StatusUnprocessableEntity: // 422
		return &TongueDxAPIError{
			StatusCode: http.StatusUnprocessableEntity,
			Code:       "UNPROCESSABLE_REQUEST",
			Message:    "พารามิเตอร์หรือข้อมูลไฟล์รูปภาพไม่ถูกต้อง",
			RawDetail:  raw,
		}
	case http.StatusServiceUnavailable: // 503
		return &TongueDxAPIError{
			StatusCode: http.StatusServiceUnavailable,
			Code:       "MODEL_NOT_READY",
			Message:    "เซิร์ฟเวอร์ AI กำลังโหลดโมเดลเข้าหน่วยความจำ กรุณารอสักครู่แล้วลองใหม่อีกครั้ง",
			RawDetail:  raw,
		}
	default:
		return &TongueDxAPIError{
			StatusCode: http.StatusBadGateway,
			Code:       "TONGUEDX_ERROR",
			Message:    fmt.Sprintf("บริการวิเคราะห์ภาพลิ้นขัดข้อง (HTTP %d)", statusCode),
			RawDetail:  raw,
		}
	}
}

// SaveBase64ImageToUploads แปลง Data URI Base64 (เช่น data:image/jpeg;base64,...) เป็นไฟล์รูปลงโฟลเดอร์ uploads/
func SaveBase64ImageToUploads(dataURI string, userID uint, suffix string) (string, error) {
	trimmed := strings.TrimSpace(dataURI)
	if trimmed == "" {
		return "", fmt.Errorf("ข้อมูลรูปภาพ Base64 ว่างเปล่า")
	}

	ext := ".jpg"
	base64Part := trimmed

	if commaIdx := strings.Index(trimmed, ","); commaIdx != -1 {
		header := strings.ToLower(trimmed[:commaIdx])
		if strings.Contains(header, "image/png") {
			ext = ".png"
		} else if strings.Contains(header, "image/webp") {
			ext = ".webp"
		}
		base64Part = trimmed[commaIdx+1:]
	}

	decoded, err := base64.StdEncoding.DecodeString(base64Part)
	if err != nil {
		decoded, err = base64.RawStdEncoding.DecodeString(base64Part)
		if err != nil {
			return "", fmt.Errorf("ถอดรหัส Base64 ไม่สำเร็จ: %w", err)
		}
	}

	filename := fmt.Sprintf("user%d_%d_%s%s", userID, time.Now().UnixNano(), suffix, ext)
	dst := filepath.Join("uploads", filename)

	if err := os.WriteFile(dst, decoded, 0644); err != nil {
		return "", fmt.Errorf("บันทึกไฟล์รูปลง uploads ไม่สำเร็จ: %w", err)
	}

	return "/uploads/" + filename, nil
}
