// Command reportcli runs SQL reports and optional BI API pushes.
package main

import (
	"context"
	"flag"
	"fmt"
	"log"

	"time"

	"archipelago/internal/bi"
	"archipelago/internal/config"
	"archipelago/internal/db"
	"archipelago/internal/export"
	"archipelago/internal/reports"
)

// main parses CLI flags and runs the requested command.
func main() {
	var (
		reportKey  = flag.String("report", "", "Report key to run (e.g. cohort-analysis)")
		outputDir  = flag.String("output", "", "Output directory for JSON reports")
		startDate  = flag.String("start-date", "", "Start date (YYYY-MM-DD) for reports that use date ranges")
		endDate    = flag.String("end-date", "", "End date (YYYY-MM-DD) for reports that use date ranges")
		configPath = flag.String("config", "", "Path to JSON config file")
		dryRun     = flag.Bool("dry-run", false, "Print SQL without executing")
		pushDaily  = flag.Bool("push-daily-sales", false, "Send daily sales report to BI API")
		reportDate = flag.String("date", "", "Report date (YYYY-MM-DD) for daily sales")
		apiURL     = flag.String("api-url", "", "BI API URL (overrides config/env)")
		apiToken   = flag.String("api-token", "", "BI API token (overrides config/env)")
	)
	flag.Parse()

	cfg, err := config.Load(*configPath)
	if err != nil {
		log.Fatalf("config error: %v", err)
	}

	if *outputDir != "" {
		cfg.Output = *outputDir
	}
	if *apiURL != "" {
		cfg.APIURL = *apiURL
	}
	if *apiToken != "" {
		cfg.APIToken = *apiToken
	}

	if *dryRun {
		if *pushDaily {
			fmt.Println(reports.DailySalesSQL())
			return
		}
		if *reportKey == "" {
			log.Fatal("--report is required unless --push-daily-sales is set")
		}
		reportMap, err := reports.LoadAll()
		if err != nil {
			log.Fatalf("load reports error: %v", err)
		}
		report, ok := reportMap[*reportKey]
		if !ok {
			log.Fatalf("unknown report: %s", *reportKey)
		}
		fmt.Println(report.SQL)
		return
	}

	if *pushDaily {
		runDailySales(cfg, *reportDate)
		return
	}

	if *reportKey == "" {
		log.Fatal("--report is required unless --push-daily-sales is set")
	}

	reportMap, err := reports.LoadAll()
	if err != nil {
		log.Fatalf("load reports error: %v", err)
	}
	report, ok := reportMap[*reportKey]
	if !ok {
		log.Fatalf("unknown report: %s", *reportKey)
	}

	var params []interface{}
	if report.UsesDateRange {
		start, end, err := parseDateRange(*startDate, *endDate)
		if err != nil {
			log.Fatalf("date range error: %v", err)
		}
		params = append(params, start, end)
	}

	conn, err := db.Open(cfg)
	if err != nil {
		log.Fatalf("db error: %v", err)
	}
	defer conn.Close()

	startTime := time.Now()
	rows, err := conn.Query(report.SQL, params...)
	if err != nil {
		log.Fatalf("query error: %v", err)
	}
	defer rows.Close()

	path, rowCount, err := export.RowsToJSON(report.Key, cfg.Output, rows)
	if err != nil {
		log.Fatalf("export error: %v", err)
	}

	duration := time.Since(startTime)
	log.Printf("report=%s rows=%d duration=%s output=%s", report.Key, rowCount, duration, path)
}

// parseDateRange validates and parses a report date window.
func parseDateRange(startRaw, endRaw string) (time.Time, time.Time, error) {
	if startRaw == "" && endRaw == "" {
		start, end := reports.DefaultDateRange()
		return start, end, nil
	}

	if startRaw == "" || endRaw == "" {
		return time.Time{}, time.Time{}, fmt.Errorf("both --start-date and --end-date must be provided")
	}

	start, err := time.Parse("2006-01-02", startRaw)
	if err != nil {
		return time.Time{}, time.Time{}, fmt.Errorf("invalid start-date: %w", err)
	}

	end, err := time.Parse("2006-01-02", endRaw)
	if err != nil {
		return time.Time{}, time.Time{}, fmt.Errorf("invalid end-date: %w", err)
	}

	if !start.Before(end) {
		return time.Time{}, time.Time{}, fmt.Errorf("start-date must be before end-date")
	}

	return start, end, nil
}

// runDailySales sends the daily sales payload to the BI API.
func runDailySales(cfg config.Config, reportDateRaw string) {
	reportDate, err := parseReportDate(reportDateRaw)
	if err != nil {
		log.Fatalf("date error: %v", err)
	}

	conn, err := db.Open(cfg)
	if err != nil {
		log.Fatalf("db error: %v", err)
	}
	defer conn.Close()

	client := bi.Client{
		APIURL:   cfg.APIURL,
		APIToken: cfg.APIToken,
	}

	start := time.Now()
	payload, err := client.SendDailySales(context.Background(), conn, reportDate)
	if err != nil {
		log.Fatalf("push error: %v", err)
	}
	log.Printf("report=daily_sales date=%s total_orders=%d total_revenue=%.2f duration=%s", payload.Date, payload.Data.TotalOrders, payload.Data.TotalRevenue, time.Since(start))
}

// parseReportDate parses the daily sales report date.
func parseReportDate(raw string) (time.Time, error) {
	if raw == "" {
		return time.Now().AddDate(0, 0, -1).Truncate(24 * time.Hour), nil
	}

	parsed, err := time.Parse("2006-01-02", raw)
	if err != nil {
		return time.Time{}, fmt.Errorf("invalid date: %w", err)
	}

	return parsed, nil
}
