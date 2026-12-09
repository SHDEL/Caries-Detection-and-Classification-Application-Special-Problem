package handlers

import (
	"app-backend/internal/database"
	"app-backend/internal/models"
	"app-backend/internal/service"
	"errors"
	"fmt"
	"math/rand"
	"mime/multipart"
	"net/http"
	"os"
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

// ============================================================================
// Export PDF & 7-Day Share Link Handlers (รองรับทั้งผลตรวจฟันและผลตรวจลิ้น)
// ============================================================================

type ExportRequestDTO struct {
	Type string `json:"type"` // "pdf" หรือ "link"
}

// resolvePublicBaseURL คืนค่า Base URL สำหรับสร้างลิงก์สาธารณะ (อ่านจาก PUBLIC_BASE_URL ก่อน ถ้าไม่มีใช้ Host ที่เรียกเข้ามา)
func resolvePublicBaseURL(c *gin.Context) string {
	if envURL := strings.TrimSpace(os.Getenv("PUBLIC_BASE_URL")); envURL != "" {
		return strings.TrimRight(envURL, "/")
	}
	scheme := "http"
	if proto := c.GetHeader("X-Forwarded-Proto"); proto != "" {
		scheme = proto
	} else if c.Request.TLS != nil {
		scheme = "https"
	}
	host := c.GetHeader("X-Forwarded-Host")
	if host == "" {
		host = c.Request.Host
	}
	return fmt.Sprintf("%s://%s", scheme, host)
}

// ExportTeethRecord - POST /api/v1/records/:id/export รองรับทั้ง type="pdf" และ type="link"
func ExportTeethRecord(c *gin.Context) {
	userVal, exists := c.Get("currentUser")
	if !exists {
		c.JSON(http.StatusUnauthorized, gin.H{"error": "Unauthorized"})
		return
	}
	user := userVal.(models.User)

	var req ExportRequestDTO
	_ = c.ShouldBindJSON(&req)
	exportType := strings.ToLower(strings.TrimSpace(req.Type))
	if exportType == "" {
		exportType = "pdf"
	}

	id := c.Param("id")
	var record models.Record
	err := database.DB.Where("id = ? AND user_id = ?", id, user.ID).
		Preload("RecordImages").
		Preload("ToothAssessments").
		First(&record).Error
	if err != nil {
		c.JSON(http.StatusNotFound, gin.H{"error": "ไม่พบข้อมูลผลการตรวจฟันที่ต้องการส่งออก"})
		return
	}

	if exportType == "link" {
		var linkExport models.ExportedRecord
		findErr := database.DB.Where("record_id = ? AND type = ?", record.ID, "link").
			Order("created_at DESC").
			First(&linkExport).Error

		if findErr != nil || linkExport.Token == "" || linkExport.ExpiresAt.Before(time.Now()) {
			token, tokErr := service.GenerateShareToken()
			if tokErr != nil {
				c.JSON(http.StatusInternalServerError, gin.H{"error": "สุ่ม Token สำหรับแชร์ลิงก์ไม่สำเร็จ"})
				return
			}
			recID := record.ID
			expiresAt := time.Now().Add(7 * 24 * time.Hour)

			if findErr == nil && linkExport.ID != 0 {
				linkExport.Token = token
				linkExport.ExpiresAt = expiresAt
				if saveErr := database.DB.Save(&linkExport).Error; saveErr != nil {
					c.JSON(http.StatusInternalServerError, gin.H{"error": "อัปเดตลิงก์แชร์ไม่สำเร็จ: " + saveErr.Error()})
					return
				}
			} else {
				linkExport = models.ExportedRecord{
					RecordID:  &recID,
					Type:      "link",
					Token:     token,
					ExpiresAt: expiresAt,
				}
				if saveErr := database.DB.Create(&linkExport).Error; saveErr != nil {
					c.JSON(http.StatusInternalServerError, gin.H{"error": "บันทึกลิงก์แชร์ไม่สำเร็จ: " + saveErr.Error()})
					return
				}
			}
		}

		shareURL := fmt.Sprintf("%s/share/report/%s", resolvePublicBaseURL(c), linkExport.Token)
		c.JSON(http.StatusOK, gin.H{
			"message":    "สร้างลิงก์สำหรับแชร์รายงานสำเร็จ (หมดอายุใน 7 วัน)",
			"exportType": "link",
			"shareUrl":   shareURL,
			"token":      linkExport.Token,
			"expiresAt":  linkExport.ExpiresAt,
			"data":       linkExport,
		})
		return
	}

	// กรณี exportType == "pdf"
	var exported models.ExportedRecord
	err = database.DB.Where("record_id = ? AND type = ?", record.ID, "pdf").
		Order("created_at DESC").
		First(&exported).Error

	needGenerate := true
	if err == nil && strings.HasPrefix(exported.PdfURL, "/uploads/reports/") && exported.ExpiresAt.After(time.Now()) {
		diskPath := filepath.FromSlash(strings.TrimPrefix(exported.PdfURL, "/"))
		if _, statErr := os.Stat(diskPath); statErr == nil {
			needGenerate = false
		}
	}

	if needGenerate {
		pdfURL, genErr := service.GenerateTeethReportPDF(record, user)
		if genErr != nil {
			c.JSON(http.StatusInternalServerError, gin.H{"error": "สร้างไฟล์รายงาน PDF ไม่สำเร็จ: " + genErr.Error()})
			return
		}

		recID := record.ID
		expiresAt := time.Now().Add(7 * 24 * time.Hour)
		if err == nil && exported.ID != 0 {
			exported.PdfURL = pdfURL
			exported.ExpiresAt = expiresAt
			_ = database.DB.Save(&exported).Error
		} else {
			exported = models.ExportedRecord{
				RecordID:  &recID,
				Type:      "pdf",
				PdfURL:    pdfURL,
				ExpiresAt: expiresAt,
			}
			if saveErr := database.DB.Create(&exported).Error; saveErr != nil {
				c.JSON(http.StatusInternalServerError, gin.H{"error": "บันทึกประวัติการส่งออก PDF ไม่สำเร็จ: " + saveErr.Error()})
				return
			}
		}
	}

	c.JSON(http.StatusOK, gin.H{
		"message":    "สร้างไฟล์รายงาน PDF สำเร็จ",
		"exportType": "pdf",
		"pdfUrl":     exported.PdfURL,
		"data":       exported,
	})
}

// ExportTongueRecord - POST /api/v1/tongue-records/:id/export รองรับทั้ง type="pdf" และ type="link"
func ExportTongueRecord(c *gin.Context) {
	userVal, exists := c.Get("currentUser")
	if !exists {
		c.JSON(http.StatusUnauthorized, gin.H{"error": "Unauthorized"})
		return
	}
	user := userVal.(models.User)

	var req ExportRequestDTO
	_ = c.ShouldBindJSON(&req)
	exportType := strings.ToLower(strings.TrimSpace(req.Type))
	if exportType == "" {
		exportType = "pdf"
	}

	id := c.Param("id")
	var record models.TongueRecord
	err := database.DB.Where("id = ? AND user_id = ?", id, user.ID).
		Preload("Features").
		First(&record).Error
	if err != nil {
		c.JSON(http.StatusNotFound, gin.H{"error": "ไม่พบข้อมูลผลการตรวจลิ้นที่ต้องการส่งออก"})
		return
	}

	if exportType == "link" {
		var linkExport models.ExportedRecord
		findErr := database.DB.Where("tongue_record_id = ? AND type = ?", record.ID, "link").
			Order("created_at DESC").
			First(&linkExport).Error

		if findErr != nil || linkExport.Token == "" || linkExport.ExpiresAt.Before(time.Now()) {
			token, tokErr := service.GenerateShareToken()
			if tokErr != nil {
				c.JSON(http.StatusInternalServerError, gin.H{"error": "สุ่ม Token สำหรับแชร์ลิงก์ไม่สำเร็จ"})
				return
			}
			tngID := record.ID
			expiresAt := time.Now().Add(7 * 24 * time.Hour)

			if findErr == nil && linkExport.ID != 0 {
				linkExport.Token = token
				linkExport.ExpiresAt = expiresAt
				if saveErr := database.DB.Save(&linkExport).Error; saveErr != nil {
					c.JSON(http.StatusInternalServerError, gin.H{"error": "อัปเดตลิงก์แชร์ไม่สำเร็จ: " + saveErr.Error()})
					return
				}
			} else {
				linkExport = models.ExportedRecord{
					TongueRecordID: &tngID,
					Type:           "link",
					Token:          token,
					ExpiresAt:      expiresAt,
				}
				if saveErr := database.DB.Create(&linkExport).Error; saveErr != nil {
					c.JSON(http.StatusInternalServerError, gin.H{"error": "บันทึกลิงก์แชร์ไม่สำเร็จ: " + saveErr.Error()})
					return
				}
			}
		}

		shareURL := fmt.Sprintf("%s/share/report/%s", resolvePublicBaseURL(c), linkExport.Token)
		c.JSON(http.StatusOK, gin.H{
			"message":    "สร้างลิงก์สำหรับแชร์รายงานสำเร็จ (หมดอายุใน 7 วัน)",
			"exportType": "link",
			"shareUrl":   shareURL,
			"token":      linkExport.Token,
			"expiresAt":  linkExport.ExpiresAt,
			"data":       linkExport,
		})
		return
	}

	var exported models.ExportedRecord
	err = database.DB.Where("tongue_record_id = ? AND type = ?", record.ID, "pdf").
		Order("created_at DESC").
		First(&exported).Error

	needGenerate := true
	if err == nil && strings.HasPrefix(exported.PdfURL, "/uploads/reports/") && exported.ExpiresAt.After(time.Now()) {
		diskPath := filepath.FromSlash(strings.TrimPrefix(exported.PdfURL, "/"))
		if _, statErr := os.Stat(diskPath); statErr == nil {
			needGenerate = false
		}
	}

	if needGenerate {
		pdfURL, genErr := service.GenerateTongueReportPDF(record, user)
		if genErr != nil {
			c.JSON(http.StatusInternalServerError, gin.H{"error": "สร้างไฟล์รายงาน PDF ลิ้นไม่สำเร็จ: " + genErr.Error()})
			return
		}

		tngID := record.ID
		expiresAt := time.Now().Add(7 * 24 * time.Hour)
		if err == nil && exported.ID != 0 {
			exported.PdfURL = pdfURL
			exported.ExpiresAt = expiresAt
			_ = database.DB.Save(&exported).Error
		} else {
			exported = models.ExportedRecord{
				TongueRecordID: &tngID,
				Type:           "pdf",
				PdfURL:         pdfURL,
				ExpiresAt:      expiresAt,
			}
			if saveErr := database.DB.Create(&exported).Error; saveErr != nil {
				c.JSON(http.StatusInternalServerError, gin.H{"error": "บันทึกประวัติการส่งออก PDF ลิ้นไม่สำเร็จ: " + saveErr.Error()})
				return
			}
		}
	}

	c.JSON(http.StatusOK, gin.H{
		"message":    "สร้างไฟล์รายงาน PDF สำเร็จ",
		"exportType": "pdf",
		"pdfUrl":     exported.PdfURL,
		"data":       exported,
	})
}

// RevokeTeethShareLink - DELETE /api/v1/records/:id/export/link ยกเลิกลิงก์แชร์รายงานฟันทันที
func RevokeTeethShareLink(c *gin.Context) {
	userVal, exists := c.Get("currentUser")
	if !exists {
		c.JSON(http.StatusUnauthorized, gin.H{"error": "Unauthorized"})
		return
	}
	user := userVal.(models.User)

	id := c.Param("id")
	var record models.Record
	if err := database.DB.Where("id = ? AND user_id = ?", id, user.ID).First(&record).Error; err != nil {
		c.JSON(http.StatusNotFound, gin.H{"error": "ไม่พบข้อมูลผลการตรวจฟัน"})
		return
	}

	res := database.DB.Where("record_id = ? AND type = ?", record.ID, "link").Delete(&models.ExportedRecord{})
	if res.Error != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "ยกเลิกลิงก์แชร์ไม่สำเร็จ"})
		return
	}

	c.JSON(http.StatusOK, gin.H{
		"message": "ยกเลิกลิงก์แชร์รายงานเรียบร้อยแล้ว",
		"revoked": res.RowsAffected > 0,
	})
}

// RevokeTongueShareLink - DELETE /api/v1/tongue-records/:id/export/link ยกเลิกลิงก์แชร์รายงานลิ้นทันที
func RevokeTongueShareLink(c *gin.Context) {
	userVal, exists := c.Get("currentUser")
	if !exists {
		c.JSON(http.StatusUnauthorized, gin.H{"error": "Unauthorized"})
		return
	}
	user := userVal.(models.User)

	id := c.Param("id")
	var record models.TongueRecord
	if err := database.DB.Where("id = ? AND user_id = ?", id, user.ID).First(&record).Error; err != nil {
		c.JSON(http.StatusNotFound, gin.H{"error": "ไม่พบข้อมูลผลการตรวจลิ้น"})
		return
	}

	res := database.DB.Where("tongue_record_id = ? AND type = ?", record.ID, "link").Delete(&models.ExportedRecord{})
	if res.Error != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "ยกเลิกลิงก์แชร์ไม่สำเร็จ"})
		return
	}

	c.JSON(http.StatusOK, gin.H{
		"message": "ยกเลิกลิงก์แชร์รายงานเรียบร้อยแล้ว",
		"revoked": res.RowsAffected > 0,
	})
}

// ViewSharedReport - GET /share/report/:token หน้าเว็บ HTML สาธารณะสำหรับดูรายงานที่แชร์ (ไม่ต้องใช้ Auth Token)
func ViewSharedReport(c *gin.Context) {
	token := strings.TrimSpace(c.Param("token"))
	c.Header("Content-Type", "text/html; charset=utf-8")

	if token == "" {
		c.Status(http.StatusGone)
		_ = service.RenderExpiredReportHTML(c.Writer)
		return
	}

	var exported models.ExportedRecord
	err := database.DB.Where("token = ? AND type = ?", token, "link").First(&exported).Error
	if err != nil || time.Now().After(exported.ExpiresAt) {
		c.Status(http.StatusGone)
		_ = service.RenderExpiredReportHTML(c.Writer)
		return
	}

	// กรณีเป็นรายงานฟัน
	if exported.RecordID != nil {
		var record models.Record
		err := database.DB.Preload("User").
			Preload("RecordImages").
			Preload("ToothAssessments").
			First(&record, *exported.RecordID).Error
		if err != nil {
			c.Status(http.StatusGone)
			_ = service.RenderExpiredReportHTML(c.Writer)
			return
		}
		var user models.User
		if record.User != nil {
			user = *record.User
		}
		viewData := service.BuildTeethShareViewData(record, user, exported.Token, exported.ExpiresAt)
		c.Status(http.StatusOK)
		_ = service.RenderSharedReportHTML(c.Writer, viewData)
		return
	}

	// กรณีเป็นรายงานลิ้น
	if exported.TongueRecordID != nil {
		var record models.TongueRecord
		err := database.DB.Preload("User").
			Preload("Features").
			First(&record, *exported.TongueRecordID).Error
		if err != nil {
			c.Status(http.StatusGone)
			_ = service.RenderExpiredReportHTML(c.Writer)
			return
		}
		var user models.User
		if record.User != nil {
			user = *record.User
		}
		viewData := service.BuildTongueShareViewData(record, user, exported.Token, exported.ExpiresAt)
		c.Status(http.StatusOK)
		_ = service.RenderSharedReportHTML(c.Writer, viewData)
		return
	}

	c.Status(http.StatusGone)
	_ = service.RenderExpiredReportHTML(c.Writer)
}

// DownloadSharedReportPDF - GET /share/report/:token/pdf ดาวน์โหลดไฟล์ PDF จากหน้าเว็บ Share Link
func DownloadSharedReportPDF(c *gin.Context) {
	token := strings.TrimSpace(c.Param("token"))
	var exported models.ExportedRecord
	err := database.DB.Where("token = ? AND type = ?", token, "link").First(&exported).Error
	if token == "" || err != nil || time.Now().After(exported.ExpiresAt) {
		c.Header("Content-Type", "text/html; charset=utf-8")
		c.Status(http.StatusGone)
		_ = service.RenderExpiredReportHTML(c.Writer)
		return
	}

	if exported.RecordID != nil {
		var record models.Record
		if err := database.DB.Preload("User").Preload("RecordImages").Preload("ToothAssessments").First(&record, *exported.RecordID).Error; err != nil {
			c.String(http.StatusNotFound, "Report data not found")
			return
		}
		var user models.User
		if record.User != nil {
			user = *record.User
		}

		// ใช้ไฟล์ PDF เดิมถ้ามีอยู่บนดิสก์ หรือสร้างใหม่ทันที
		var pdfExp models.ExportedRecord
		diskPath := ""
		if findErr := database.DB.Where("record_id = ? AND type = ?", record.ID, "pdf").Order("created_at DESC").First(&pdfExp).Error; findErr == nil {
			if strings.HasPrefix(pdfExp.PdfURL, "/uploads/reports/") {
				candidate := filepath.FromSlash(strings.TrimPrefix(pdfExp.PdfURL, "/"))
				if _, statErr := os.Stat(candidate); statErr == nil {
					diskPath = candidate
				}
			}
		}
		if diskPath == "" {
			pdfURL, genErr := service.GenerateTeethReportPDF(record, user)
			if genErr != nil {
				c.String(http.StatusInternalServerError, "Failed to generate PDF report")
				return
			}
			diskPath = filepath.FromSlash(strings.TrimPrefix(pdfURL, "/"))
		}

		downloadName := fmt.Sprintf("Dental_Caries_Report_%04d.pdf", record.ID)
		c.FileAttachment(diskPath, downloadName)
		return
	}

	if exported.TongueRecordID != nil {
		var record models.TongueRecord
		if err := database.DB.Preload("User").Preload("Features").First(&record, *exported.TongueRecordID).Error; err != nil {
			c.String(http.StatusNotFound, "Report data not found")
			return
		}
		var user models.User
		if record.User != nil {
			user = *record.User
		}

		var pdfExp models.ExportedRecord
		diskPath := ""
		if findErr := database.DB.Where("tongue_record_id = ? AND type = ?", record.ID, "pdf").Order("created_at DESC").First(&pdfExp).Error; findErr == nil {
			if strings.HasPrefix(pdfExp.PdfURL, "/uploads/reports/") {
				candidate := filepath.FromSlash(strings.TrimPrefix(pdfExp.PdfURL, "/"))
				if _, statErr := os.Stat(candidate); statErr == nil {
					diskPath = candidate
				}
			}
		}
		if diskPath == "" {
			pdfURL, genErr := service.GenerateTongueReportPDF(record, user)
			if genErr != nil {
				c.String(http.StatusInternalServerError, "Failed to generate PDF report")
				return
			}
			diskPath = filepath.FromSlash(strings.TrimPrefix(pdfURL, "/"))
		}

		downloadName := fmt.Sprintf("Tongue_Health_Report_%04d.pdf", record.ID)
		c.FileAttachment(diskPath, downloadName)
		return
	}

	c.String(http.StatusNotFound, "Report not found")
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
// Tongue Screening Handlers (เชื่อมต่อ TongueDx Two-Stage FastAPI 8 Labels)
// ============================================================================

// GetTongueDxHealth - GET /health/tonguedx ตรวจสอบสถานะการเชื่อมต่อกับ TongueDx FastAPI
func GetTongueDxHealth(c *gin.Context) {
	healthData, err := service.CheckTongueDxHealth()
	if err != nil {
		c.JSON(http.StatusServiceUnavailable, gin.H{
			"status":          "unreachable",
			"tonguedxBaseUrl": service.GetTongueDxBaseURL(),
			"error":           err.Error(),
		})
		return
	}
	c.JSON(http.StatusOK, gin.H{
		"status":          "connected",
		"tonguedxBaseUrl": service.GetTongueDxBaseURL(),
		"tonguedx":        healthData,
	})
}

// CreateTongueRecord - POST /api/v1/tongue-records รับรูปถ่ายลิ้น -> ส่งเข้า TongueDx FastAPI -> บันทึกลง DB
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
		} else if files := form.File["file"]; len(files) > 0 {
			targetFile = files[0]
		}
	}
	if targetFile == nil {
		if single, err := c.FormFile("image"); err == nil && single != nil {
			targetFile = single
		} else if single, err := c.FormFile("file"); err == nil && single != nil {
			targetFile = single
		}
	}
	if targetFile == nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": "กรุณาอัปโหลดรูปภาพลิ้น (field: image, images หรือ file)"})
		return
	}

	imageURL, err := saveUploadedFile(c, targetFile, user.ID, 0)
	if err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "บันทึกรูปภาพลิ้นไม่สำเร็จ: " + err.Error()})
		return
	}
	// ตำแหน่งไฟล์บน Disk เช่น uploads/user1_xxx_0.jpg
	savedDiskPath := filepath.FromSlash(strings.TrimPrefix(imageURL, "/"))

	// ส่งรูปไปวิเคราะห์ที่ TongueDx FastAPI (POST /predict)
	predictResp, err := service.PredictTongueFromFile(savedDiskPath)
	if err != nil {
		// ลบไฟล์รูปที่อัปโหลดทิ้งเมื่อวิเคราะห์ไม่สำเร็จ เพื่อไม่ให้ค้างในโฟลเดอร์ uploads/
		_ = os.Remove(savedDiskPath)

		var apiErr *service.TongueDxAPIError
		if errors.As(err, &apiErr) {
			c.JSON(apiErr.StatusCode, gin.H{
				"error": apiErr.Message,
				"code":  apiErr.Code,
			})
			return
		}
		c.JSON(http.StatusBadGateway, gin.H{
			"error": "เกิดข้อผิดพลาดในการวิเคราะห์ภาพลิ้น: " + err.Error(),
		})
		return
	}

	// กรณีที่ 2 ตามสเปก: ตรวจไม่พบลิ้นในภาพ (detected: false)
	if !predictResp.Detected || len(predictResp.Detections) == 0 {
		_ = os.Remove(savedDiskPath)
		c.JSON(http.StatusUnprocessableEntity, gin.H{
			"error":    "ตรวจไม่พบลิ้นในภาพ กรุณาถ่ายภาพใหม่ให้เห็นลิ้นชัดเจนในกรอบวงรี",
			"code":     "TONGUE_NOT_DETECTED",
			"detected": false,
		})
		return
	}

	// นำผลกรอบลิ้นที่ความมั่นใจสูงสุด (detections[0]) มาบันทึกครบทั้ง 8 คลาส
	topDet := predictResp.Detections[0]
	features := make([]models.TongueFeature, 0, len(models.AllTongueLabels))
	detectedCount := 0

	for _, label := range models.AllTongueLabels {
		key := string(label)
		isDetected := topDet.Predictions[key]
		prob := topDet.Probabilities[key]
		thresh, hasThresh := topDet.Thresholds[key]
		if !hasThresh {
			thresh = 0.5
		}
		if isDetected {
			detectedCount++
		}

		features = append(features, models.TongueFeature{
			Label:      label,
			IsDetected: isDetected,
			Confidence: prob,
			Threshold:  thresh,
		})
	}

	// บันทึกภาพที่วาดกรอบตรวจจับแล้ว (annotated_image_base64) ลงโฟลเดอร์ uploads/
	annotatedImageURL := ""
	if predictResp.AnnotatedImageBase64 != "" {
		if savedAnnotated, saveErr := service.SaveBase64ImageToUploads(predictResp.AnnotatedImageBase64, user.ID, "annotated"); saveErr == nil {
			annotatedImageURL = savedAnnotated
		}
	}
	// ล้าง Base64 ออกจาก struct ก่อนส่ง JSON กลับ เพื่อไม่ให้ payload มีขนาดใหญ่เกินไป
	topDet.CropImageBase64 = ""

	tongueRecord := models.TongueRecord{
		UserID:             user.ID,
		ImageURL:           imageURL,
		AnnotatedImageURL:  annotatedImageURL,
		DetectedCount:      detectedCount,
		DetectorConfidence: topDet.DetectorConfidence,
		InferenceTimeMs:    predictResp.InferenceTimeMs,
		Features:           features,
	}

	err = database.DB.Transaction(func(tx *gorm.DB) error {
		return tx.Create(&tongueRecord).Error
	})
	if err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "บันทึกผลการตรวจลิ้นไม่สำเร็จ: " + err.Error()})
		return
	}

	c.JSON(http.StatusCreated, gin.H{
		"message":   "วิเคราะห์และบันทึกผลการตรวจลิ้นสำเร็จ",
		"data":      tongueRecord,
		"detection": topDet,
		"timing":    predictResp.Timing,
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
