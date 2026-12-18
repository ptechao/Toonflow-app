#!/usr/bin/env bash
set -euo pipefail

# RunPod 官方模板 ComfyUI 0.46.0 - CUDA 13.2 - Template 4.1.1 (ID: ytcmzjtwrl)
# 適用規格：1x A100 PCIe 80GB VRAM · 180 GB Container Disk（用完即焚無 Volume 模式）
# 開機前請確認：Secure Cloud、Container Disk 180 GB、清空 Expose HTTP Ports (僅留 SSH)

apt-get update && apt-get install -y aria2 ffmpeg git curl unzip

COMFY_DIR="/workspace/ComfyUI"
[ -d "/ComfyUI" ] && [ ! -d "/workspace/ComfyUI" ] && COMFY_DIR="/ComfyUI"

echo "==> 1. 下載 NoobAI-XL v1.1 (無審查動漫生圖底模，約 6.62 GB)"
mkdir -p "$COMFY_DIR/models/checkpoints"
aria2c -x 8 -s 8 -d "$COMFY_DIR/models/checkpoints" -o NoobAI-XL-v1.1.safetensors \
  "https://huggingface.co/Laxhar/noobai-XL-1.1/resolve/main/NoobAI-XL-v1.1.safetensors"

echo "==> 2. 下載 Wan 2.1 I2V 14B 480P FP8 (無審查圖生影片模型與組件，約 23 GB)"
mkdir -p "$COMFY_DIR/models/diffusion_models" "$COMFY_DIR/models/text_encoders" "$COMFY_DIR/models/vae" "$COMFY_DIR/models/clip_vision"
aria2c -x 8 -s 8 -d "$COMFY_DIR/models/diffusion_models" -o wan2.1_i2v_480p_14B_fp8_scaled.safetensors \
  "https://huggingface.co/Comfy-Org/Wan-2.1/resolve/main/split_files/diffusion_models/wan2.1_i2v_480p_14B_fp8_scaled.safetensors"
aria2c -x 8 -s 8 -d "$COMFY_DIR/models/text_encoders" -o umt5_xxl_fp8_e4m3fn_scaled.safetensors \
  "https://huggingface.co/Comfy-Org/Wan-2.1/resolve/main/split_files/text_encoders/umt5_xxl_fp8_e4m3fn_scaled.safetensors"
aria2c -x 8 -s 8 -d "$COMFY_DIR/models/vae" -o wan_2.1_vae.safetensors \
  "https://huggingface.co/Comfy-Org/Wan-2.1/resolve/main/split_files/vae/wan_2.1_vae.safetensors"
aria2c -x 8 -s 8 -d "$COMFY_DIR/models/clip_vision" -o clip_vision_h.safetensors \
  "https://huggingface.co/Comfy-Org/Wan-2.1/resolve/main/split_files/clip_vision/clip_vision_h.safetensors"

echo "==> 3. 安裝 Ollama 並拉取無審查模型（劇本 + 80B-A3B 頂級系統開發模型）"
if ! command -v ollama &> /dev/null; then
  curl -fsSL https://ollama.com/install.sh | sh
fi
nohup ollama serve > /tmp/ollama.log 2>&1 &
sleep 3

# 漫劇劇本與中文分鏡模型
ollama pull huihui_ai/qwen2.5-abliterate:14b
# A100 80GB 專用：80B-A3B 頂級系統開發與 Agent 自動編碼模型 (Q4_K_M，約 45.16 GB)
ollama pull hf.co/mradermacher/Huihui-Qwen3-Coder-Next-abliterated-GGUF:Q4_K_M

echo "==> 4. 安裝 Bun 1.4.3 與 Toonflow"
if ! command -v bun &> /dev/null; then
  curl -fsSL https://bun.com/install | bash -s "bun-v1.4.3"
fi
export PATH="$HOME/.bun/bin:$PATH"

cd /workspace
if [ ! -d "Toonflow-app" ]; then
  git clone https://github.com/ptechao/Toonflow-app.git
fi
cd /workspace/Toonflow-app
bun install --frozen-lockfile
bun run build:server
mkdir -p data/workspaces/myProject

echo "==> 5. 啟動 Toonflow Server (Port 3303)"
nohup env NODE_ENV=production TOONFLOW_SERVER_PORT=3303 "$HOME/.bun/bin/bun" run start:server > /tmp/toonflow.log 2>&1 &

echo "✅ A100 80GB 無審查漫劇 + 頂級編碼環境部署完成！"
echo "   請在本機執行 SSH 隧道並記得關機前將成品備份回本機 D 槽。"
