// Package export handles report serialization to JSON.
package export

import (
	"database/sql"
	"encoding/json"
	"fmt"
	"os"
	"path/filepath"
	"time"
)

type Result struct {
	Report      string        `json:"report"`
	GeneratedAt time.Time     `json:"generated_at"`
	RowCount    int           `json:"row_count"`
	Data        []interface{} `json:"data"`
}

// RowsToJSON serializes SQL rows into a JSON report file.
func RowsToJSON(reportKey, outputDir string, rows *sql.Rows) (string, int, error) {
	cols, err := rows.Columns()
	if err != nil {
		return "", 0, fmt.Errorf("get columns: %w", err)
	}

	data := make([]interface{}, 0)
	for rows.Next() {
		values := make([]interface{}, len(cols))
		valuePtrs := make([]interface{}, len(cols))
		for i := range values {
			valuePtrs[i] = &values[i]
		}
		if err := rows.Scan(valuePtrs...); err != nil {
			return "", 0, fmt.Errorf("scan row: %w", err)
		}

		row := make(map[string]interface{}, len(cols))
		for i, col := range cols {
			val := values[i]
			if b, ok := val.([]byte); ok {
				row[col] = string(b)
			} else {
				row[col] = val
			}
		}
		data = append(data, row)
	}

	if err := rows.Err(); err != nil {
		return "", 0, fmt.Errorf("rows error: %w", err)
	}

	result := Result{
		Report:      reportKey,
		GeneratedAt: time.Now().UTC(),
		RowCount:    len(data),
		Data:        data,
	}

	if err := os.MkdirAll(outputDir, 0o755); err != nil {
		return "", 0, fmt.Errorf("create output dir: %w", err)
	}

	filename := fmt.Sprintf("%s_%s.json", reportKey, time.Now().UTC().Format("20060102_150405"))
	path := filepath.Join(outputDir, filename)

	file, err := os.Create(path)
	if err != nil {
		return "", 0, fmt.Errorf("create output file: %w", err)
	}
	defer file.Close()

	enc := json.NewEncoder(file)
	enc.SetIndent("", "  ")
	if err := enc.Encode(result); err != nil {
		return "", 0, fmt.Errorf("encode json: %w", err)
	}

	return path, len(data), nil
}
