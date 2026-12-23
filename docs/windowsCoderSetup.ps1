param(
  [string]$BaseDir = $(if (Test-Path "D:\") { "D:\aiCoder" } else { "C:\aiCoder" }),
  [int]$Port = 11435,
  [int]$GpuLayers = 8,
  [ValidateSet("both", "iq4", "q4")]
  [string]$ModelChoice = "both"
)

$ErrorActionPreference = "Stop"

Write-Host "==> Setting up uncensored coding environment in $BaseDir (Qwen3-Coder-Next-abliterated)" -ForegroundColor Cyan
New-Item -ItemType Directory -Force -Path "$BaseDir\llama", "$BaseDir\models" | Out-Null

function Invoke-ResumableDownload {
  param(
    [string]$Url,
    [string]$OutFile,
    [string]$Label
  )
  $attempt = 0
  while ($true) {
    $attempt++
    Write-Host "==> Downloading $Label (attempt #$attempt)..." -ForegroundColor Green
    & curl.exe -C - -L --connect-timeout 30 --speed-limit 10240 --speed-time 30 -o $OutFile $Url
    if ($LASTEXITCODE -eq 0) {
      Write-Host "==> Finished downloading $Label." -ForegroundColor Cyan
      break
    }
    Write-Warning "Download interrupted (curl exit code: $LASTEXITCODE). Retrying from breakpoint in 5s..."
    Start-Sleep -Seconds 5
  }
}

# 1. Download latest llama.cpp Windows Vulkan release (supports AMD RX 570 Vulkan + CPU hybrid)
$llamaExe = Join-Path "$BaseDir\llama" "llama-server.exe"
if (-not (Test-Path $llamaExe)) {
  Write-Host "==> Fetching latest llama.cpp Windows Vulkan release..."
  $release = (Invoke-RestMethod "https://api.github.com/repos/ggml-org/llama.cpp/releases?per_page=1")[0]
  $asset = $release.assets | Where-Object { $_.name -like "llama-*-bin-win-vulkan-x64.zip" } | Select-Object -First 1
  if (-not $asset) { throw "Cannot find Windows Vulkan release archive." }

  $zipPath = Join-Path $BaseDir $asset.name
  Invoke-ResumableDownload -Url $asset.browser_download_url -OutFile $zipPath -Label $asset.name
  Expand-Archive -Path $zipPath -DestinationPath "$BaseDir\llama" -Force
  Remove-Item $zipPath -Force

  if (-not (Test-Path $llamaExe)) {
    $found = Get-ChildItem "$BaseDir\llama" -Recurse -Filter "llama-server.exe" | Select-Object -First 1
    if ($found) {
      Copy-Item "$($found.DirectoryName)\*" "$BaseDir\llama\" -Force
    }
  }
}

function Install-ModelVariant {
  param(
    [string]$ModelFile,
    [string]$BatName,
    [int]$CtxSize,
    [string]$Desc
  )
  $modelUrl = "https://huggingface.co/mradermacher/Huihui-Qwen3-Coder-Next-abliterated-GGUF/resolve/main/$ModelFile"
  $modelPath = Join-Path "$BaseDir\models" $ModelFile
  $batPath = Join-Path $BaseDir $BatName

  $batLines = @(
    "@echo off",
    "echo Starting $Desc (Port: $Port, Ctx: $CtxSize)...",
    "echo If GPU fails on startup, change -ngl $GpuLayers to -ngl 0 for CPU-only mode.",
    "`"$BaseDir\llama\llama-server.exe`" ^",
    "  -m `"$modelPath`" ^",
    "  --host 127.0.0.1 ^",
    "  --port $Port ^",
    "  --ctx-size $CtxSize ^",
    "  --threads 6 ^",
    "  -ngl $GpuLayers ^",
    "  --jinja ^",
    "  --alias qwen3-coder-next",
    "pause"
  )
  Set-Content -Path $batPath -Value $batLines -Encoding ASCII

  Invoke-ResumableDownload -Url $modelUrl -OutFile $modelPath -Label "$Desc ($ModelFile)"
}

if ($ModelChoice -eq "both" -or $ModelChoice -eq "iq4") {
  Install-ModelVariant -ModelFile "Huihui-Qwen3-Coder-Next-abliterated.IQ4_XS.gguf" -BatName "startCoder_IQ4_XS.bat" -CtxSize 32768 -Desc "IQ4_XS Stable (40.15 GB)"
}
if ($ModelChoice -eq "both" -or $ModelChoice -eq "q4") {
  Install-ModelVariant -ModelFile "Huihui-Qwen3-Coder-Next-abliterated.Q4_K_M.gguf" -BatName "startCoder_Q4_K_M.bat" -CtxSize 16384 -Desc "Q4_K_M High Precision (45.16 GB)"
}

Write-Host ""
Write-Host "Setup complete! Both launchers share Port $Port and Model ID 'qwen3-coder-next':" -ForegroundColor Green
if (Test-Path "$BaseDir\startCoder_IQ4_XS.bat") { Write-Host "  - Stable        : $BaseDir\startCoder_IQ4_XS.bat" }
if (Test-Path "$BaseDir\startCoder_Q4_K_M.bat") { Write-Host "  - High Precision: $BaseDir\startCoder_Q4_K_M.bat" }
Write-Host "Roo Code / OpenCode: OpenAI Compatible | http://127.0.0.1:$Port/v1 | qwen3-coder-next"
