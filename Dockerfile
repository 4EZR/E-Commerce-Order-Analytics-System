FROM golang:1.22-alpine AS builder

WORKDIR /app

COPY go.mod go.sum* ./
RUN go mod download

COPY . .
RUN go build -o /out/reportcli ./cmd/reportcli

FROM python:3.11-alpine

WORKDIR /app

COPY --from=builder /out/reportcli /usr/local/bin/reportcli
COPY scripts/python ./scripts/python
COPY sql ./sql
COPY queries.sql ./queries.sql
COPY config.example.json ./config.example.json

RUN pip install --no-cache-dir -r scripts/python/requirements.txt
RUN mkdir -p /app/reports /app/data/generated

ENV REPORT_OUT_DIR=/app/reports

ENTRYPOINT ["reportcli"]
