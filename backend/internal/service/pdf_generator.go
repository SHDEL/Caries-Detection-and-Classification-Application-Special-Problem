package service

import (
	"app-backend/internal/models"
	"bytes"
	"fmt"
	"image"
	"image/jpeg"
	_ "image/png"
	"io"
	"net/http"
	"os"
	"path/filepath"
	"strings"
	"time"
	"unicode"

	"github.com/go-pdf/fpdf"
)

// GenerateTeethReportPDF สร้างไฟล์รายงาน PDF ภาษาอังกฤษสำหรับผลการตรวจคัดกรองฟันผุ
func GenerateTeethReportPDF(record models.Record, user models.User) (string, error) {
	reportsDir := filepath.Join("uploads", "reports")
	if err := os.MkdirAll(reportsDir, os.ModePerm); err != nil {
		return "", fmt.Errorf("failed to create reports directory: %w", err)
	}

	pdf := fpdf.New("P", "mm", "A4", "")
	pdf.SetMargins(15, 15, 15)
	pdf.SetAutoPageBreak(true, 18)
	pdf.AddPage()

	drawReportHeader(
		pdf,
		"DENTAL CARIES AI SCREENING REPORT",
		"Preliminary Oral Health & ADA Caries Classification Summary",
	)

	// Patient & Screening Summary Card
	patientLabel := formatPatientDisplay(user)
	screenedAt := formatEnglishTimestamp(record.CreatedAt)
	statusText := "Good Oral Health"
	if record.Score < 60 {
		statusText = "Dental Consultation Recommended"
	} else if record.Score < 80 {
		statusText = "Monitoring Recommended"
	}

	pdf.SetFillColor(248, 246, 252)
	pdf.SetDrawColor(220, 212, 238)
	startY := pdf.GetY()
	pdf.Rect(15, startY, 180, 28, "DF")

	pdf.SetXY(20, startY+4)
	pdf.SetFont("Helvetica", "B", 10)
	pdf.SetTextColor(50, 50, 60)
	pdf.CellFormat(90, 6, fmt.Sprintf("Report ID: CARIES-%04d", record.ID), "", 0, "L", false, 0, "")
	pdf.CellFormat(80, 6, fmt.Sprintf("Screening Date: %s", screenedAt), "", 1, "R", false, 0, "")

	pdf.SetX(20)
	pdf.SetFont("Helvetica", "", 10)
	pdf.CellFormat(90, 6, fmt.Sprintf("Patient Account: %s", patientLabel), "", 0, "L", false, 0, "")
	pdf.SetFont("Helvetica", "B", 10)
	pdf.SetTextColor(86, 11, 172)
	pdf.CellFormat(80, 6, fmt.Sprintf("Oral Health Score: %d / 100 (%s)", record.Score, statusText), "", 1, "R", false, 0, "")

	pdf.SetX(20)
	pdf.SetFont("Helvetica", "", 9.5)
	pdf.SetTextColor(80, 80, 90)
	totalLesions := record.TotalInitial + record.TotalModerate + record.TotalAdvance
	pdf.CellFormat(
		170,
		6,
		fmt.Sprintf(
			"Detected Summary: %d Total Carious Area(s)  |  Initial: %d  |  Moderate: %d  |  Advanced: %d",
			totalLesions, record.TotalInitial, record.TotalModerate, record.TotalAdvance,
		),
		"", 1, "L", false, 0, "",
	)

	pdf.SetY(startY + 34)

	// Captured Oral Images Section
	if len(record.RecordImages) > 0 {
		drawSectionHeading(pdf, "1. Captured Intraoral Screening Images")
		maxImgs := len(record.RecordImages)
		if maxImgs > 3 {
			maxImgs = 3
		}
		boxW := 56.0
		boxH := 44.0
		gap := 6.0
		imgStartY := pdf.GetY()
		angleLabels := []string{"Angle 1 (Front View)", "Angle 2 (Upper Arch)", "Angle 3 (Lower Arch)"}

		for i := 0; i < maxImgs; i++ {
			boxX := 15.0 + float64(i)*(boxW+gap)
			caption := fmt.Sprintf("Image %d", i+1)
			if i < len(angleLabels) {
				caption = angleLabels[i]
			}
			drawFittedImageCard(
				pdf,
				record.RecordImages[i].ImageURL,
				fmt.Sprintf("teeth_%d_%d", record.ID, i),
				boxX,
				imgStartY,
				boxW,
				boxH,
				caption,
			)
		}
		pdf.SetY(imgStartY + boxH + 12)
	}

	// Tooth-by-Tooth Assessment Table
	drawSectionHeading(pdf, "2. Tooth-by-Tooth AI Assessment (ADA Caries Classification)")

	if len(record.ToothAssessments) == 0 {
		pdf.SetFillColor(236, 253, 245)
		pdf.SetDrawColor(167, 243, 208)
		pdf.SetTextColor(22, 101, 52)
		pdf.SetFont("Helvetica", "B", 10)
		pdf.CellFormat(180, 11, "  No visible carious lesions were detected in this screening session.", "1", 1, "L", true, 0, "")
		pdf.Ln(4)
	} else {
		// Table Header
		pdf.SetFillColor(86, 11, 172)
		pdf.SetTextColor(255, 255, 255)
		pdf.SetDrawColor(210, 210, 220)
		pdf.SetFont("Helvetica", "B", 9.5)
		pdf.CellFormat(28, 8, "Tooth No.", "1", 0, "C", true, 0, "")
		pdf.CellFormat(42, 8, "ADA CCS Stage", "1", 0, "C", true, 0, "")
		pdf.CellFormat(110, 8, "Preliminary Clinical Interpretation", "1", 1, "L", true, 0, "")

		pdf.SetFont("Helvetica", "", 9)
		for idx, item := range record.ToothAssessments {
			if idx%2 == 0 {
				pdf.SetFillColor(255, 255, 255)
			} else {
				pdf.SetFillColor(250, 249, 253)
			}

			stageTitle, guidance, r, g, b := describeCariesSeverity(item.Severity)

			pdf.SetTextColor(40, 40, 50)
			pdf.CellFormat(28, 8, fmt.Sprintf("#%d", item.Number), "1", 0, "C", true, 0, "")

			pdf.SetFont("Helvetica", "B", 9)
			pdf.SetTextColor(r, g, b)
			pdf.CellFormat(42, 8, stageTitle, "1", 0, "C", true, 0, "")

			pdf.SetFont("Helvetica", "", 8.5)
			pdf.SetTextColor(60, 60, 70)
			pdf.CellFormat(110, 8, " "+guidance, "1", 1, "L", true, 0, "")
		}
		pdf.Ln(6)
	}

	drawMedicalDisclaimer(pdf)

	filename := fmt.Sprintf("caries_report_%d_%d.pdf", record.ID, time.Now().Unix())
	fullPath := filepath.Join(reportsDir, filename)
	if err := pdf.OutputFileAndClose(fullPath); err != nil {
		return "", fmt.Errorf("failed to write PDF file: %w", err)
	}

	return "/uploads/reports/" + filename, nil
}

// GenerateTongueReportPDF สร้างไฟล์รายงาน PDF ภาษาอังกฤษสำหรับผลการตรวจลิ้น 8 คุณลักษณะ
func GenerateTongueReportPDF(record models.TongueRecord, user models.User) (string, error) {
	reportsDir := filepath.Join("uploads", "reports")
	if err := os.MkdirAll(reportsDir, os.ModePerm); err != nil {
		return "", fmt.Errorf("failed to create reports directory: %w", err)
	}

	pdf := fpdf.New("P", "mm", "A4", "")
	pdf.SetMargins(15, 15, 15)
	pdf.SetAutoPageBreak(true, 18)
	pdf.AddPage()

	drawReportHeader(
		pdf,
		"TONGUE HEALTH AI SCREENING REPORT",
		"Two-Stage Multi-Label Tongue Feature Analysis (8 Clinical Indicators)",
	)

	// Patient & Screening Summary Card
	patientLabel := formatPatientDisplay(user)
	screenedAt := formatEnglishTimestamp(record.CreatedAt)

	pdf.SetFillColor(248, 246, 252)
	pdf.SetDrawColor(220, 212, 238)
	startY := pdf.GetY()
	pdf.Rect(15, startY, 180, 26, "DF")

	pdf.SetXY(20, startY+4)
	pdf.SetFont("Helvetica", "B", 10)
	pdf.SetTextColor(50, 50, 60)
	pdf.CellFormat(90, 6, fmt.Sprintf("Report ID: TONGUE-%04d", record.ID), "", 0, "L", false, 0, "")
	pdf.CellFormat(80, 6, fmt.Sprintf("Screening Date: %s", screenedAt), "", 1, "R", false, 0, "")

	pdf.SetX(20)
	pdf.SetFont("Helvetica", "", 10)
	pdf.CellFormat(90, 6, fmt.Sprintf("Patient Account: %s", patientLabel), "", 0, "L", false, 0, "")
	pdf.SetFont("Helvetica", "B", 10)
	pdf.SetTextColor(86, 11, 172)
	pdf.CellFormat(80, 6, fmt.Sprintf("Positive Indicators: %d / 8 Detected", record.DetectedCount), "", 1, "R", false, 0, "")

	pdf.SetX(20)
	pdf.SetFont("Helvetica", "", 9)
	pdf.SetTextColor(80, 80, 90)
	detConfPct := record.DetectorConfidence * 100
	if detConfPct > 0 {
		pdf.CellFormat(
			170,
			6,
			fmt.Sprintf("Stage-1 Tongue Detection Confidence: %.1f%%  |  Inference Time: %.0f ms", detConfPct, record.InferenceTimeMs),
			"", 1, "L", false, 0, "",
		)
	} else {
		pdf.CellFormat(170, 6, "Model Pipeline: RF-DETR Tongue Detector + Swin Transformer Multi-Label Classifier", "", 1, "L", false, 0, "")
	}

	pdf.SetY(startY + 32)

	// Captured Images Section (Annotated + Original side-by-side)
	drawSectionHeading(pdf, "1. Captured & AI-Annotated Tongue Images")
	imgStartY := pdf.GetY()
	boxW := 86.0
	boxH := 52.0

	if record.AnnotatedImageURL != "" && record.ImageURL != "" {
		drawFittedImageCard(
			pdf,
			record.AnnotatedImageURL,
			fmt.Sprintf("tongue_ann_%d", record.ID),
			15.0,
			imgStartY,
			boxW,
			boxH,
			"AI Detection Annotated View",
		)
		drawFittedImageCard(
			pdf,
			record.ImageURL,
			fmt.Sprintf("tongue_orig_%d", record.ID),
			15.0+boxW+8.0,
			imgStartY,
			boxW,
			boxH,
			"Original Captured View",
		)
	} else if record.ImageURL != "" {
		drawFittedImageCard(
			pdf,
			record.ImageURL,
			fmt.Sprintf("tongue_single_%d", record.ID),
			52.0,
			imgStartY,
			96.0,
			boxH,
			"Captured Tongue Image",
		)
	}
	pdf.SetY(imgStartY + boxH + 12)

	// 8 Clinical Features Classification Table
	drawSectionHeading(pdf, "2. Multi-Label Clinical Feature Classification (8 Indicators)")

	pdf.SetFillColor(86, 11, 172)
	pdf.SetTextColor(255, 255, 255)
	pdf.SetDrawColor(210, 210, 220)
	pdf.SetFont("Helvetica", "B", 9)
	pdf.CellFormat(30, 8, "Indicator", "1", 0, "L", true, 0, "")
	pdf.CellFormat(84, 8, "Clinical Feature Description", "1", 0, "L", true, 0, "")
	pdf.CellFormat(24, 8, "Probability", "1", 0, "C", true, 0, "")
	pdf.CellFormat(20, 8, "Threshold", "1", 0, "C", true, 0, "")
	pdf.CellFormat(22, 8, "Status", "1", 1, "C", true, 0, "")

	for idx, feat := range record.Features {
		if feat.IsDetected {
			pdf.SetFillColor(255, 247, 237)
		} else if idx%2 == 0 {
			pdf.SetFillColor(255, 255, 255)
		} else {
			pdf.SetFillColor(250, 249, 253)
		}

		pdf.SetFont("Helvetica", "B", 8.5)
		pdf.SetTextColor(40, 40, 50)
		pdf.CellFormat(30, 7.5, " "+string(feat.Label), "1", 0, "L", true, 0, "")

		pdf.SetFont("Helvetica", "", 8.2)
		pdf.SetTextColor(70, 70, 80)
		pdf.CellFormat(84, 7.5, " "+describeTongueLabel(feat.Label), "1", 0, "L", true, 0, "")

		pdf.SetFont("Helvetica", "", 8.5)
		pdf.SetTextColor(40, 40, 50)
		pdf.CellFormat(24, 7.5, fmt.Sprintf("%.1f%%", feat.Confidence*100), "1", 0, "C", true, 0, "")
		pdf.CellFormat(20, 7.5, fmt.Sprintf("%.0f%%", feat.Threshold*100), "1", 0, "C", true, 0, "")

		if feat.IsDetected {
			pdf.SetFont("Helvetica", "B", 8.5)
			pdf.SetTextColor(217, 119, 6)
			pdf.CellFormat(22, 7.5, "DETECTED", "1", 1, "C", true, 0, "")
		} else {
			pdf.SetFont("Helvetica", "", 8.5)
			pdf.SetTextColor(22, 163, 74)
			pdf.CellFormat(22, 7.5, "Normal", "1", 1, "C", true, 0, "")
		}
	}
	pdf.Ln(5)

	drawMedicalDisclaimer(pdf)

	filename := fmt.Sprintf("tongue_report_%d_%d.pdf", record.ID, time.Now().Unix())
	fullPath := filepath.Join(reportsDir, filename)
	if err := pdf.OutputFileAndClose(fullPath); err != nil {
		return "", fmt.Errorf("failed to write tongue PDF file: %w", err)
	}

	return "/uploads/reports/" + filename, nil
}

// ============================================================================
// Internal PDF Drawing & Image Normalization Helpers
// ============================================================================

func drawReportHeader(pdf *fpdf.Fpdf, title, subtitle string) {
	pdf.SetFillColor(86, 11, 172)
	pdf.Rect(15, 14, 180, 20, "F")

	pdf.SetXY(20, 17)
	pdf.SetFont("Helvetica", "B", 14)
	pdf.SetTextColor(255, 255, 255)
	pdf.CellFormat(170, 7, title, "", 1, "L", false, 0, "")

	pdf.SetX(20)
	pdf.SetFont("Helvetica", "", 9.5)
	pdf.SetTextColor(235, 225, 255)
	pdf.CellFormat(170, 5, subtitle, "", 1, "L", false, 0, "")

	pdf.SetY(39)
}

func drawSectionHeading(pdf *fpdf.Fpdf, heading string) {
	pdf.SetFont("Helvetica", "B", 11)
	pdf.SetTextColor(40, 20, 80)
	pdf.CellFormat(180, 7, heading, "", 1, "L", false, 0, "")
	pdf.Ln(1)
}

func drawMedicalDisclaimer(pdf *fpdf.Fpdf) {
	disclaimer := "MEDICAL DISCLAIMER: This document is generated by an Artificial Intelligence preliminary screening system for informational purposes only and DOES NOT constitute a clinical or medical diagnosis. AI predictions may contain false positives or false negatives. Please consult a licensed dentist or qualified healthcare professional for a comprehensive clinical examination and treatment plan."

	pdf.SetFillColor(255, 251, 235)
	pdf.SetDrawColor(245, 158, 11)
	pdf.SetTextColor(146, 64, 14)
	pdf.SetFont("Helvetica", "B", 8.2)

	y := pdf.GetY()
	if y > 250 {
		pdf.AddPage()
	}
	pdf.MultiCell(180, 4.6, disclaimer, "1", "L", true)
}

func drawFittedImageCard(pdf *fpdf.Fpdf, imageURL, alias string, x, y, boxW, boxH float64, caption string) {
	pdf.SetFillColor(248, 249, 251)
	pdf.SetDrawColor(215, 218, 225)
	pdf.Rect(x, y, boxW, boxH, "DF")

	jpegBuf, imgW, imgH, err := loadNormalizedJPEG(imageURL)
	if err == nil && imgW > 0 && imgH > 0 {
		opts := fpdf.ImageOptions{ImageType: "JPG", ReadDpi: true}
		info := pdf.RegisterImageOptionsReader(alias, opts, jpegBuf)
		if info != nil && pdf.Ok() {
			pad := 2.0
			availW := boxW - 2*pad
			availH := boxH - 2*pad

			scale := availW / float64(imgW)
			if availH/float64(imgH) < scale {
				scale = availH / float64(imgH)
			}
			drawW := float64(imgW) * scale
			drawH := float64(imgH) * scale
			drawX := x + (boxW-drawW)/2
			drawY := y + (boxH-drawH)/2

			pdf.ImageOptions(alias, drawX, drawY, drawW, drawH, false, opts, 0, "")
		}
	} else {
		pdf.SetXY(x, y+boxH/2-3)
		pdf.SetFont("Helvetica", "I", 8)
		pdf.SetTextColor(150, 150, 160)
		pdf.CellFormat(boxW, 6, "Image preview unavailable", "", 0, "C", false, 0, "")
	}

	// Caption below frame
	pdf.SetXY(x, y+boxH+1)
	pdf.SetFont("Helvetica", "", 8)
	pdf.SetTextColor(90, 90, 100)
	pdf.CellFormat(boxW, 5, caption, "", 0, "C", false, 0, "")
}

// loadNormalizedJPEG อ่านไฟล์รูปจากโฟลเดอร์ uploads/ หรือ URL แล้วแปลงเป็น JPEG มาตรฐานให้ fpdf ใช้งานได้ปลอดภัย
func loadNormalizedJPEG(imageURL string) (*bytes.Buffer, int, int, error) {
	trimmed := strings.TrimSpace(imageURL)
	if trimmed == "" {
		return nil, 0, 0, fmt.Errorf("empty image url")
	}

	var rawReader io.ReadCloser
	if strings.HasPrefix(trimmed, "http://") || strings.HasPrefix(trimmed, "https://") {
		client := &http.Client{Timeout: 5 * time.Second}
		resp, err := client.Get(trimmed)
		if err != nil {
			return nil, 0, 0, err
		}
		if resp.StatusCode != http.StatusOK {
			resp.Body.Close()
			return nil, 0, 0, fmt.Errorf("http %d", resp.StatusCode)
		}
		rawReader = resp.Body
	} else {
		localPath := filepath.FromSlash(strings.TrimPrefix(trimmed, "/"))
		f, err := os.Open(localPath)
		if err != nil {
			return nil, 0, 0, err
		}
		rawReader = f
	}
	defer rawReader.Close()

	decodedImg, _, err := image.Decode(rawReader)
	if err != nil {
		return nil, 0, 0, err
	}

	var out bytes.Buffer
	if err := jpeg.Encode(&out, decodedImg, &jpeg.Options{Quality: 88}); err != nil {
		return nil, 0, 0, err
	}

	bounds := decodedImg.Bounds()
	return &out, bounds.Dx(), bounds.Dy(), nil
}

func formatPatientDisplay(user models.User) string {
	email := sanitizeASCII(user.Email)
	username := sanitizeASCII(user.Username)
	if username != "" && email != "" && username != email {
		return fmt.Sprintf("%s (%s)", username, email)
	}
	if email != "" {
		return email
	}
	if username != "" {
		return username
	}
	return fmt.Sprintf("User #%d", user.ID)
}

func sanitizeASCII(s string) string {
	var b strings.Builder
	for _, r := range strings.TrimSpace(s) {
		if r >= 32 && r <= 126 && r != unicode.ReplacementChar {
			b.WriteRune(r)
		}
	}
	return strings.TrimSpace(b.String())
}

func formatEnglishTimestamp(t time.Time) string {
	if t.IsZero() {
		t = time.Now()
	}
	ict := time.FixedZone("ICT", 7*3600)
	return t.In(ict).Format("02 Jan 2006, 15:04 ICT")
}

func describeCariesSeverity(sev models.SeverityEnum) (string, string, int, int, int) {
	switch sev {
	case models.SeverityInitial:
		return "Initial Caries", "Early enamel lesion without cavitation; monitor & apply fluoride care.", 180, 83, 9
	case models.SeverityModerate:
		return "Moderate Caries", "Dentin shadow or localized enamel breakdown; dental visit advised.", 234, 88, 12
	case models.SeverityAdvance:
		return "Advanced Caries", "Cavitation reaching dentin; prompt clinical dental treatment needed.", 220, 38, 38
	default:
		return string(sev), "Clinical dental evaluation recommended.", 80, 80, 90
	}
}

func describeTongueLabel(label models.TongueLabelEnum) string {
	switch label {
	case models.TongueLabelPale:
		return "Indicates whether the tongue body appears pale."
	case models.TongueLabelTipSideRed:
		return "Reflects redness on the tip or lateral sides of the tongue."
	case models.TongueLabelSpot:
		return "Denotes the presence of red spots or points on the tongue."
	case models.TongueLabelEcchymosis:
		return "Shows purplish spots or ecchymosis on the tongue surface."
	case models.TongueLabelCrack:
		return "Indicates fissures or cracks on the tongue dorsum."
	case models.TongueLabelToothmark:
		return "Reflects scalloped indentations / tooth marks along tongue margins."
	case models.TongueLabelFurThick:
		return "Describes increased thickness of the tongue coating (fur)."
	case models.TongueLabelFurYellow:
		return "Indicates yellowish discoloration of the tongue coating (fur)."
	default:
		return string(label)
	}
}
