package handlers

import (
	"app-backend/internal/database"
	"app-backend/internal/models"
	"net/http"

	"github.com/gin-gonic/gin"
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

// GetHistoryRecords - GET /api/v1/records (หน้าแสดงประวัติการสแกนทั้งหมด)
func GetHistoryRecords(c *gin.Context) {
	var records []models.Record
	err := database.DB.Order("created_at DESC").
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
	id := c.Param("id")
	var record models.Record

	err := database.DB.Preload("RecordImages").
		Preload("ToothAssessments").
		Preload("ExportedRecord").
		First(&record, id).Error

	if err != nil {
		c.JSON(http.StatusNotFound, gin.H{"error": "Record not found"})
		return
	}

	c.JSON(http.StatusOK, gin.H{"data": record})
}
