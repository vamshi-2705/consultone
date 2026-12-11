$ErrorActionPreference = "Stop"

$webDir = Join-Path $PSScriptRoot "..\build\web"
$flutterIndex = Join-Path $webDir "index.html"
$appHtml = Join-Path $webDir "app.html"
$landingHtml = Join-Path $webDir "landing.html"

if (-not (Test-Path $flutterIndex)) {
  throw "Flutter build/web/index.html not found. Run flutter build web first."
}
if (-not (Test-Path $landingHtml)) {
  throw "landing.html not found in build/web."
}

Copy-Item -Path $flutterIndex -Destination $appHtml -Force
Copy-Item -Path $landingHtml -Destination $flutterIndex -Force
Write-Host "Prepared hosting bundle: / -> landing (index.html), /app -> Flutter Web (app.html)"
