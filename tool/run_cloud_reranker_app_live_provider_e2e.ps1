$ErrorActionPreference = "Stop"

$requiredVariables = @(
  "YANJI_CLOUD_RERANKER_E2E_CONFIRM",
  "YANJI_CLOUD_RERANKER_E2E_BASE_URL",
  "YANJI_CLOUD_RERANKER_E2E_API_KEY",
  "YANJI_CLOUD_RERANKER_E2E_MODEL_ID",
  "YANJI_CLOUD_RERANKER_E2E_MODEL_FINGERPRINT",
  "YANJI_CLOUD_RERANKER_E2E_MAX_INPUT_TOKENS",
  "YANJI_CLOUD_RERANKER_E2E_MAX_CANDIDATES",
  "YANJI_CLOUD_RERANKER_E2E_MAX_CANDIDATE_TOKENS"
)

$missing = @(
  $requiredVariables | Where-Object {
    [string]::IsNullOrWhiteSpace([Environment]::GetEnvironmentVariable($_))
  }
)
if ($missing.Count -gt 0) {
  throw ("LIVE_RERANKER_APP_E2E_CONFIG_MISSING: " + ($missing -join ", "))
}

if ([Environment]::GetEnvironmentVariable("YANJI_CLOUD_RERANKER_E2E_CONFIRM") -ne "yes") {
  throw "LIVE_RERANKER_APP_E2E_EXPLICIT_OPT_IN_REQUIRED"
}

$baseUrl = [Environment]::GetEnvironmentVariable("YANJI_CLOUD_RERANKER_E2E_BASE_URL")
try {
  $uri = [Uri]$baseUrl
} catch {
  throw "LIVE_RERANKER_APP_E2E_BASE_URL_INVALID"
}
if ($uri.Scheme -ne "https" -or [string]::IsNullOrWhiteSpace($uri.Host) -or
    -not [string]::IsNullOrEmpty($uri.UserInfo) -or
    -not [string]::IsNullOrEmpty($uri.Query) -or
    -not [string]::IsNullOrEmpty($uri.Fragment)) {
  throw "LIVE_RERANKER_APP_E2E_BASE_URL_INVALID"
}

$maxInputTokens = 0
$maxCandidates = 0
$maxCandidateTokens = 0
if (-not [int]::TryParse(
    [Environment]::GetEnvironmentVariable("YANJI_CLOUD_RERANKER_E2E_MAX_INPUT_TOKENS"),
    [ref]$maxInputTokens) -or $maxInputTokens -le 0) {
  throw "LIVE_RERANKER_APP_E2E_MAX_INPUT_TOKENS_INVALID"
}
if (-not [int]::TryParse(
    [Environment]::GetEnvironmentVariable("YANJI_CLOUD_RERANKER_E2E_MAX_CANDIDATES"),
    [ref]$maxCandidates) -or $maxCandidates -lt 2) {
  throw "LIVE_RERANKER_APP_E2E_MAX_CANDIDATES_INVALID"
}
if (-not [int]::TryParse(
    [Environment]::GetEnvironmentVariable("YANJI_CLOUD_RERANKER_E2E_MAX_CANDIDATE_TOKENS"),
    [ref]$maxCandidateTokens) -or $maxCandidateTokens -le 0) {
  throw "LIVE_RERANKER_APP_E2E_MAX_CANDIDATE_TOKENS_INVALID"
}

if (-not (Get-Command flutter -ErrorAction SilentlyContinue)) {
  throw "FLUTTER_CLI_NOT_FOUND"
}

flutter test tool/provider_e2e/cloud_reranker_app_live_provider_e2e_test.dart --reporter expanded
if ($LASTEXITCODE -ne 0) {
  throw "LIVE_RERANKER_APP_E2E_FAILED"
}
