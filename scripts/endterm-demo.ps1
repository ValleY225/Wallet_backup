# Endterm live-demo helper (A1-A5). Requires Docker Desktop running and .env filled in.
$ErrorActionPreference = "Stop"
Set-Location (Split-Path $PSScriptRoot)
if (-not (Test-Path .env)) { throw "Copy .env.example to .env first." }

Get-Content .env | ForEach-Object {
  if ($_ -match '^\s*#' -or $_ -notmatch '=') { return }
  $n, $v = $_.Split('=', 2)
  Set-Item -Path "Env:$($n.Trim())" -Value $v.Trim()
}

Write-Host "A1. Starting MinIO..."
docker compose up -d minio
Start-Sleep 4
aws s3api create-bucket --bucket $env:S3_BUCKET --endpoint-url http://localhost:9000 2>$null
aws s3api put-bucket-versioning --bucket $env:S3_BUCKET --endpoint-url http://localhost:9000 --versioning-configuration Status=Enabled

Write-Host "A2. Starting yb1, api, backup-worker-1..."
docker compose up -d yb1
$ready = $false
for ($i = 0; $i -lt 90; $i++) {
  docker compose exec yb1 postgres/bin/pg_isready -U yugabyte -h yb1 | Out-Null
  if ($LASTEXITCODE -eq 0) { $ready = $true; break }
  Start-Sleep 2
}
if (-not $ready) { throw "yb1 did not become ready" }
docker compose up --build -d api backup-worker-1
Start-Sleep 8
curl.exe -s http://localhost:8000/health
Write-Host ""
Write-Host "Health check done. Follow GUIDE.md for A3-A5 (upload, loss, restore, pytest)."
