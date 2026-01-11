// Package bi sends BI platform payloads with retry logic.
package bi

import (
	"bytes"
	"context"
	"database/sql"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net/http"
	"time"

	"archipelago/internal/reports"
)

type DailySalesData struct {
	TotalRevenue      float64 `json:"total_revenue"`
	TotalOrders       int64   `json:"total_orders"`
	AverageOrderValue float64 `json:"average_order_value"`
	TopCategory       string  `json:"top_category"`
}

// DailySalesPayload matches the BI API schema for daily sales.
type DailySalesPayload struct {
	ReportType  string         `json:"report_type"`
	Date        string         `json:"date"`
	Data        DailySalesData `json:"data"`
	GeneratedAt string         `json:"generated_at"`
}

type Client struct {
	HTTPClient *http.Client
	APIURL     string
	APIToken   string
}

// SendDailySales builds the daily payload and posts it to the BI API.
func (c Client) SendDailySales(ctx context.Context, db *sql.DB, reportDate time.Time) (DailySalesPayload, error) {
	payload, err := buildDailySalesPayload(ctx, db, reportDate)
	if err != nil {
		return DailySalesPayload{}, err
	}

	if c.APIURL == "" || c.APIToken == "" {
		return DailySalesPayload{}, errors.New("api url/token not configured")
	}

	body, err := json.Marshal(payload)
	if err != nil {
		return DailySalesPayload{}, fmt.Errorf("encode payload: %w", err)
	}

	client := c.HTTPClient
	if client == nil {
		client = &http.Client{Timeout: 15 * time.Second}
	}

	var lastErr error
	for attempt := 1; attempt <= 3; attempt++ {
		req, err := http.NewRequestWithContext(ctx, http.MethodPost, c.APIURL, bytes.NewReader(body))
		if err != nil {
			return DailySalesPayload{}, fmt.Errorf("build request: %w", err)
		}
		req.Header.Set("Authorization", "Bearer "+c.APIToken)
		req.Header.Set("Content-Type", "application/json")

		resp, err := client.Do(req)
		if err != nil {
			lastErr = err
		} else {
			io.Copy(io.Discard, resp.Body)
			resp.Body.Close()
			if resp.StatusCode >= 200 && resp.StatusCode < 300 {
				return payload, nil
			}
			lastErr = fmt.Errorf("api status %d", resp.StatusCode)
		}

		if attempt < 3 {
			time.Sleep(time.Duration(attempt) * time.Second)
		}
	}

	return DailySalesPayload{}, fmt.Errorf("send failed after retries: %w", lastErr)
}

func buildDailySalesPayload(ctx context.Context, db *sql.DB, reportDate time.Time) (DailySalesPayload, error) {
	row := db.QueryRowContext(ctx, reports.DailySalesSQL(), reportDate)

	var data DailySalesData
	if err := row.Scan(&data.TotalRevenue, &data.TotalOrders, &data.AverageOrderValue, &data.TopCategory); err != nil {
		return DailySalesPayload{}, fmt.Errorf("query daily sales: %w", err)
	}

	payload := DailySalesPayload{
		ReportType:  "daily_sales",
		Date:        reportDate.Format("2006-01-02"),
		Data:        data,
		GeneratedAt: time.Now().UTC().Format(time.RFC3339),
	}

	return payload, nil
}
