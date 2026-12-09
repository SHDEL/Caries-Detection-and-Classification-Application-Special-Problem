package service

import (
	"app-backend/internal/models"
	"crypto/rand"
	"encoding/hex"
	"fmt"
	"html/template"
	"io"
	"strings"
	"time"
)

// GenerateShareToken สุ่ม Token ความปลอดภัยสูงความยาว 32 ตัวอักษร (128-bit crypto/rand)
func GenerateShareToken() (string, error) {
	b := make([]byte, 16)
	if _, err := rand.Read(b); err != nil {
		return "", err
	}
	return hex.EncodeToString(b), nil
}

// SharedImageItem รูปภาพแต่ละใบที่แสดงบนหน้าเว็บ Share Link
type SharedImageItem struct {
	URL     string
	Caption string
}

// SharedAssessmentItem รายการผลวิเคราะห์แต่ละจุดบนหน้าเว็บ Share Link
type SharedAssessmentItem struct {
	Title       string
	Subtitle    string
	Meta        string
	BadgeText   string
	BadgeClass  string // "badge-warn", "badge-orange", "badge-danger", "badge-ok"
}

// SharedReportViewData ข้อมูลสำหรับเรนเดอร์หน้า HTML Report (รองรับทั้งฟันและลิ้น)
type SharedReportViewData struct {
	Token           string
	DownloadPDFPath string
	IsTongue        bool
	ReportTitle     string
	ReportSubtitle  string
	ReportCode      string
	PatientDisplay  string
	ScreenedAt      string
	ExpiresAt       string
	PrimaryMetric   string
	PrimarySubtext  string
	SummaryPills    []string
	Images          []SharedImageItem
	SectionHeading  string
	EmptyMessage    string
	Assessments     []SharedAssessmentItem
}

// BuildTeethShareViewData แปลงข้อมูล Record (ฟัน) เป็น ViewData สำหรับเรนเดอร์ HTML
func BuildTeethShareViewData(record models.Record, user models.User, token string, expiresAt time.Time) SharedReportViewData {
	statusText := "Good Oral Health"
	if record.Score < 60 {
		statusText = "Dental Consultation Recommended"
	} else if record.Score < 80 {
		statusText = "Monitoring Recommended"
	}

	angleNames := []string{"Angle 1: Front View", "Angle 2: Upper Arch", "Angle 3: Lower Arch"}
	imgs := make([]SharedImageItem, 0, len(record.RecordImages))
	for i, img := range record.RecordImages {
		caption := fmt.Sprintf("Captured Image %d", i+1)
		if i < len(angleNames) {
			caption = angleNames[i]
		}
		imgs = append(imgs, SharedImageItem{
			URL:     normalizeWebImageURL(img.ImageURL),
			Caption: caption,
		})
	}

	items := make([]SharedAssessmentItem, 0, len(record.ToothAssessments))
	for _, a := range record.ToothAssessments {
		stage, guidance, _, _, _ := describeCariesSeverity(a.Severity)
		badgeClass := "badge-warn"
		switch a.Severity {
		case models.SeverityModerate:
			badgeClass = "badge-orange"
		case models.SeverityAdvance:
			badgeClass = "badge-danger"
		}
		items = append(items, SharedAssessmentItem{
			Title:      fmt.Sprintf("Tooth #%d", a.Number),
			Subtitle:   guidance,
			Meta:       "ADA Caries Classification System",
			BadgeText:  stage,
			BadgeClass: badgeClass,
		})
	}

	totalDetected := record.TotalInitial + record.TotalModerate + record.TotalAdvance

	return SharedReportViewData{
		Token:           token,
		DownloadPDFPath: fmt.Sprintf("/share/report/%s/pdf", token),
		IsTongue:        false,
		ReportTitle:     "Dental Caries AI Screening Report",
		ReportSubtitle:  "Preliminary Intraoral & ADA Caries Classification Assessment",
		ReportCode:      fmt.Sprintf("CARIES-%04d", record.ID),
		PatientDisplay:  formatPatientDisplay(user),
		ScreenedAt:      formatEnglishTimestamp(record.CreatedAt),
		ExpiresAt:       formatEnglishTimestamp(expiresAt),
		PrimaryMetric:   fmt.Sprintf("%d / 100", record.Score),
		PrimarySubtext:  statusText,
		SummaryPills: []string{
			fmt.Sprintf("Total Detected: %d", totalDetected),
			fmt.Sprintf("Initial: %d", record.TotalInitial),
			fmt.Sprintf("Moderate: %d", record.TotalModerate),
			fmt.Sprintf("Advanced: %d", record.TotalAdvance),
		},
		Images:         imgs,
		SectionHeading: fmt.Sprintf("Tooth-by-Tooth AI Assessment (%d Detected)", len(items)),
		EmptyMessage:   "No visible carious lesions were detected in this screening session.",
		Assessments:    items,
	}
}

// BuildTongueShareViewData แปลงข้อมูล TongueRecord (ลิ้น 8 Labels) เป็น ViewData สำหรับเรนเดอร์ HTML
func BuildTongueShareViewData(record models.TongueRecord, user models.User, token string, expiresAt time.Time) SharedReportViewData {
	var imgs []SharedImageItem
	if strings.TrimSpace(record.AnnotatedImageURL) != "" {
		imgs = append(imgs, SharedImageItem{
			URL:     normalizeWebImageURL(record.AnnotatedImageURL),
			Caption: "AI Detection Annotated View",
		})
	}
	if strings.TrimSpace(record.ImageURL) != "" {
		imgs = append(imgs, SharedImageItem{
			URL:     normalizeWebImageURL(record.ImageURL),
			Caption: "Original Captured View",
		})
	}

	items := make([]SharedAssessmentItem, 0, len(record.Features))
	// แสดงรายการที่ตรวจพบขึ้นก่อนตามด้วยรายการปกติ
	for _, passDetected := range []bool{true, false} {
		for _, f := range record.Features {
			if f.IsDetected != passDetected {
				continue
			}
			badgeText := "Normal"
			badgeClass := "badge-ok"
			if f.IsDetected {
				badgeText = "DETECTED"
				badgeClass = "badge-orange"
			}
			items = append(items, SharedAssessmentItem{
				Title:      string(f.Label),
				Subtitle:   describeTongueLabel(f.Label),
				Meta:       fmt.Sprintf("AI Probability: %.1f%%  (Optimal Threshold: %.0f%%)", f.Confidence*100, f.Threshold*100),
				BadgeText:  badgeText,
				BadgeClass: badgeClass,
			})
		}
	}

	subtext := "Two-Stage RF-DETR + Swin Multi-Label Analysis"
	pills := []string{
		fmt.Sprintf("Positive Indicators: %d / 8", record.DetectedCount),
	}
	if record.DetectorConfidence > 0 {
		pills = append(pills, fmt.Sprintf("Stage-1 Detector Confidence: %.1f%%", record.DetectorConfidence*100))
	}

	return SharedReportViewData{
		Token:           token,
		DownloadPDFPath: fmt.Sprintf("/share/report/%s/pdf", token),
		IsTongue:        true,
		ReportTitle:     "Tongue Health AI Screening Report",
		ReportSubtitle:  "Two-Stage Multi-Label Tongue Feature Assessment (8 Indicators)",
		ReportCode:      fmt.Sprintf("TONGUE-%04d", record.ID),
		PatientDisplay:  formatPatientDisplay(user),
		ScreenedAt:      formatEnglishTimestamp(record.CreatedAt),
		ExpiresAt:       formatEnglishTimestamp(expiresAt),
		PrimaryMetric:   fmt.Sprintf("%d / 8", record.DetectedCount),
		PrimarySubtext:  subtext,
		SummaryPills:    pills,
		Images:          imgs,
		SectionHeading:  "Clinical Tongue Feature Classification (8 Indicators)",
		EmptyMessage:    "No feature classification items available.",
		Assessments:     items,
	}
}

func normalizeWebImageURL(raw string) string {
	trimmed := strings.TrimSpace(raw)
	if trimmed == "" {
		return ""
	}
	if strings.HasPrefix(trimmed, "http://") || strings.HasPrefix(trimmed, "https://") || strings.HasPrefix(trimmed, "/") {
		return trimmed
	}
	return "/" + trimmed
}

func RenderSharedReportHTML(w io.Writer, data SharedReportViewData) error {
	tmpl, err := template.New("shared_report").Parse(sharedReportHTMLTemplate)
	if err != nil {
		return err
	}
	return tmpl.Execute(w, data)
}

func RenderExpiredReportHTML(w io.Writer) error {
	_, err := io.WriteString(w, expiredReportHTML)
	return err
}

const expiredReportHTML = `<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8">
  <meta name="viewport" content="width=device-width, initial-scale=1.0">
  <title>Report Link Expired</title>
  <style>
    * { box-sizing: border-box; margin: 0; padding: 0; font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, Helvetica, Arial, sans-serif; }
    body { background: #F6F5FA; color: #1F2937; display: flex; align-items: center; justify-content: center; min-height: 100vh; padding: 24px; }
    .card { background: #FFFFFF; max-width: 460px; width: 100%; border-radius: 24px; padding: 36px 28px; text-align: center; box-shadow: 0 12px 32px rgba(86, 11, 172, 0.08); }
    .icon { width: 64px; height: 64px; border-radius: 50%; background: #FEE2E2; color: #DC2626; display: inline-flex; align-items: center; justify-content: center; font-size: 28px; font-weight: bold; margin-bottom: 18px; }
    h1 { font-size: 21px; color: #111827; margin-bottom: 10px; }
    p { font-size: 14.5px; color: #6B7280; line-height: 1.6; }
  </style>
</head>
<body>
  <div class="card">
    <div class="icon">!</div>
    <h1>Report Link Expired or Revoked</h1>
    <p>This shared screening report link is no longer active. Shared report links automatically expire after 7 days or when canceled by the patient.</p>
  </div>
</body>
</html>`

const sharedReportHTMLTemplate = `<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8">
  <meta name="viewport" content="width=device-width, initial-scale=1.0">
  <title>{{.ReportTitle}} - {{.ReportCode}}</title>
  <style>
    * { box-sizing: border-box; margin: 0; padding: 0; font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, Helvetica, Arial, sans-serif; }
    body { background: #F5F4F9; color: #1F2937; padding-bottom: 48px; }
    .topbar {
      position: sticky; top: 0; z-index: 20;
      background: linear-gradient(90deg, #560BAC 0%, #9E00FF 100%);
      color: #FFFFFF; padding: 14px 20px;
      box-shadow: 0 4px 16px rgba(86, 11, 172, 0.18);
    }
    .topbar-inner {
      max-width: 780px; margin: 0 auto;
      display: flex; align-items: center; justify-content: space-between; gap: 12px;
    }
    .brand-title { font-size: 16px; font-weight: 700; letter-spacing: 0.2px; }
    .brand-sub { font-size: 12px; opacity: 0.86; margin-top: 2px; }
    .download-btn {
      display: inline-flex; align-items: center; gap: 6px;
      background: #FFFFFF; color: #560BAC; text-decoration: none;
      font-size: 13px; font-weight: 700; padding: 9px 15px;
      border-radius: 20px; white-space: nowrap;
      box-shadow: 0 2px 8px rgba(0, 0, 0, 0.14);
      transition: transform 0.15s ease;
    }
    .download-btn:active { transform: scale(0.97); }
    .container { max-width: 780px; margin: 20px auto 0; padding: 0 16px; }
    .expiry-banner {
      background: #EDE9FE; color: #5B21B6; font-size: 12.5px; font-weight: 600;
      padding: 9px 14px; border-radius: 14px; margin-bottom: 16px;
      display: flex; justify-content: space-between; flex-wrap: wrap; gap: 6px;
    }
    .card {
      background: #FFFFFF; border-radius: 22px; padding: 20px;
      box-shadow: 0 6px 20px rgba(17, 24, 39, 0.05); margin-bottom: 18px;
    }
    .summary-grid {
      display: flex; flex-wrap: wrap; justify-content: space-between; align-items: center; gap: 16px;
    }
    .metric-box {
      background: linear-gradient(135deg, #3B0086 0%, #9E00FF 100%);
      color: #FFFFFF; border-radius: 18px; padding: 16px 22px; min-width: 150px; text-align: center;
    }
    .metric-val { font-size: 28px; font-weight: 800; }
    .metric-label { font-size: 11.5px; opacity: 0.9; margin-top: 3px; }
    .meta-info { flex: 1; min-width: 220px; }
    .meta-info h1 { font-size: 19px; color: #111827; margin-bottom: 4px; }
    .meta-info .sub { font-size: 13px; color: #6B7280; margin-bottom: 10px; }
    .meta-row { font-size: 13px; color: #374151; margin-bottom: 4px; }
    .pills { display: flex; flex-wrap: wrap; gap: 8px; margin-top: 12px; }
    .pill {
      background: #F3F4F6; color: #374151; font-size: 12px; font-weight: 600;
      padding: 5px 11px; border-radius: 12px;
    }
    .section-title { font-size: 16px; font-weight: 700; color: #111827; margin-bottom: 14px; }
    .gallery {
      display: flex; gap: 12px; overflow-x: auto; scroll-snap-type: x mandatory;
      padding-bottom: 6px;
    }
    .gallery-item {
      flex: 0 0 calc(50% - 6px); min-width: 250px; scroll-snap-align: start;
      background: #F9FAFB; border: 1px solid #E5E7EB; border-radius: 18px;
      overflow: hidden; cursor: zoom-in; position: relative;
    }
    @media (max-width: 560px) { .gallery-item { flex: 0 0 88%; } }
    .gallery-item img { width: 100%; height: 220px; object-fit: cover; display: block; }
    .img-caption {
      padding: 9px 12px; font-size: 12.5px; font-weight: 600; color: #374151;
      background: #FFFFFF; border-top: 1px solid #F3F4F6;
      display: flex; justify-content: space-between; align-items: center;
    }
    .assessment-list { display: flex; flex-direction: column; gap: 10px; }
    .assessment-item {
      display: flex; justify-content: space-between; align-items: center; gap: 12px;
      padding: 14px 16px; border-radius: 16px; border: 1px solid #F3F4F6; background: #FAFAFC;
    }
    .a-title { font-size: 14.5px; font-weight: 700; color: #111827; }
    .a-sub { font-size: 12.5px; color: #4B5563; margin-top: 3px; line-height: 1.4; }
    .a-meta { font-size: 11.5px; color: #9CA3AF; margin-top: 3px; }
    .badge {
      font-size: 11.5px; font-weight: 700; padding: 5px 11px; border-radius: 12px; white-space: nowrap;
    }
    .badge-warn { background: #FEF3C7; color: #B45309; }
    .badge-orange { background: #FFEDD5; color: #C2410C; }
    .badge-danger { background: #FEE2E2; color: #DC2626; }
    .badge-ok { background: #DCFCE7; color: #15803D; }
    .empty-box {
      background: #ECFDF5; border: 1px solid #A7F3D0; color: #166534;
      padding: 14px 16px; border-radius: 14px; font-size: 13.5px; font-weight: 600;
    }
    .disclaimer {
      background: #FFFBEB; border: 1px solid #FDE68A; color: #92400E;
      border-radius: 18px; padding: 16px 18px; font-size: 12.5px; line-height: 1.55;
    }
    .disclaimer strong { display: block; margin-bottom: 4px; font-size: 13px; }
    /* Lightbox Modal */
    .lightbox {
      display: none; position: fixed; inset: 0; z-index: 100;
      background: rgba(0, 0, 0, 0.9); align-items: center; justify-content: center;
      padding: 20px; flex-direction: column;
    }
    .lightbox.open { display: flex; }
    .lightbox img { max-width: 96vw; max-height: 82vh; border-radius: 12px; object-fit: contain; }
    .lightbox-caption { color: #FFFFFF; margin-top: 12px; font-size: 14px; font-weight: 600; }
    .lightbox-close {
      position: absolute; top: 18px; right: 20px; background: rgba(255,255,255,0.18);
      color: #FFFFFF; border: none; width: 40px; height: 40px; border-radius: 50%;
      font-size: 22px; cursor: pointer;
    }
  </style>
</head>
<body>
  <header class="topbar">
    <div class="topbar-inner">
      <div>
        <div class="brand-title">AI Oral &amp; Tongue Screening</div>
        <div class="brand-sub">Report ID: {{.ReportCode}}</div>
      </div>
      <a class="download-btn" href="{{.DownloadPDFPath}}">
        <span>&#8681; Download PDF</span>
      </a>
    </div>
  </header>

  <main class="container">
    <div class="expiry-banner">
      <span>Shared Clinical Screening Viewer</span>
      <span>Link Expires: {{.ExpiresAt}}</span>
    </div>

    <section class="card">
      <div class="summary-grid">
        <div class="meta-info">
          <h1>{{.ReportTitle}}</h1>
          <div class="sub">{{.ReportSubtitle}}</div>
          <div class="meta-row"><strong>Patient Account:</strong> {{.PatientDisplay}}</div>
          <div class="meta-row"><strong>Screening Date:</strong> {{.ScreenedAt}}</div>
          <div class="pills">
            {{range .SummaryPills}}<span class="pill">{{.}}</span>{{end}}
          </div>
        </div>
        <div class="metric-box">
          <div class="metric-val">{{.PrimaryMetric}}</div>
          <div class="metric-label">{{.PrimarySubtext}}</div>
        </div>
      </div>
    </section>

    {{if .Images}}
    <section class="card">
      <div class="section-title">Captured Screening Images (Tap to Zoom)</div>
      <div class="gallery">
        {{range .Images}}
        <div class="gallery-item" onclick="openLightbox('{{.URL}}', '{{.Caption}}')">
          <img src="{{.URL}}" alt="{{.Caption}}">
          <div class="img-caption">
            <span>{{.Caption}}</span>
            <span style="color:#560BAC;font-size:11.5px;">View Full</span>
          </div>
        </div>
        {{end}}
      </div>
    </section>
    {{end}}

    <section class="card">
      <div class="section-title">{{.SectionHeading}}</div>
      {{if .Assessments}}
      <div class="assessment-list">
        {{range .Assessments}}
        <div class="assessment-item">
          <div>
            <div class="a-title">{{.Title}}</div>
            <div class="a-sub">{{.Subtitle}}</div>
            <div class="a-meta">{{.Meta}}</div>
          </div>
          <span class="badge {{.BadgeClass}}">{{.BadgeText}}</span>
        </div>
        {{end}}
      </div>
      {{else}}
      <div class="empty-box">{{.EmptyMessage}}</div>
      {{end}}
    </section>

    <div class="disclaimer">
      <strong>MEDICAL DISCLAIMER (PRELIMINARY SCREENING ONLY)</strong>
      This report is generated by an Artificial Intelligence preliminary screening system for informational purposes only and DOES NOT constitute a definitive clinical or medical diagnosis. AI predictions may contain false positives or false negatives. Please consult a licensed dentist or qualified healthcare professional for a comprehensive clinical examination and treatment plan.
    </div>
  </main>

  <div id="lightbox" class="lightbox" onclick="closeLightbox()">
    <button class="lightbox-close" onclick="closeLightbox()">&times;</button>
    <img id="lightbox-img" src="" alt="">
    <div id="lightbox-cap" class="lightbox-caption"></div>
  </div>

  <script>
    function openLightbox(url, caption) {
      document.getElementById('lightbox-img').src = url;
      document.getElementById('lightbox-cap').textContent = caption;
      document.getElementById('lightbox').classList.add('open');
    }
    function closeLightbox() {
      document.getElementById('lightbox').classList.remove('open');
    }
  </script>
</body>
</html>`
