# Toonflow 私人隱密漫劇製作：完整配置指南與無審查模型方案

本文件整理 Toonflow 在「**全本地推論、資料不出機、無內容審查**」架構下的系統需求、平台選型、RunPod 官方 ComfyUI 模板（`ytcmzjtwrl`）與通用 Ubuntu GPU VPS 的部署腳本、無審查模型配置與效果評估，方便在不同機器拉取專案後直接照步驟執行。

---

## 一、無審查全模型配置與效果評估（成人 / 開放 / 暗黑題材適用）

本方案採用 **「Qwen 2.5 Abliterated（無審查劇本推理）＋ NoobAI-XL v1.1（無過濾動漫生圖）＋ Wan 2.1 I2V 14B FP8（無審查圖生影片）」** 的純開源組合：

| 環節 | 採用模型 | 實際效果與無審查特性 | 進階建議 |
| :--- | :--- | :--- | :--- |
| **劇本 / 推理** | `huihui_ai/qwen2.5-abliterate:14b`（Ollama） | 透過 Abliteration 移除官方拒絕向量，保留完整中文寫作、小說改編與分鏡拆解能力，對暗黑、成人、戰鬥等題材**不會拒答或說教**。 | 若需要長篇多集設定記憶，可改用 `huihui_ai/qwen2.5-1m-abliterated`。 |
| **角色 / 場景圖** | `NoobAI-XL-v1.1.safetensors`（SDXL） | 基於 Illustrious-XL 並使用全量 Danbooru / e621 標籤訓練，**沒有安全鎖（Safety Checker）**，對複雜動作、暗黑氛圍與成人向表現力極強。 | 若需要寫實/真人厚塗風格，可另放寫實系 SDXL 底模（如 Pony Realism / Juggernaut XL）至 `ComfyUI/models/checkpoints/`。 |
| **動態漫影片** | `wan2.1_i2v_480p_14B_fp8_scaled.safetensors` | Comfy-Org 官方優化版開源權重，**無任何雲端內容審查器**，餵入任何關鍵幀圖片皆可直接生成動態影片。 | 原生 `480p` 畫質偏柔和，建議在 ComfyUI 串接 **2x 超解析度放大**；對白配音需另搭本地 TTS（如 CosyVoice / GPT-SoVITS）與 FFmpeg 合成。 |

### 模型檔案與本機備份清單（總計約 `37.95 GB`）

若需在本機（例如 `D:\aiModelsBackup\`）預先保存或日後離線部署，對應檔案、實際大小與目標路徑如下：

| 類別 | 檔案名稱 | 大小 | 來源倉庫（Hugging Face） | ComfyUI / LLM 目標路徑 |
| :--- | :--- | :--- | :--- | :--- |
| **LLM 頂級系統編碼 (A100 80GB)** | `Huihui-Qwen3-Coder-Next-abliterated.Q4_K_M.gguf` | `45.16 GB` | `mradermacher/Huihui-Qwen3-Coder-Next-abliterated-GGUF` | Ollama (`hf.co/mradermacher/Huihui-Qwen3-Coder-Next-abliterated-GGUF:Q4_K_M`) |
| **LLM 編碼備選 (24GB 4090)** | `Huihui-Qwen3-Coder-30B-A3B-Instruct-abliterated.Q4_K_M.gguf` | `17.28 GB` | `mradermacher/Huihui-Qwen3-Coder-30B-A3B-Instruct-abliterated-GGUF` | Ollama (`huihui_ai/qwen3-coder-abliterated`) |
| **LLM 劇本推理** | `Qwen2.5-14B-Instruct-abliterated-v2.Q4_K_M.gguf` | `8.37 GB` | `mradermacher/Qwen2.5-14B-Instruct-abliterated-v2-GGUF` | Ollama (`huihui_ai/qwen2.5-abliterate:14b`) |
| **動漫生圖底模** | `NoobAI-XL-v1.1.safetensors` | `6.62 GB` | `Laxhar/noobai-XL-1.1` | `ComfyUI/models/checkpoints/` |
| **圖生影片主模型** | `wan2.1_i2v_480p_14B_fp8_scaled.safetensors` | `15.27 GB` | `Comfy-Org/Wan-2.1` | `ComfyUI/models/diffusion_models/` |
| **影片文字編碼器** | `umt5_xxl_fp8_e4m3fn_scaled.safetensors` | `6.27 GB` | `Comfy-Org/Wan-2.1` | `ComfyUI/models/text_encoders/` |
| **影片視覺編碼器** | `clip_vision_h.safetensors` | `1.18 GB` | `Comfy-Org/Wan-2.1` | `ComfyUI/models/clip_vision/` |
| **影片 VAE** | `wan_2.1_vae.safetensors` | `0.24 GB` | `Comfy-Org/Wan-2.1` | `ComfyUI/models/vae/` |

---

## 二、硬體與平台選型建議

### 1. 本機入門 Windows 電腦的定位
若本機為雙核入門 CPU + 8GB RAM + 內建顯卡（無 NVIDIA CUDA）：
- **可以**安裝並啟動 Toonflow 主程式本身（作為控制端與素材保險箱，將成品保存於本機大容量磁碟）。
- **無法**在該機器本地載入生圖 / 生影片模型（會直接記憶體溢位 OOM 閃退）。

### 2. 推薦的 GPU 雲端 / 本地架構

| 方案 | 推薦平台 / 規格 | 隱私度 | 說明 |
| :--- | :--- | :--- | :--- |
| **AI 容器雲（快速開機首選）** | **RunPod（務必選 `Secure Cloud`）**＋ 官方模板 `ytcmzjtwrl`（RTX 4090 24GB + Network Volume） | **中高** | 正規合規機房、按時計費、免配額審核；模板已預裝 ComfyUI 0.46.0 與 CUDA 13.2。注意容器內無 `systemd`，背景服務改用 `nohup` 或 `tmux`。 |
| **正規 GPU VM** | **Vultr Cloud GPU**、**Lambda Cloud**、**DigitalOcean GPU**（24GB+ VRAM、Ubuntu 22.04/24.04） | **高** | 正規機房隔離、有獨立防火牆，可使用完整 `systemd` 與 SSH 隧道。 |
| **自組本地主機** | 自購 **RTX 3090 / 4090（24GB VRAM）** | **最高** | 零月租、100% 物理隔離可控。 |
| **不推薦** | **Google Colab**、**Vast.ai 一般個人節點** | **低** | Colab 有帳號/內容審查且會斷線清空；Vast.ai 非認證節點為個人機主出租，有磁碟偷窺風險。 |

---

## 三、方案 A：RunPod（官方模板 `ytcmzjtwrl`）快速部署

### 1. 開 Pod 前的必做設定（雙機分流 / 用完即焚配置）
1. **Template**：兩台皆可選 **`ComfyUI 0.46.0 - CUDA 13.2 - Template 4.1.1`（ID: `ytcmzjtwrl`）**（開發機若只跑 Ollama 也可用 RunPod 官方 PyTorch / Ubuntu 模板）。
2. **Cloud Type**：務必選 **Secure Cloud**。
3. **顯卡與磁碟分配（用完即焚無 Volume 模式）**：
   - **漫劇專用機（日常主力）**：選 **RTX 4090（24GB）** + **Container Disk `100 GB`**（只裝生圖/生影片/劇本模型，時租省一半以上）。
   - **系統開發專用機（按需開啟）**：選 **A100 80GB**（或 **L40S 48GB**）+ **Container Disk `100 GB`**（只裝 80B-A3B 編碼模型，不浪費空間裝漫劇模型）。
4. **Edit Template → Expose HTTP Ports（隱私關鍵）**：**清空裡面的 `8188`**，只保留 SSH TCP 連線，避免產生無密碼保護的公開 Proxy 網址。

### 2. SSH 連入 Pod 後一鍵安裝（依機器用途選一行）

```bash
curl -fsSL https://raw.githubusercontent.com/ptechao/Toonflow-app/master/docs/runpodSetup.sh -o runpodSetup.sh

# 【漫劇專用機 (RTX 4090)】只裝 NoobAI-XL + Wan 2.1 + qwen2.5-abliterate:14b + Toonflow
bash runpodSetup.sh comic

# 【頂級開發機 (A100 80GB / L40S)】僅裝 Ollama，並依顯卡自動挑選 Qwen3-Coder-Next Q4_K_M / IQ4_XS
bash runpodSetup.sh coder
```

> **雙機同時連線（防 Port 衝突）**：
> - 漫劇機隧道：`ssh -N -L 3303:127.0.0.1:3303 -L 8188:127.0.0.1:8188 -L 11434:127.0.0.1:11434 root@<漫劇機_IP> -p <PORT>`
> - 開發機隧道：`ssh -N -L 11435:127.0.0.1:11434 root@<開發機_IP> -p <PORT>`（本機編碼工具填 `http://127.0.0.1:11435/v1`，兩台同時開機也不衝突）

> **成品回收提醒**：因為採用無 Volume 用完即焚模式，**每次 Terminate Pod 前務必透過 `scp` 或瀏覽器將產出的圖片/影片與 `Toonflow-app/data/` 存回本機 `D:` 槽**。

### 2. SSH 連入 Pod 後的安裝指令（ComfyUI 已預裝）

```bash
#!/usr/bin/env bash
set -euo pipefail

apt-get update && apt-get install -y aria2 ffmpeg git curl unzip

# 確認模板內 ComfyUI 路徑（常見為 /workspace/ComfyUI 或 /ComfyUI）
COMFY_DIR="/workspace/ComfyUI"
[ -d "/ComfyUI" ] && [ ! -d "/workspace/ComfyUI" ] && COMFY_DIR="/ComfyUI"

# 1. 下載 NoobAI-XL v1.1 無審查動漫底模
mkdir -p "$COMFY_DIR/models/checkpoints"
aria2c -x 8 -s 8 -d "$COMFY_DIR/models/checkpoints" -o NoobAI-XL-v1.1.safetensors \
  "https://huggingface.co/Laxhar/noobai-XL-1.1/resolve/main/NoobAI-XL-v1.1.safetensors"

# 2. 下載 Wan 2.1 I2V 14B FP8 (Comfy-Org 官方優化版) 與配套組件
mkdir -p "$COMFY_DIR/models/diffusion_models" "$COMFY_DIR/models/text_encoders" "$COMFY_DIR/models/vae" "$COMFY_DIR/models/clip_vision"
aria2c -x 8 -s 8 -d "$COMFY_DIR/models/diffusion_models" -o wan2.1_i2v_480p_14B_fp8_scaled.safetensors \
  "https://huggingface.co/Comfy-Org/Wan-2.1/resolve/main/split_files/diffusion_models/wan2.1_i2v_480p_14B_fp8_scaled.safetensors"
aria2c -x 8 -s 8 -d "$COMFY_DIR/models/text_encoders" -o umt5_xxl_fp8_e4m3fn_scaled.safetensors \
  "https://huggingface.co/Comfy-Org/Wan-2.1/resolve/main/split_files/text_encoders/umt5_xxl_fp8_e4m3fn_scaled.safetensors"
aria2c -x 8 -s 8 -d "$COMFY_DIR/models/vae" -o wan_2.1_vae.safetensors \
  "https://huggingface.co/Comfy-Org/Wan-2.1/resolve/main/split_files/vae/wan_2.1_vae.safetensors"
aria2c -x 8 -s 8 -d "$COMFY_DIR/models/clip_vision" -o clip_vision_h.safetensors \
  "https://huggingface.co/Comfy-Org/Wan-2.1/resolve/main/split_files/clip_vision/clip_vision_h.safetensors"

# 3. 安裝 Ollama 並拉取無審查中文劇本模型
if ! command -v ollama &> /dev/null; then
  curl -fsSL https://ollama.com/install.sh | sh
fi
nohup ollama serve > /tmp/ollama.log 2>&1 &
sleep 3
ollama pull huihui_ai/qwen2.5-abliterate:14b

# 4. 安裝 Bun 1.4.3 與 Toonflow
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

# 5. 背景啟動 Toonflow (Port 3000)
nohup env NODE_ENV=production "$HOME/.bun/bin/bun" run start:server > /tmp/toonflow.log 2>&1 &
echo "✅ RunPod 環境與無審查模型全部配置完成！"
```

---

## 四、方案 B：一般 Ubuntu GPU VM（Vultr / Lambda / DigitalOcean）一鍵部署

> **開機前防火牆提醒**：在雲端後台的安全組（Firewall）**僅開放 Port `22`（SSH）給你的固定 IP**；絕對不要對外開放 `3000`、`8188`、`11434`。

```bash
#!/usr/bin/env bash
set -euo pipefail

sudo apt-get update
sudo apt-get install -y git curl unzip ffmpeg python3-pip python3-venv aria2

if ! command -v bun &> /dev/null; then
  curl -fsSL https://bun.com/install | bash -s "bun-v1.4.3"
fi
export PATH="$HOME/.bun/bin:$PATH"
grep -q 'bun/bin' ~/.bashrc || echo 'export PATH="$HOME/.bun/bin:$PATH"' >> ~/.bashrc

# 1. 安裝 Ollama 與無審查劇本模型
if ! command -v ollama &> /dev/null; then
  curl -fsSL https://ollama.com/install.sh | sh
fi
ollama pull huihui_ai/qwen2.5-abliterate:14b

# 2. 安裝 ComfyUI
cd ~
if [ ! -d "ComfyUI" ]; then
  git clone https://github.com/comfyanonymous/ComfyUI.git
fi
cd ~/ComfyUI
python3 -m venv venv
source venv/bin/activate
pip install --upgrade pip
pip install torch torchvision torchaudio --extra-index-url https://download.pytorch.org/whl/cu124
pip install -r requirements.txt
mkdir -p custom_nodes && cd custom_nodes
[ ! -d "ComfyUI-Manager" ] && git clone https://github.com/ltdrdata/ComfyUI-Manager.git
deactivate

# 3. 下載無審查模型權重 (NoobAI-XL v1.1 + Wan 2.1 I2V FP8)
mkdir -p ~/ComfyUI/models/checkpoints ~/ComfyUI/models/diffusion_models ~/ComfyUI/models/text_encoders ~/ComfyUI/models/vae ~/ComfyUI/models/clip_vision
aria2c -x 8 -s 8 -d ~/ComfyUI/models/checkpoints -o NoobAI-XL-v1.1.safetensors \
  "https://huggingface.co/Laxhar/noobai-XL-1.1/resolve/main/NoobAI-XL-v1.1.safetensors"
aria2c -x 8 -s 8 -d ~/ComfyUI/models/diffusion_models -o wan2.1_i2v_480p_14B_fp8_scaled.safetensors \
  "https://huggingface.co/Comfy-Org/Wan-2.1/resolve/main/split_files/diffusion_models/wan2.1_i2v_480p_14B_fp8_scaled.safetensors"
aria2c -x 8 -s 8 -d ~/ComfyUI/models/text_encoders -o umt5_xxl_fp8_e4m3fn_scaled.safetensors \
  "https://huggingface.co/Comfy-Org/Wan-2.1/resolve/main/split_files/text_encoders/umt5_xxl_fp8_e4m3fn_scaled.safetensors"
aria2c -x 8 -s 8 -d ~/ComfyUI/models/vae -o wan_2.1_vae.safetensors \
  "https://huggingface.co/Comfy-Org/Wan-2.1/resolve/main/split_files/vae/wan_2.1_vae.safetensors"
aria2c -x 8 -s 8 -d ~/ComfyUI/models/clip_vision -o clip_vision_h.safetensors \
  "https://huggingface.co/Comfy-Org/Wan-2.1/resolve/main/split_files/clip_vision/clip_vision_h.safetensors"

# 4. 部署 Toonflow
cd ~
[ ! -d "Toonflow-app" ] && git clone https://github.com/ptechao/Toonflow-app.git
cd ~/Toonflow-app
bun install --frozen-lockfile
bun run build:server
mkdir -p data/workspaces/myProject
```

### 建立 `systemd` 常駐服務（僅 VM 適用）

```bash
sudo tee /etc/systemd/system/comfyui.service > /dev/null <<EOF
[Unit]
Description=ComfyUI Local Media Engine
After=network.target

[Service]
User=$USER
WorkingDirectory=$HOME/ComfyUI
ExecStart=$HOME/ComfyUI/venv/bin/python $HOME/ComfyUI/main.py --listen 127.0.0.1 --port 8188
Restart=always
RestartSec=5

[Install]
WantedBy=multi-user.target
EOF

sudo tee /etc/systemd/system/toonflow.service > /dev/null <<EOF
[Unit]
Description=Toonflow Server
After=network.target comfyui.service ollama.service

[Service]
User=$USER
WorkingDirectory=$HOME/Toonflow-app
Environment=NODE_ENV=production
ExecStart=$HOME/.bun/bin/bun run start:server
Restart=always
RestartSec=5

[Install]
WantedBy=multi-user.target
EOF

sudo systemctl daemon-reload
sudo systemctl enable --now comfyui toonflow
```

---

## 五、從自己電腦建立 SSH 加密隧道

在自己電腦的終端機執行（依你的主機替換 IP / Port）：
```bash
ssh -N -L 3000:127.0.0.1:3000 -L 8188:127.0.0.1:8188 root@<你的主機_IP> -p <SSH_PORT>
```
保持終端機開啟，在自己電腦瀏覽器打開：
- **Toonflow**：`http://127.0.0.1:3000`（預設免帳密直接進入；若 `3000` 端口被佔用，可在啟動前設定環境變數 `TOONFLOW_SERVER_PORT=3303`，SSH 隧道與瀏覽器同步改為 `3303` 即可）
- **ComfyUI**：`http://127.0.0.1:8188`

> **成品回收提醒**：每次做完一集或片段後，建議透過 `scp` / `rsync` 把產出的素材拉回自己本機硬碟加密保存，再清空雲端 `Toonflow-app/data/` 與 `ComfyUI/output/`。

---

## 六、Toonflow 介面內的無審查模型對接

### 1. 語言模型（Ollama）
前往 **設定 → 語言模型 → 添加自訂供應商**：
- **Provider ID**：`localOllama`
- **顯示名稱**：`本地 Ollama (無審查)`
- **API 地址**：`http://127.0.0.1:11434/v1`
- **API 協議**：`OpenAI` 相容協議
- **API 金鑰**：**留空**
- 點擊「獲取模型列表」，選擇 **`huihui_ai/qwen2.5-abliterate:14b`** 並儲存。

### 2. 媒體模型（ComfyUI 無審查生圖適配檔）
前往 **設定 → 媒體模型 → 添加自訂供應商 → 貼上程式碼**，貼入以下完整 `localComfy.ts` 內容（已預設使用 `NoobAI-XL-v1.1.safetensors` 且移除 `nsfw` 負面詞過濾）：

```ts
type ProviderFormRule = { field: string; value: unknown; [key: string]: unknown };
type MediaInput =
  | { type: "url"; url: string; mimeType?: string; name?: string }
  | { type: "base64"; data: string; mimeType: string; name?: string }
  | { type: "binary"; data: Uint8Array; mimeType: string; name?: string };
type MediaAsset = MediaInput & { mediaType: "image" | "video" | "audio" };
type ImageRequest = {
  model: string;
  prompt: string;
  n?: number;
  ratio?: string;
  size?: string;
  other?: Record<string, unknown>;
};
type ProviderContext = {
  config: Record<string, unknown>;
  signal?: AbortSignal;
  tool: {
    fetch: typeof globalThis.fetch;
    errorMessage(value: unknown): string;
  };
};

const COMFY_URL = "http://127.0.0.1:8188";

function wait(signal: AbortSignal | undefined, ms: number) {
  if (signal?.aborted) return Promise.reject(signal.reason);
  return new Promise<void>((resolve, reject) => {
    const onAbort = () => {
      clearTimeout(timer);
      reject(signal?.reason ?? new Error("已取消"));
    };
    const timer = setTimeout(() => {
      signal?.removeEventListener("abort", onAbort);
      resolve();
    }, ms);
    signal?.addEventListener("abort", onAbort, { once: true });
  });
}

function getDimensions(ratio?: string): { width: number; height: number } {
  switch (ratio) {
    case "16:9":
      return { width: 1344, height: 768 };
    case "9:16":
      return { width: 768, height: 1344 };
    case "4:3":
      return { width: 1152, height: 896 };
    case "3:4":
      return { width: 896, height: 1152 };
    default:
      return { width: 1024, height: 1024 };
  }
}

export default {
  id: "localComfy",
  label: "本地 ComfyUI (無審查)",
  version: "2.0.1",
  rules: [] as const satisfies readonly ProviderFormRule[],
  models: [
    {
      id: "NoobAI-XL-v1.1.safetensors",
      label: "NoobAI-XL v1.1 (無審查動漫生圖)",
      type: "image" as const,
      mode: ["text" as const],
      imageRatios: ["1:1", "16:9", "9:16", "4:3", "3:4"],
    },
  ],
  async generateImage(this: ProviderContext, request: ImageRequest): Promise<MediaAsset[]> {
    const { width, height } = getDimensions(request.ratio);
    const seed = Math.floor(Math.random() * 1_000_000_000);
    const batchSize = request.n && request.n > 0 ? Math.min(request.n, 4) : 1;

    const workflow = {
      "3": {
        class_type: "KSampler",
        inputs: {
          seed,
          steps: 26,
          cfg: 6.5,
          sampler_name: "euler_ancestral",
          scheduler: "normal",
          denoise: 1,
          model: ["4", 0],
          positive: ["6", 0],
          negative: ["7", 0],
          latent_image: ["5", 0],
        },
      },
      "4": {
        class_type: "CheckpointLoaderSimple",
        inputs: { ckpt_name: request.model },
      },
      "5": {
        class_type: "EmptyLatentImage",
        inputs: { width, height, batch_size: batchSize },
      },
      "6": {
        class_type: "CLIPTextEncode",
        inputs: { text: `masterpiece, best quality, ${request.prompt}`, clip: ["4", 1] },
      },
      "7": {
        class_type: "CLIPTextEncode",
        inputs: {
          text: "lowres, bad anatomy, bad hands, text, error, missing fingers, worst quality, low quality",
          clip: ["4", 1],
        },
      },
      "8": {
        class_type: "VAEDecode",
        inputs: { samples: ["3", 0], vae: ["4", 2] },
      },
      "9": {
        class_type: "SaveImage",
        inputs: { filename_prefix: "toonflow", images: ["8", 0] },
      },
    };

    const submitRes = await this.tool.fetch(`${COMFY_URL}/prompt`, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ prompt: workflow }),
      signal: this.signal,
    });
    if (!submitRes.ok) {
      throw new Error(`ComfyUI 提交失敗: ${this.tool.errorMessage(await submitRes.text())}`);
    }
    const { prompt_id: promptId } = (await submitRes.json()) as { prompt_id: string };

    const deadline = Date.now() + 5 * 60 * 1000;
    while (Date.now() < deadline) {
      await wait(this.signal, 1500);
      const histRes = await this.tool.fetch(`${COMFY_URL}/history/${promptId}`, {
        signal: this.signal,
      });
      if (!histRes.ok) continue;
      const histData = (await histRes.json()) as Record<string, {
        status?: { status_str?: string; completed?: boolean };
        outputs?: Record<string, { images?: { filename: string; subfolder: string; type: string }[] }>;
      }>;
      const entry = histData[promptId];
      if (!entry) continue;
      if (entry.status?.status_str === "error") {
        throw new Error("ComfyUI 執行工作流時發生錯誤，請檢查 ComfyUI 終端日誌");
      }
      const images = entry.outputs?.["9"]?.images;
      if (images && images.length > 0) {
        const results: MediaAsset[] = [];
        for (const img of images) {
          const params = new URLSearchParams({
            filename: img.filename,
            subfolder: img.subfolder || "",
            type: img.type || "output",
          });
          const viewRes = await this.tool.fetch(`${COMFY_URL}/view?${params.toString()}`, {
            signal: this.signal,
          });
          if (!viewRes.ok) throw new Error("下載 ComfyUI 生成圖片失敗");
          const buf = new Uint8Array(await viewRes.arrayBuffer());
          results.push({
            mediaType: "image",
            type: "binary",
            data: buf,
            mimeType: "image/png",
            name: img.filename,
          });
        }
        return results;
      }
    }
    throw new Error("ComfyUI 生圖等待超時");
  },
};
```

---

## 七、Windows 大記憶體主機（免 RunPod 替代頂級開發機）

若本機或備用 Windows 主機擁有 **64GB+ 可用記憶體**（如 `i7-8700K` + `64GB/96GB RAM` + `AMD RX 570 8GB`），即使沒有 NVIDIA 顯卡，也能透過 `llama.cpp`（Vulkan + CPU 混合模式）直接在本機離線運行 `Qwen3-Coder-Next-abliterated`（80B-A3B）：

1. 在該台 Windows 電腦打開 **PowerShell**（**不需先裝 Git**），執行以下兩行自動下載並安裝（支援斷點續傳）：
   ```powershell
   curl.exe -L -o windowsCoderSetup.ps1 "https://raw.githubusercontent.com/ptechao/Toonflow-app/master/docs/windowsCoderSetup.ps1"
   powershell -ExecutionPolicy Bypass -File .\windowsCoderSetup.ps1
   ```
   > 預設會安裝於 `D:\aiCoder`（無 `D:` 槽則改為 `C:\aiCoder`），並一次下載 **`IQ4_XS`（`40.15 GB`）** 與 **`Q4_K_M`（`45.16 GB`）** 兩個版本（需預留約 95GB 空間；若只想裝單一版本可加上 `-ModelChoice iq4` 或 `-ModelChoice q4`）。
2. 安裝完成後依需求雙擊對應的啟動檔即可無縫切換（共用 Port `11435` 與模型別名，Roo Code 免改設定）：
   - 日常穩跑版：`D:\aiCoder\startCoder_IQ4_XS.bat`（上下文 `32768`）
   - 高精度試跑版：`D:\aiCoder\startCoder_Q4_K_M.bat`（上下文 `16384` 以節省記憶體）
3. 在 **Roo Code / OpenCode** 設定連線與自動批准：
   - **API Provider**：選 `OpenAI Compatible`
   - **Base URL**：`http://127.0.0.1:11435/v1`（區網或 Tailscale 請換成對應 IP，務必保留 `/v1`）
   - **Model ID**：`qwen3-coder-next`（取消勾選 `Supports images`）
   - **Context Window / Max Output**：`32768` / `4096`（或 `8192`），避免撞到長度限制
   - **Auto-approve（免逐檔確認）**：在聊天框上方點開 `Auto-approve`，勾選 `Read`（讀檔）與視需求勾選 `Edit/Write`（改檔），建議保留 `Execute` 為手動確認；開啟後下完指令即可切換至其他視窗讓它在背景跑完。

### 優化參數、背景無聲啟動與開機自啟

- **單槽優化參數**（建議用於純 CPU / 舊顯卡穩定運行）：在 `.bat` 加入 `-np 1 -fa on`，可將 `--ctx-size 32768` 的系統提示詞快取固定下來，舊卡可設 `-ngl 0` 與 `-ngl 8` 實測比較速度。
- **背景無聲執行（免開小黑窗）**：
  ```powershell
  Start-Process -WindowStyle Hidden -FilePath "D:\aiCoder\llama\llama-server.exe" -ArgumentList "-m D:\aiCoder\models\Huihui-Qwen3-Coder-Next-abliterated.IQ4_XS.gguf --host 192.168.0.232 --port 11435 --ctx-size 32768 -np 1 -fa on --threads 6 -ngl 0 --jinja --alias qwen3-coder-next"
  ```
  *(停止背景服務：`Stop-Process -Name llama-server`)*
- **Windows 開機自動在背景啟動**（以系統管理員身分執行 PowerShell，免登入桌面即可連線）：
  ```powershell
  $action = New-ScheduledTaskAction -Execute "D:\aiCoder\llama\llama-server.exe" -Argument "-m D:\aiCoder\models\Huihui-Qwen3-Coder-Next-abliterated.IQ4_XS.gguf --host 192.168.0.232 --port 11435 --ctx-size 32768 -np 1 -fa on --threads 6 -ngl 0 --jinja --alias qwen3-coder-next"
  $trigger = New-ScheduledTaskTrigger -AtStartup
  Register-ScheduledTask -TaskName "LlamaCoderServer" -Action $action -Trigger $trigger -User "SYSTEM" -RunLevel Highest -Force
  ```

### 家用分享器後方遠端連線（使用 Tailscale 加密穿透）

若該台 Windows 主機放在家裡分享器後方（無固定公網 IP），**請勿使用無密碼保護的公開 Tunnel（如 `trycloudflare.com` / `ngrok`）**，建議使用 **Tailscale** 建立端對端加密的私人虛擬區網：

1. **安裝並登入 Tailscale**：在「家裡大記憶體主機」與「隨身筆電 / 外部電腦」都安裝 Tailscale 並登入同一帳號，取得家裡主機的 Tailscale 虛擬 IP（例如 `100.64.1.10`）。
2. **綁定 Tailscale IP（僅限自己裝置存取）**：編輯 `startCoder_IQ4_XS.bat`（或 `Q4_K_M`），將 `--host 127.0.0.1` 改為 `--host 100.64.1.10`（換成你的 Tailscale IP）。
3. **Windows 防火牆放行 Port `11435`（僅允許 Tailscale 網段連入）**：
   - 以**系統管理員身分**打開 PowerShell 執行以下指令（只放行 Tailscale `100.64.0.0/10` 網段連入 `11435`，家裡其他設備仍無法存取）：
     ```powershell
     New-NetFirewallRule -DisplayName "LlamaCoder Tailscale 11435" -Direction Inbound -Protocol TCP -LocalPort 11435 -RemoteAddress 100.64.0.0/10 -Action Allow
     ```
   - 或手動於「Windows Defender 防火牆 → 進階設定 → 輸入規則 → 新增規則」中放行 TCP Port `11435`（或在初次啟動 `llama-server.exe` 跳出安全性警訊時勾選允許私人網路通訊）。
4. **電源設定**：將家裡主機的 Windows「電源與睡眠 → 睡眠」設為 **永不**，避免出門後主機休眠斷線。
5. **外部電腦連線**：在隨身電腦的 Roo Code / OpenCode 將 Base URL 改填為 `http://100.64.1.10:11435/v1`，即可在任何地方安全加密直連家裡主機（完全不暴露公開網址）。


