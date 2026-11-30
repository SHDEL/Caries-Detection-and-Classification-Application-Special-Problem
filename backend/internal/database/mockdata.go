package database

import (
	"log"
	"time"

	"app-backend/internal/models"

	"gorm.io/gorm"
)

func SeedMockData(db *gorm.DB) {
	// 1. ระบุ Firebase UID ของบัญชีที่คุณใช้ล็อกอินจริง
	myFirebaseUID := "fsRvA1D4G2UPhaSddOoYHIieCJt1"

	// 2. ค้นหา User จาก UID
	var targetUser models.User
	err := db.Where("uid = ?", myFirebaseUID).First(&targetUser).Error
	if err != nil {
		log.Printf("ยังไม่พบ User ที่มี UID: %s (ล็อกอินผ่าน Flutter ให้ Middleware สร้าง User ก่อน หรือตรวจสอบ UID)", myFirebaseUID)
		return
	}

	// 3. ตรวจสอบว่า User คนนี้เคยมี Record หรือยัง ถ้ามีแล้วไม่ต้อง Seed ซ้ำ
	var recordCount int64
	db.Model(&models.Record{}).Where("user_id = ?", targetUser.ID).Count(&recordCount)
	if recordCount > 0 {
		log.Println("User นี้มีข้อมูล Record ในระบบแล้ว ข้ามขั้นตอน Seeding")
		return
	}

	log.Printf("กำลังสร้าง Mock Records ให้กับ User: %s (ID: %d)...", targetUser.Username, targetUser.ID)

	// 4. ผูก Record รอบล่าสุดเข้ากับ targetUser.ID
	latestRecord := models.Record{
		UserID:        targetUser.ID,
		TotalInitial:  2,
		TotalModerate: 1,
		TotalAdvance:  1,
		Score:         82,
		CreatedAt:     time.Now().Add(-2 * time.Hour),
		RecordImages: []models.RecordImage{
			{
				ImageURL:  "https://www.nationalelfservice.net/content/uploads/2015/03/shutterstock_130972454.jpg",
				CreatedAt: time.Now().Add(-2 * time.Hour),
			},
			{
				ImageURL:  "https://encrypted-tbn0.gstatic.com/images?q=tbn:ANd9GcTm5RiO7qcV7H9TKXaDVmtxMD9k6-R1Z48GtLp-_n-u4g&s=10",
				CreatedAt: time.Now().Add(-2 * time.Hour),
			},
			{
				ImageURL:  "https://www.qub.ac.uk/sites/media/Media,250594,en.jpg",
				CreatedAt: time.Now().Add(-2 * time.Hour),
			},
		},
		ToothAssessments: []models.ToothAssessment{
			{
				Number:    19,                     // ฟันกรามล่างซ้าย
				Severity:  models.SeverityInitial, // รอยโรคระยะแรก (ขาวขุ่น/น้ำตาล ยังไม่เป็นรู) ตาม ADA CCS Table 2
				CreatedAt: time.Now().Add(-2 * time.Hour),
			},
			{
				Number:    14, // ฟันกรามบนซ้าย
				Severity:  models.SeverityInitial,
				CreatedAt: time.Now().Add(-2 * time.Hour),
			},
			{
				Number:    30,                      // ฟันกรามล่างขวา
				Severity:  models.SeverityModerate, // เริ่มกร่อน/มีเงามืดใต้เคลือบฟัน ตาม ADA CCS Table 2
				CreatedAt: time.Now().Add(-2 * time.Hour),
			},
			{
				Number:    3,                      // ฟันกรามบนขวา
				Severity:  models.SeverityAdvance, // ระยะลุกลาม (เป็นรูชัดเจน ทะลุถึงชั้นเนื้อฟัน) ตาม ADA CCS Table 2
				CreatedAt: time.Now().Add(-2 * time.Hour),
			},
		},
		ExportedRecord: &models.ExportedRecord{
			Type:      "pdf",
			PdfURL:    "https://example.com/reports/sample-screening.pdf",
			ExpiresAt: time.Now().Add(7 * 24 * time.Hour),
			CreatedAt: time.Now().Add(-1 * time.Hour),
		},
	}
	db.Create(&latestRecord)

	// 5. ผูก Record รอบย้อนหลัง
	previousRecord := models.Record{
		UserID:        targetUser.ID,
		TotalInitial:  1,
		TotalModerate: 0,
		TotalAdvance:  0,
		Score:         95,
		CreatedAt:     time.Now().Add(-30 * 24 * time.Hour),
	}
	db.Create(&previousRecord)

	log.Println("ผูก Mock Data เข้ากับ User เรียบร้อยแล้ว!")
}
