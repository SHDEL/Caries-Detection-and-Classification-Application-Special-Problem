package main

import (
	"app-backend/internal/database"
	"app-backend/internal/handlers"
	"app-backend/internal/middleware"
	"log"
	"net/http"
	"os"

	"github.com/gin-gonic/gin"
	"github.com/joho/godotenv"
)

func main() {

	err := godotenv.Load()
	if err != nil {
		log.Println("Notice: ไม่พบไฟล์ .env ระบบจะใช้ Environment Variable ของระบบแทน")
	}

	port := os.Getenv("PORT")
	if port == "" {
		port = "8080" // กำหนด Default fallback หากไม่ได้ตั้งค่าไว้
	}

	firebaseKeyPath := os.Getenv("FIREBASE_CREDENTIALS")
	if firebaseKeyPath == "" {
		firebaseKeyPath = "firebaseServiceAccountKey.json"
	}

	// พยายามต่อ Database
	database.InitDB()

	if err := middleware.InitFirebaseAuth(firebaseKeyPath); err != nil {
		log.Fatalf("Init Firebase Auth failed: %v", err)
	}

	// สร้างโฟลเดอร์ uploads และ uploads/reports หากยังไม่มี
	if err := os.MkdirAll("uploads/reports", os.ModePerm); err != nil {
		log.Fatalf("ไม่สามารถสร้างโฟลเดอร์ uploads/reports ได้: %v", err)
	}

	r := gin.Default()

	// เปิด Static Route สำหรับดึงรูปภาพที่อัปโหลด
	r.Static("/uploads", "./uploads")

	// ตั้งค่า CORS สำหรับเชื่อมต่อกับ Flutter Mobile
	r.Use(func(c *gin.Context) {
		c.Writer.Header().Set("Access-Control-Allow-Origin", "*")
		c.Writer.Header().Set("Access-Control-Allow-Methods", "POST, GET, OPTIONS, PUT, DELETE")
		c.Writer.Header().Set("Access-Control-Allow-Headers", "Content-Type, Authorization")
		if c.Request.Method == "OPTIONS" {
			c.AbortWithStatus(http.StatusNoContent)
			return
		}
		c.Next()
	})

	// Public route
	r.GET("/health", func(c *gin.Context) {
		c.JSON(http.StatusOK, gin.H{"status": "ok"})
	})

	r.GET("/api/v1/health", func(c *gin.Context) {
		c.JSON(http.StatusOK, gin.H{"status": "ok"})
	})

	// เช็กสถานะการเชื่อมต่อกับ TongueDx FastAPI Inference Service
	r.GET("/health/tonguedx", handlers.GetTongueDxHealth)
	r.GET("/api/v1/health/tonguedx", handlers.GetTongueDxHealth)

	// Public Share Link Routes (สำหรับทันตแพทย์/ผู้รับลิงก์เปิดดูผ่านเว็บและดาวน์โหลด PDF)
	r.GET("/share/report/:token", handlers.ViewSharedReport)
	r.GET("/share/report/:token/pdf", handlers.DownloadSharedReportPDF)

	// Protected Routes (need token)
	api := r.Group("/api/v1")
	api.Use(middleware.AuthRequired())
	{
		// เช็กโปรไฟล์ตนเอง
		api.GET("/me", func(c *gin.Context) {
			user, exists := c.Get("currentUser")
			if !exists {
				c.JSON(http.StatusInternalServerError, gin.H{"error": "User not found"})
				return
			}
			c.JSON(http.StatusOK, gin.H{
				"message": "Authenticated successfully",
				"user":    user,
			})
		})

		// 1. หน้าแรก (Home/Dashboard)
		api.GET("/tips", handlers.GetDentalTips)
		api.GET("/dashboard/summary", handlers.GetDashboardSummary)

		// 2. หน้าประวัติ (History) และรายละเอียดผลตรวจฟัน
		api.GET("/records", handlers.GetHistoryRecords)
		api.GET("/records/:id", handlers.GetRecordDetail)
		api.POST("/records", handlers.CreateScanRecord)
		api.POST("/records/:id/export", handlers.ExportTeethRecord)
		api.DELETE("/records/:id/export/link", handlers.RevokeTeethShareLink)

		// 3. ระบบตรวจสุขภาพลิ้น (Tongue Screening)
		api.GET("/tongue-records", handlers.GetTongueRecords)
		api.GET("/tongue-records/:id", handlers.GetTongueRecordDetail)
		api.POST("/tongue-records", handlers.CreateTongueRecord)
		api.POST("/tongue-records/:id/export", handlers.ExportTongueRecord)
		api.DELETE("/tongue-records/:id/export/link", handlers.RevokeTongueShareLink)

		// 4. อัปโหลดรูปภาพเดี่ยว/หลายไฟล์
		api.POST("/uploads", handlers.UploadImages)
	}

	// รันเซิร์ฟเวอร์ที่ localhost:8080
	r.Run(":" + port)
}
