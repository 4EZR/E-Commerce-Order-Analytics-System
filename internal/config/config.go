// Package config loads configuration from environment variables and JSON files.
package config

import (
	"encoding/json"
	"fmt"
	"os"
	"strconv"
)

type Config struct {
	Host     string `json:"host"`
	Port     int    `json:"port"`
	User     string `json:"user"`
	Password string `json:"password"`
	Database string `json:"database"`
	SSLMode  string `json:"sslmode"`
	Output   string `json:"output"`
	APIURL   string `json:"api_url"`
	APIToken string `json:"api_token"`
}

// Load reads config from env and optionally overlays values from a JSON file.
func Load(path string) (Config, error) {
	cfg := fromEnv()
	if path == "" {
		return cfg, nil
	}

	data, err := os.ReadFile(path)
	if err != nil {
		return Config{}, fmt.Errorf("read config: %w", err)
	}

	var fileCfg Config
	if err := json.Unmarshal(data, &fileCfg); err != nil {
		return Config{}, fmt.Errorf("parse config: %w", err)
	}

	if fileCfg.Host != "" {
		cfg.Host = fileCfg.Host
	}
	if fileCfg.Port != 0 {
		cfg.Port = fileCfg.Port
	}
	if fileCfg.User != "" {
		cfg.User = fileCfg.User
	}
	if fileCfg.Password != "" {
		cfg.Password = fileCfg.Password
	}
	if fileCfg.Database != "" {
		cfg.Database = fileCfg.Database
	}
	if fileCfg.SSLMode != "" {
		cfg.SSLMode = fileCfg.SSLMode
	}
	if fileCfg.Output != "" {
		cfg.Output = fileCfg.Output
	}
	if fileCfg.APIURL != "" {
		cfg.APIURL = fileCfg.APIURL
	}
	if fileCfg.APIToken != "" {
		cfg.APIToken = fileCfg.APIToken
	}

	return cfg, nil
}

// fromEnv builds a Config using environment variables.
func fromEnv() Config {
	port := 5432
	if raw := os.Getenv("PGPORT"); raw != "" {
		if parsed, err := strconv.Atoi(raw); err == nil {
			port = parsed
		}
	}

	sslmode := os.Getenv("PGSSLMODE")
	if sslmode == "" {
		sslmode = "disable"
	}

	output := os.Getenv("REPORT_OUT_DIR")
	if output == "" {
		output = "./reports"
	}

	return Config{
		Host:     os.Getenv("PGHOST"),
		Port:     port,
		User:     os.Getenv("PGUSER"),
		Password: os.Getenv("PGPASSWORD"),
		Database: os.Getenv("PGDATABASE"),
		SSLMode:  sslmode,
		Output:   output,
		APIURL:   os.Getenv("BI_API_URL"),
		APIToken: os.Getenv("BI_API_TOKEN"),
	}
}
