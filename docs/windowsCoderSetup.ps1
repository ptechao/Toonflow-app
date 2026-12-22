param(
  [string]$BaseDir = $(if (Test-Path "D:\") { "D:\aiCoder" } else { "C:\aiCoder" }),
  [int]$Port = 11435,
  [int]$GpuLayers = 8
)

$ErrorActionPreference = "Stop"

Write-Host "==> 準備在 $BaseDir 安裝無審查頂級編碼環境 (Qwen3-Coder-Next-abliterated)" -ForegroundColor Cyan
New-Item -ItemType Directory -Force -Path "$BaseDir\llama", "$BaseDir\models" | Out-Null

# 1. 檢查記憶體決定量化版本 (64GB 可用選 IQ4_XS 40.15GB；96GB+ 可用選 Q4_K_M 45.16GB)
$osMem = Get-CimInstance Win32_OperatingSystem
$visibleMemGB = [math]::Round($osMem.TotalVisibleMemorySize / 1MB, 1)
if ($visibleMemGB -ge 80) {
  $modelFile = "Huihui-Qwen3-Coder-Next-abliterated.Q4_K_M.gguf"
} else {
  $modelFile = "Huihui-Qwen3-Coder-Next-abliterated.IQ4_XS.gguf"
}
$modelUrl = "https://huggingface.co/mradermacher/Huihui-Qwen3-Coder-Next-abliterated-GGUF/resolve/main/$modelFile"
$modelPath = Join-Path "$BaseDir\models" $modelFile

Write-Host "==> 偵測到系統可用記憶體: ${visibleMemGB} GB，自動選用模型: $modelFile" -ForegroundColor Green

# 2. 下載最新 llama.cpp Windows Vulkan 版 (支援 AMD RX 570 等 Vulkan 顯卡與 CPU 混合加速)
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

# 3. 斷點續傳下載模型檔 (約 40.15 GB / 45.16 GB)
Write-Host "==> 開始下載模型（支援斷點續傳，中斷可重跑此腳本繼續）：$modelFile"
curl.exe -C - -L -o $modelPath $modelUrl

# 4. 產生一鍵啟動腳本 startCoder.bat
$batPath = Join-Path $BaseDir "startCoder.bat"
$batContent = @"
@echo off
chcp 65001 >nul
echo 正在啟動無審查頂級開發模型 (Port: $Port)...
echo 若啟動時顯卡報錯，請將此檔內的 -ngl $GpuLayers 改為 -ngl 0（純 CPU 模式）
"$BaseDir\llama\llama-server.exe" ^
  -m "$modelPath" ^
  --host 127.0.0.1 ^
  --port $Port ^
  --ctx-size 32768 ^
  --threads 6 ^
  -ngl $GpuLayers ^
  --jinja ^
  --alias qwen3-coder-next
pause
"@
Set-Content -Path $batPath -Value $batContent -Encoding UTF8

Write-Host ""
Write-Host "✅ 全部安裝完成！" -ForegroundColor Green
Write-Host "1. 雙擊執行啟動模型：$batPath"
Write-Host "2. 在 Roo Code / OpenCode 設定："
Write-Host "   - API Provider : OpenAI Compatible"
Write-Host "   - Base URL     : http://127.0.0.1:$Port/v1"
Write-Host "   - API Key      : local"
Write-Host "   - Model ID     : qwen3-coder-next"
Write-Host "   - Timeout      : 建議調高（純 CPU/混合模式讀檔需 1~3 分鐘）"
