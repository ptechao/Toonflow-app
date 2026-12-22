param(
  [string]$BaseDir = $(if (Test-Path "D:\") { "D:\aiCoder" } else { "C:\aiCoder" }),
  [int]$Port = 11435,
  [int]$GpuLayers = 8,
  [ValidateSet("both", "iq4", "q4")]
  [string]$ModelChoice = "both"
)

$ErrorActionPreference = "Stop"

Write-Host "==> 準備在 $BaseDir 安裝無審查頂級編碼環境 (Qwen3-Coder-Next-abliterated)" -ForegroundColor Cyan
New-Item -ItemType Directory -Force -Path "$BaseDir\llama", "$BaseDir\models" | Out-Null

# 1. 下載最新 llama.cpp Windows Vulkan 版 (支援 AMD RX 570 等 Vulkan 顯卡與 CPU 混合加速)
$llamaExe = Join-Path "$BaseDir\llama" "llama-server.exe"
if (-not (Test-Path $llamaExe)) {
  Write-Host "==> 正在查詢並下載最新 llama.cpp Windows Vulkan 版..."
  $release = (Invoke-RestMethod "https://api.github.com/repos/ggml-org/llama.cpp/releases?per_page=1")[0]
  $asset = $release.assets | Where-Object { $_.name -like "llama-*-bin-win-vulkan-x64.zip" } | Select-Object -First 1
  if (-not $asset) { throw "找不到 Windows Vulkan 版本壓縮檔" }

  $zipPath = Join-Path $BaseDir $asset.name
  curl.exe -C - -L -o $zipPath $asset.browser_download_url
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

  Write-Host "==> 正在下載 ($Desc)：$ModelFile" -ForegroundColor Green
  curl.exe -C - -L -o $modelPath $modelUrl

  $batContent = @"
@echo off
chcp 65001 >nul
echo 正在啟動 $Desc (Port: $Port, Ctx: $CtxSize)...
echo 若啟動時顯卡報錯，請將此檔內的 -ngl $GpuLayers 改為 -ngl 0（純 CPU 模式）
"$BaseDir\llama\llama-server.exe" ^
  -m "$modelPath" ^
  --host 127.0.0.1 ^
  --port $Port ^
  --ctx-size $CtxSize ^
  --threads 6 ^
  -ngl $GpuLayers ^
  --jinja ^
  --alias qwen3-coder-next
pause
"@
  Set-Content -Path $batPath -Value $batContent -Encoding UTF8
}

if ($ModelChoice -eq "both" -or $ModelChoice -eq "iq4") {
  Install-ModelVariant -ModelFile "Huihui-Qwen3-Coder-Next-abliterated.IQ4_XS.gguf" -BatName "startCoder_IQ4_XS.bat" -CtxSize 32768 -Desc "IQ4_XS 日常穩跑版 (40.15 GB)"
}
if ($ModelChoice -eq "both" -or $ModelChoice -eq "q4") {
  Install-ModelVariant -ModelFile "Huihui-Qwen3-Coder-Next-abliterated.Q4_K_M.gguf" -BatName "startCoder_Q4_K_M.bat" -CtxSize 16384 -Desc "Q4_K_M 高精度版 (45.16 GB)"
}

Write-Host ""
Write-Host "✅ 全部安裝完成！兩支啟動檔共用同一個 Port ($Port) 與 Model ID (qwen3-coder-next)，切換免改設定：" -ForegroundColor Green
if (Test-Path "$BaseDir\startCoder_IQ4_XS.bat") { Write-Host "  - 日常穩跑版：$BaseDir\startCoder_IQ4_XS.bat" }
if (Test-Path "$BaseDir\startCoder_Q4_K_M.bat") { Write-Host "  - 高精度版  ：$BaseDir\startCoder_Q4_K_M.bat" }
Write-Host "Roo Code / OpenCode 填法：OpenAI Compatible | http://127.0.0.1:$Port/v1 | qwen3-coder-next"
