#!/usr/bin/env bash
set -euo pipefail

# RunPod 官方模板 ComfyUI 0.46.0 - CUDA 13.2 - Template 4.1.1 (ID: ytcmzjtwrl)
# 用法：
#   bash runpodSetup.sh comic  -> 漫劇專用機 (RTX 4090 24GB)：NoobAI-XL + Wan 2.1 + qwen2.5-abliterate:14b + Toonflow
#   bash runpodSetup.sh coder  -> 開發專用機 (A100 80GB / L40S 48GB)：僅裝 Ollama + Qwen3-Coder-Next-abliterated
#   bash runpodSetup.sh all    -> 全裝模式 (預設)

MODE="${1:-all}"

install_base_tools() {
  apt-get update && apt-get install -y aria2 ffmpeg git curl unzip
}

install_comic_models() {
  local COMFY_DIR="/workspace/ComfyUI"
  [ -d "/ComfyUI" ] && [ ! -d "/workspace/ComfyUI" ] && COMFY_DIR="/ComfyUI"

  echo "==> [漫劇] 下載 NoobAI-XL v1.1 (無審查動漫生圖底模，約 6.62 GB)"
  mkdir -p "$COMFY_DIR/models/checkpoints"
  aria2c -x 8 -s 8 -d "$COMFY_DIR/models/checkpoints" -o NoobAI-XL-v1.1.safetensors \
    "https://huggingface.co/Laxhar/noobai-XL-1.1/resolve/main/NoobAI-XL-v1.1.safetensors"

  echo "==> [漫劇] 下載 Wan 2.1 I2V 14B 480P FP8 (無審查圖生影片模型與組件，約 23 GB)"
  mkdir -p "$COMFY_DIR/models/diffusion_models" "$COMFY_DIR/models/text_encoders" "$COMFY_DIR/models/vae" "$COMFY_DIR/models/clip_vision"
  aria2c -x 8 -s 8 -d "$COMFY_DIR/models/diffusion_models" -o wan2.1_i2v_480p_14B_fp8_scaled.safetensors \
    "https://huggingface.co/Comfy-Org/Wan-2.1/resolve/main/split_files/diffusion_models/wan2.1_i2v_480p_14B_fp8_scaled.safetensors"
  aria2c -x 8 -s 8 -d "$COMFY_DIR/models/text_encoders" -o umt5_xxl_fp8_e4m3fn_scaled.safetensors \
    "https://huggingface.co/Comfy-Org/Wan-2.1/resolve/main/split_files/text_encoders/umt5_xxl_fp8_e4m3fn_scaled.safetensors"
  aria2c -x 8 -s 8 -d "$COMFY_DIR/models/vae" -o wan_2.1_vae.safetensors \
    "https://huggingface.co/Comfy-Org/Wan-2.1/resolve/main/split_files/vae/wan_2.1_vae.safetensors"
  aria2c -x 8 -s 8 -d "$COMFY_DIR/models/clip_vision" -o clip_vision_h.safetensors \
    "https://huggingface.co/Comfy-Org/Wan-2.1/resolve/main/split_files/clip_vision/clip_vision_h.safetensors"
}

ensure_ollama() {
  if ! command -v ollama &> /dev/null; then
    curl -fsSL https://ollama.com/install.sh | sh
  fi
  if ! pgrep -x "ollama" > /dev/null; then
    nohup ollama serve > /tmp/ollama.log 2>&1 &
    sleep 3
  fi
}

install_toonflow() {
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

  nohup env NODE_ENV=production TOONFLOW_SERVER_PORT=3303 "$HOME/.bun/bin/bun" run start:server > /tmp/toonflow.log 2>&1 &
}

install_coder_model() {
  local VRAM_MB
  VRAM_MB=$(nvidia-smi --query-gpu=memory.total --format=csv,noheader,nounits | head -n 1 | tr -d ' ')
  echo "==> [開發] 偵測到顯卡 VRAM: ${VRAM_MB} MB"

  if [ "$VRAM_MB" -ge 70000 ]; then
    echo "==> 拉取 Qwen3-Coder-Next-abliterated (Q4_K_M, 約 45.16 GB)"
    ollama pull hf.co/mradermacher/Huihui-Qwen3-Coder-Next-abliterated-GGUF:Q4_K_M
  elif [ "$VRAM_MB" -ge 42000 ]; then
    echo "==> 拉取 Qwen3-Coder-Next-abliterated (IQ4_XS, 約 40.15 GB)"
    ollama pull hf.co/mradermacher/Huihui-Qwen3-Coder-Next-abliterated-GGUF:IQ4_XS
  else
    echo "==> 拉取 Qwen3-Coder-30B-A3B-abliterated (約 17.28 GB)"
    ollama pull huihui_ai/qwen3-coder-abliterated
  fi
}

case "$MODE" in
  comic)
    install_base_tools
    install_comic_models
    ensure_ollama
    ollama pull huihui_ai/qwen2.5-abliterate:14b
    install_toonflow
    echo "✅ [漫劇專用機] 部署完成！SSH 隧道請轉發 3303 / 8188 / 11434。"
    ;;
  coder)
    install_base_tools
    ensure_ollama
    install_coder_model
    echo "✅ [頂級開發機] 部署完成！若同時開漫劇機，SSH 隧道建議轉發為 -L 11435:127.0.0.1:11434。"
    ;;
  all)
    install_base_tools
    install_comic_models
    ensure_ollama
    ollama pull huihui_ai/qwen2.5-abliterate:14b
    install_coder_model
    install_toonflow
    echo "✅ [全功能單機] 部署完成！"
    ;;
  *)
    echo "未知模式: $MODE（請使用 comic、coder 或 all）"
    exit 1
    ;;
esac
