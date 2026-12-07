$ErrorActionPreference = "Stop"

$requiredVariables = @(
  "YANJI_CLOUD_TEXT_E2E_BASE_URL",
  "YANJI_CLOUD_TEXT_E2E_API_KEY",
  "YANJI_CLOUD_TEXT_E2E_MODEL_ID",
  "YANJI_CLOUD_TEXT_E2E_CONTEXT_WINDOW_TOKENS"
)

$missing = @(
  $requiredVariables | Where-Object {
    [string]::IsNullOrWhiteSpace([Environment]::GetEnvironmentVariable($_))
  }
)
if ($missing.Count -gt 0) {
  throw ("LIVE_TEXT_PROVIDER_E2E_CONFIG_MISSING: " + ($missing -join ", "))
}

$baseUrl = [Environment]::GetEnvironmentVariable("YANJI_CLOUD_TEXT_E2E_BASE_URL")
try {
  $uri = [Uri]$baseUrl
} catch {
  throw "LIVE_TEXT_PROVIDER_E2E_BASE_URL_INVALID"
}
if ($uri.Scheme -ne "https" -or [string]::IsNullOrWhiteSpace($uri.Host) -or
    -not [string]::IsNullOrEmpty($uri.UserInfo) -or
    -not [string]::IsNullOrEmpty($uri.Query) -or
    -not [string]::IsNullOrEmpty($uri.Fragment)) {
  throw "LIVE_TEXT_PROVIDER_E2E_BASE_URL_INVALID"
}

$contextWindow = 0
if (-not [int]::TryParse(
    [Environment]::GetEnvironmentVariable("YANJI_CLOUD_TEXT_E2E_CONTEXT_WINDOW_TOKENS"),
    [ref]$contextWindow) -or $contextWindow -le 1) {
  throw "LIVE_TEXT_PROVIDER_E2E_CONTEXT_WINDOW_INVALID"
}

if (-not (Get-Command flutter -ErrorAction SilentlyContinue)) {
  throw "FLUTTER_CLI_NOT_FOUND"
}

$env:YANJI_CLOUD_TEXT_E2E = "1"
flutter test tool/provider_e2e/cloud_text_provider_live_e2e_test.dart --reporter expanded
if ($LASTEXITCODE -ne 0) {
  throw "LIVE_TEXT_PROVIDER_E2E_FAILED"
}
