// Package reports loads report SQL definitions.
package reports

import (
	"fmt"
	"os"
	"path/filepath"
	"time"
)

type Report struct {
	Key           string
	Name          string
	SQL           string
	UsesDateRange bool
}

// LoadAll reads report SQL from sql/answer and returns the CLI registry.
func LoadAll() (map[string]Report, error) {
	baseDir := os.Getenv("REPORT_SQL_DIR")
	if baseDir == "" {
		baseDir = filepath.FromSlash("sql/answer")
	}

	cohortSQL, err := loadSQL(baseDir, "q01_cohort_analysis.sql")
	if err != nil {
		return nil, err
	}
	productSQL, err := loadSQL(baseDir, "q02_product_performance.sql")
	if err != nil {
		return nil, err
	}
	rfmSQL, err := loadSQL(baseDir, "q03_rfm_segmentation.sql")
	if err != nil {
		return nil, err
	}

	return map[string]Report{
		"cohort-analysis": {
			Key:           "cohort-analysis",
			Name:          "Customer Cohort Analysis",
			UsesDateRange: true,
			SQL:           cohortSQL,
		},
		"product-performance": {
			Key:  "product-performance",
			Name: "Product Performance",
			SQL:  productSQL,
		},
		"rfm-segmentation": {
			Key:  "rfm-segmentation",
			Name: "Customer RFM Segmentation",
			SQL:  rfmSQL,
		},
	}, nil
}

func loadSQL(baseDir, filename string) (string, error) {
	path := filepath.Join(baseDir, filename)
	data, err := os.ReadFile(path)
	if err != nil {
		return "", fmt.Errorf("read sql %s: %w", path, err)
	}
	return string(data), nil
}

// DefaultDateRange returns the default report date window (2024).
func DefaultDateRange() (time.Time, time.Time) {
	start := time.Date(2024, 1, 1, 0, 0, 0, 0, time.UTC)
	end := time.Date(2025, 1, 1, 0, 0, 0, 0, time.UTC)
	return start, end
}
