package handlers

import (
	"app-backend/internal/database"
	"app-backend/internal/models"
	"fmt"
	"math/rand"
	"mime/multipart"
	"net/http"
	"path/filepath"
	"strings"
	"time"

	"github.com/gin-gonic/gin"
	"gorm.io/gorm"
)

// TipDTO โครงสร้าง Tips หน้า Home (Mock ใน API ก่อนได้)
type TipDTO struct {
	ID       int    `json:"id"`
	Title    string `json:"title"`
	Content  string `json:"content"`
	Category string `json:"category"`
}

// GetDentalTips - GET /api/v1/tips (สำหรับหน้าแรก แนะนำการดูแลฟัน)
func GetDentalTips(c *gin.Context) {
	tips := []TipDTO{
		{
			ID:       1,
			Title:    "การแปรงฟันแบบ 2-2-2",
			Content:  "แปรงฟันวันละ 2 ครั้งด้วยยาสีฟันผสมฟลูออไรด์ นานอย่างน้อยครั้งละ 2 นาที และงดน้ำ/อาหาร 2 ชั่วโมงหลังแปรง",
			Category: "prevention",
		},
		{
			ID:       2,
			Title:    "ใช้ไหมขัดฟัน",
			Content:  "ทำความสะอาดซอกฟันทุกวัน เพื่อป้องกันรอยโรคฟันผุด้านประชิด (Approximal caries) ที่ตามองไม่เห็น",
			Category: "flossing",
		},
	}
	c.JSON(http.StatusOK, gin.H{"data": tips})
}

// GetUserSummaryDashboard - GET /api/v1/dashboard/summary (หน้าแรกสรุปผล)
func GetDashboardSummary(c *gin.Context) {
	// ดึง currentUser ที่ Auth Middleware ใส่ไว้ใน Context ให้
	userVal, exists := c.Get("currentUser")
	if !exists {
		c.JSON(http.StatusUnauthorized, gin.H{"error": "Unauthorized"})
		return
	}
	user := userVal.(models.User)
	// ดึง Record ล่าสุดพร้อมรูปและผลการตรวจฟันรายซี่
	var latestRecord models.Record
	err := database.DB.Where("user_id = ?", user.ID).
		Order("created_at DESC").
		Preload("RecordImages").
		Preload("ToothAssessments").
		Preload("ExportedRecord").
		First(&latestRecord).Error

	if err != nil {
		c.JSON(http.StatusOK, gin.H{
			"user":         user,
			"latestRecord": nil,
		})
		return
	}

	c.JSON(http.StatusOK, gin.H{
		"user":         user,
		"latestRecord": latestRecord,
	})
}

// GetHistoryRecords - GET /api/v1/records (หน้าแสดงประวัติการสแกนทั้งหมดของผู้ใช้ปัจจุบัน)
func GetHistoryRecords(c *gin.Context) {
	userVal, exists := c.Get("currentUser")
	if !exists {
		c.JSON(http.StatusUnauthorized, gin.H{"error": "Unauthorized"})
		return
	}
	user := userVal.(models.User)

	var records []models.Record
	err := database.DB.Where("user_id = ?", user.ID).
		Order("created_at DESC").
		Preload("RecordImages").
		Preload("ToothAssessments").
		Preload("ExportedRecord").
		Find(&records).Error

	if err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": err.Error()})
		return
	}

	c.JSON(http.StatusOK, gin.H{"data": records})
}

// GetRecordDetail - GET /api/v1/records/:id (หน้ารายละเอียดเมื่อกดดูประวัติซี่ฟัน)
func GetRecordDetail(c *gin.Context) {
	userVal, exists := c.Get("currentUser")
	if !exists {
		c.JSON(http.StatusUnauthorized, gin.H{"error": "Unauthorized"})
		return
	}
	user := userVal.(models.User)

	id := c.Param("id")
	var record models.Record

	err := database.DB.Where("id = ? AND user_id = ?", id, user.ID).
		Preload("RecordImages").
		Preload("ToothAssessments").
		Preload("ExportedRecord").
		First(&record).Error

	if err != nil {
		c.JSON(http.StatusNotFound, gin.H{"error": "Record not found"})
		return
	}

	c.JSON(http.StatusOK, gin.H{"data": record})
}

// BoundingBox พิกัดกรอบรอยโรคแบบ Normalized (0.0 - 1.0)
type BoundingBox struct {
	X      float64 `json:"x"`
	Y      float64 `json:"y"`
	Width  float64 `json:"width"`
	Height float64 `json:"height"`
}

// MockPrediction ผลลัพธ์จำลองจาก AI สำหรับแต่ละรอยโรคที่ตรวจพบ
type MockPrediction struct {
	ImageIndex  int                 `json:"imageIndex"`
	ToothNumber int                 `json:"toothNumber"`
	Severity    models.SeverityEnum `json:"severity"`
	Confidence  float64             `json:"confidence"`
	BBox        BoundingBox         `json:"bbox"`
}

// saveUploadedFile บันทึกไฟล์รูปภาพลงโฟลเดอร์ uploads/ และคืนค่า path สำหรับ Static Route
func saveUploadedFile(c *gin.Context, file *multipart.FileHeader, userID uint, index int) (string, error) {
	ext := strings.ToLower(filepath.Ext(file.Filename))
	if ext == "" {
		ext = ".jpg"
	}
	filename := fmt.Sprintf("user%d_%d_%d%s", userID, time.Now().UnixNano(), index, ext)
	dst := filepath.Join("uploads", filename)

	if err := c.SaveUploadedFile(file, dst); err != nil {
		return "", err
	}
	return "/uploads/" + filename, nil
}

// UploadImages - POST /api/v1/uploads รับอัปโหลดรูปภาพลงโฟลเดอร์ uploads/
func UploadImages(c *gin.Context) {
	userVal, exists := c.Get("currentUser")
	if !exists {
		c.JSON(http.StatusUnauthorized, gin.H{"error": "Unauthorized"})
		return
	}
	user := userVal.(models.User)

	form, err := c.MultipartForm()
	if err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": "กรุณาส่งข้อมูลแบบ multipart/form-data"})
		return
	}

	files := form.File["images"]
	if len(files) == 0 {
		if single, err := c.FormFile("image"); err == nil && single != nil {
			files = []*multipart.FileHeader{single}
		}
	}
	if len(files) == 0 {
		c.JSON(http.StatusBadRequest, gin.H{"error": "ไม่พบไฟล์รูปภาพ (field: images หรือ image)"})
		return
	}

	var uploadedURLs []string
	for i, file := range files {
		urlPath, err := saveUploadedFile(c, file, user.ID, i)
		if err != nil {
			c.JSON(http.StatusInternalServerError, gin.H{"error": "บันทึกรูปภาพไม่สำเร็จ: " + err.Error()})
			return
		}
		uploadedURLs = append(uploadedURLs, urlPath)
	}

	c.JSON(http.StatusOK, gin.H{
		"message": "อัปโหลดรูปภาพสำเร็จ",
		"urls":    uploadedURLs,
	})
}

// mockPredictCaries จำลองผลลัพธ์จากโมเดล AI (คืนค่า Bounding Box + ระดับ ADA CCS: initial, moderate, advance)
func mockPredictCaries(imageURLs []string) []MockPrediction {
	if len(imageURLs) == 0 {
		return nil
	}

	rng := rand.New(rand.NewSource(time.Now().UnixNano()))
	severities := []models.SeverityEnum{
		models.SeverityInitial,
		models.SeverityModerate,
		models.SeverityAdvance,
	}
	candidateTeeth := []int{3, 6, 11, 14, 19, 22, 26, 30}

	// สุ่มจำนวนรอยโรคที่ตรวจพบ 2-4 ตำแหน่ง
	count := 2 + rng.Intn(3)
	usedTeeth := make(map[int]bool)
	predictions := make([]MockPrediction, 0, count)

	for i := 0; i < count; i++ {
		tooth := candidateTeeth[rng.Intn(len(candidateTeeth))]
		for usedTeeth[tooth] {
			tooth = 1 + rng.Intn(32)
		}
		usedTeeth[tooth] = true

		sev := severities[rng.Intn(len(severities))]
		// ให้ความน่าจะเป็นของ initial/moderate สูงกว่า advance เล็กน้อย
		if i == 0 {
			sev = models.SeverityInitial
		}

		predictions = append(predictions, MockPrediction{
			ImageIndex:  i % len(imageURLs),
			ToothNumber: tooth,
			Severity:    sev,
			Confidence:  0.78 + rng.Float64()*0.18,
			BBox: BoundingBox{
				X:      0.15 + rng.Float64()*0.5,
				Y:      0.20 + rng.Float64()*0.45,
				Width:  0.12 + rng.Float64()*0.1,
				Height: 0.12 + rng.Float64()*0.1,
			},
		})
	}

	return predictions
}

// calculateScreeningScore คำนวณคะแนนสุขภาพฟัน (0-100) จากจำนวนรอยโรคแต่ละระดับ
func calculateScreeningScore(initial, moderate, advance int) int {
	score := 100 - (initial*4 + moderate*10 + advance*18)
	if score < 0 {
		return 0
	}
	if score > 100 {
		return 100
	}
	return score
}

// CreateScanRecord - POST /api/v1/records รับภาพ 3 มุม -> mockPredictCaries -> คำนวณ score -> บันทึกลง DB
func CreateScanRecord(c *gin.Context) {
	userVal, exists := c.Get("currentUser")
	if !exists {
		c.JSON(http.StatusUnauthorized, gin.H{"error": "Unauthorized"})
		return
	}
	user := userVal.(models.User)

	form, err := c.MultipartForm()
	if err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": "กรุณาส่งข้อมูลแบบ multipart/form-data"})
		return
	}

	files := form.File["images"]
	if len(files) == 0 {
		c.JSON(http.StatusBadRequest, gin.H{"error": "กรุณาอัปโหลดรูปภาพช่องปาก (field: images)"})
		return
	}

	imageURLs := make([]string, 0, len(files))
	for i, file := range files {
		urlPath, err := saveUploadedFile(c, file, user.ID, i)
		if err != nil {
			c.JSON(http.StatusInternalServerError, gin.H{"error": "บันทึกรูปภาพไม่สำเร็จ: " + err.Error()})
			return
		}
		imageURLs = append(imageURLs, urlPath)
	}

	// เรียก Mock AI วิเคราะห์ภาพ
	predictions := mockPredictCaries(imageURLs)

	var totalInitial, totalModerate, totalAdvance int
	assessments := make([]models.ToothAssessment, 0, len(predictions))
	for _, pred := range predictions {
		switch pred.Severity {
		case models.SeverityInitial:
			totalInitial++
		case models.SeverityModerate:
			totalModerate++
		case models.SeverityAdvance:
			totalAdvance++
		}
		assessments = append(assessments, models.ToothAssessment{
			Number:   pred.ToothNumber,
			Severity: pred.Severity,
		})
	}

	recordImages := make([]models.RecordImage, 0, len(imageURLs))
	for _, imgURL := range imageURLs {
		recordImages = append(recordImages, models.RecordImage{
			ImageURL: imgURL,
		})
	}

	record := models.Record{
		UserID:           user.ID,
		TotalInitial:     totalInitial,
		TotalModerate:    totalModerate,
		TotalAdvance:     totalAdvance,
		Score:            calculateScreeningScore(totalInitial, totalModerate, totalAdvance),
		RecordImages:     recordImages,
		ToothAssessments: assessments,
	}

	err = database.DB.Transaction(func(tx *gorm.DB) error {
		return tx.Create(&record).Error
	})
	if err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "บันทึกผลการตรวจลงฐานข้อมูลไม่สำเร็จ: " + err.Error()})
		return
	}

	c.JSON(http.StatusCreated, gin.H{
		"message":     "วิเคราะห์และบันทึกผลการตรวจสำเร็จ",
		"data":        record,
		"predictions": predictions,
	})
}

// ============================================================================
// Tongue Screening Handlers & Mock AI (8 Labels)
// ============================================================================

// mockPredictTongue จำลองการจำแนกคุณลักษณะของลิ้นทั้ง 8 Labels พร้อมค่าความมั่นใจ
func mockPredictTongue() ([]models.TongueFeature, int) {
	rng := rand.New(rand.NewSource(time.Now().UnixNano()))

	// สุ่มเลือก 1-3 คุณลักษณะที่จะตรวจพบในรอบนี้
	targetDetected := 1 + rng.Intn(3)
	perm := rng.Perm(len(models.AllTongueLabels))
	detectedSet := make(map[int]bool)
	for i := 0; i < targetDetected && i < len(perm); i++ {
		detectedSet[perm[i]] = true
	}

	features := make([]models.TongueFeature, 0, len(models.AllTongueLabels))
	detectedCount := 0

	for idx, label := range models.AllTongueLabels {
		isDetected := detectedSet[idx]
		var confidence float64
		if isDetected {
			detectedCount++
			confidence = 0.72 + rng.Float64()*0.24 // 72% - 96%
		} else {
			confidence = 0.04 + rng.Float64()*0.24 // 4% - 28% (probability ของการพบต่ำ = ปกติ)
		}

		features = append(features, models.TongueFeature{
			Label:      label,
			IsDetected: isDetected,
			Confidence: confidence,
		})
	}

	return features, detectedCount
}

// CreateTongueRecord - POST /api/v1/tongue-records รับรูปถ่ายลิ้น -> mockPredictTongue -> บันทึกลง DB
func CreateTongueRecord(c *gin.Context) {
	userVal, exists := c.Get("currentUser")
	if !exists {
		c.JSON(http.StatusUnauthorized, gin.H{"error": "Unauthorized"})
		return
	}
	user := userVal.(models.User)

	var targetFile *multipart.FileHeader
	if form, err := c.MultipartForm(); err == nil && form != nil {
		if files := form.File["images"]; len(files) > 0 {
			targetFile = files[0]
		} else if files := form.File["image"]; len(files) > 0 {
			targetFile = files[0]
		}
	}
	if targetFile == nil {
		if single, err := c.FormFile("image"); err == nil && single != nil {
			targetFile = single
		}
	}
	if targetFile == nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": "กรุณาอัปโหลดรูปภาพลิ้น (field: image หรือ images)"})
		return
	}

	imageURL, err := saveUploadedFile(c, targetFile, user.ID, 0)
	if err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "บันทึกรูปภาพลิ้นไม่สำเร็จ: " + err.Error()})
		return
	}

	features, detectedCount := mockPredictTongue()

	tongueRecord := models.TongueRecord{
		UserID:        user.ID,
		ImageURL:      imageURL,
		DetectedCount: detectedCount,
		Features:      features,
	}

	err = database.DB.Transaction(func(tx *gorm.DB) error {
		return tx.Create(&tongueRecord).Error
	})
	if err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "บันทึกผลการตรวจลิ้นไม่สำเร็จ: " + err.Error()})
		return
	}

	c.JSON(http.StatusCreated, gin.H{
		"message": "วิเคราะห์และบันทึกผลการตรวจลิ้นสำเร็จ",
		"data":    tongueRecord,
	})
}

// GetTongueRecords - GET /api/v1/tongue-records ดึงประวัติการตรวจลิ้นทั้งหมดของผู้ใช้ปัจจุบัน
func GetTongueRecords(c *gin.Context) {
	userVal, exists := c.Get("currentUser")
	if !exists {
		c.JSON(http.StatusUnauthorized, gin.H{"error": "Unauthorized"})
		return
	}
	user := userVal.(models.User)

	var records []models.TongueRecord
	err := database.DB.Where("user_id = ?", user.ID).
		Order("created_at DESC").
		Preload("Features").
		Find(&records).Error

	if err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": err.Error()})
		return
	}

	c.JSON(http.StatusOK, gin.H{"data": records})
}

// GetTongueRecordDetail - GET /api/v1/tongue-records/:id ดึงรายละเอียดผลการตรวจลิ้นรายรอบ
func GetTongueRecordDetail(c *gin.Context) {
	userVal, exists := c.Get("currentUser")
	if !exists {
		c.JSON(http.StatusUnauthorized, gin.H{"error": "Unauthorized"})
		return
	}
	user := userVal.(models.User)

	id := c.Param("id")
	var record models.TongueRecord

	err := database.DB.Where("id = ? AND user_id = ?", id, user.ID).
		Preload("Features").
		First(&record).Error

	if err != nil {
		c.JSON(http.StatusNotFound, gin.H{"error": "Tongue record not found"})
		return
	}

	c.JSON(http.StatusOK, gin.H{"data": record})
}
