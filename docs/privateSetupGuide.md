# Toonflow 私人隱密漫劇製作：完整配置指南與效果分析

本文件整理 Toonflow 在「**全本地推論、資料不出機、無第三方審查**」架構下的系統需求、VPS 選型、一鍵部署腳本、模型配置與實際效果評估，方便在不同機器拉取專案後直接照步驟執行。

---

## 一、這套配置的效果評估（真實表現與優缺點）

本方案採用 **「Qwen 2.5（劇本分鏡）＋ Animagine XL 3.1（動漫生圖）＋ Wan 2.1 I2V 14B FP8（圖生影片）」** 的純開源組合，整體評價如下：

| 環節 | 採用模型 | 實際效果評價 | 限制與進階建議 |
| :--- | :--- | :--- | :--- |
| **劇本 / 分鏡** | `qwen2.5:14b`（Ollama） | 中文小說改編、對話撰寫、分鏡拆解穩定且流暢。 | 複雜長篇邏輯與細膩度略遜雲端頂級模型（如 Claude）；若顯卡有 48GB+ VRAM，建議改拉 `qwen2.5:32b`。 |
| **角色 / 場景圖** | `animagine-xl-3.1`（SDXL） | 日系動漫、二次元角色穩定度極高，24GB 顯卡數秒一張，非常適合畫角色三視圖與分鏡底圖。 | 需使用英文標籤式提示詞（Tag-based）效果最佳；若想做寫實或複雜構圖，建議另加 **Flux.1-dev (FP8)**。 |
| **動態漫影片** | `wan2.1_i2v_480p_14B_fp8` | 開源界目前表現最穩的圖生影片模型之一，人物動作與鏡頭運動自然，適合「先畫關鍵幀 → 再動起來」的漫劇流程。 | 原生 `480p` 畫質偏柔和，建議在 ComfyUI 串接 **2x 超解析度放大（如 RealESRGAN）** 後再輸出；不含自動配音，對白需另搭 TTS（如 CosyVoice / GPT-SoVITS）。 |

**總結**：以**完全私人隱密、無內容審查、可離線運行**為前提，這套組合是目前開源界性價比與成片品質最均衡的方案，搭配 Toonflow 畫布管理分鏡與資產，已足以製作流暢的動態漫劇。

---

## 二、硬體與平台選型建議

### 1. 為什麼無法在入門 Windows 本機純本地跑 AI 模型？
若本機為雙核入門 CPU + 8GB RAM + 內建顯卡（無 NVIDIA CUDA）：
- **可以**安裝並啟動 Toonflow 主程式本身（管理專案、畫布、素材與匯出）。
- **無法**在該機器本地載入生圖 / 生影片模型，因為 Windows 佔用記憶體後剩餘空間不足，會直接記憶體溢位（OOM）閃退。

### 2. 推薦的 GPU 雲端 / 本地架構

| 方案 | 推薦平台 / 規格 | 隱私度 | 說明 |
| :--- | :--- | :--- | :--- |
| **正規 GPU VM**（首選） | **Vultr Cloud GPU**、**Lambda Cloud**、**DigitalOcean GPU**（24GB+ VRAM、Ubuntu 22.04/24.04） | **高** | 正規機房隔離、有獨立防火牆，可 100% 套用下方 `systemd` 與 SSH 隧道腳本。 |
| **AI 容器雲**（高性價比） | **RunPod（務必選 `Secure Cloud`）**（RTX 4090 24GB + Network Volume） | **中高** | 按時計費便宜、免配額審核；`Secure Cloud` 為合規機房。注意容器內無 `systemd`，改用 `tmux` 啟動背景服務。 |
| **雙機省錢混合** | **本機 Windows 當工作台 ＋ 雲端 GPU 按需開機** | **高** | 只在要生圖/生影片的 1～2 小時開 GPU 主機，成品存回本機後即清空雲端並關機停費。 |
| **自組主機** | 自購 **RTX 3090 / 4090（24GB VRAM）** | **最高** | 零月租、100% 物理隔離可控。 |
| **不推薦** | **Google Colab**、**Vast.ai 一般個人節點** | **低** | Colab 有帳號/內容審查且會斷線清空；Vast.ai 非認證節點為個人機主出租，有磁碟偷窺風險。 |

---

## 三、GPU 主機一鍵安裝與模型下載（Ubuntu）

> **開機前防火牆提醒**：在雲端後台的安全組（Firewall）**僅開放 Port `22`（SSH）給你的固定 IP**；絕對不要對外開放 `3000`、`8188`、`11434`。

SSH 連進 Ubuntu GPU 主機後，執行以下腳本安裝 **Bun 1.4.3、FFmpeg、Ollama（Qwen 2.5）、ComfyUI、動漫生圖底模、Wan 2.1 影片模型** 與 **Toonflow**：

```bash
#!/usr/bin/env bash
set -euo pipefail

# 1. 基礎環境與依賴
sudo apt-get update
sudo apt-get install -y git curl unzip ffmpeg python3-pip python3-venv aria2

if ! command -v bun &> /dev/null; then
  curl -fsSL https://bun.com/install | bash -s "bun-v1.4.3"
fi
export PATH="$HOME/.bun/bin:$PATH"
grep -q 'bun/bin' ~/.bashrc || echo 'export PATH="$HOME/.bun/bin:$PATH"' >> ~/.bashrc

# 2. 部署本地 LLM (Ollama)
if ! command -v ollama &> /dev/null; then
  curl -fsSL https://ollama.com/install.sh | sh
fi
# 24GB VRAM 選 14b；48GB+ 可改拉 qwen2.5:32b
ollama pull qwen2.5:14b

# 3. 部署 ComfyUI 與 ComfyUI-Manager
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

mkdir -p custom_nodes
cd custom_nodes
if [ ! -d "ComfyUI-Manager" ]; then
  git clone https://github.com/ltdrdata/ComfyUI-Manager.git
fi
deactivate

# 4. 下載漫劇模型權重至 ComfyUI
# (A) Animagine XL 3.1 動漫生圖底模
mkdir -p ~/ComfyUI/models/checkpoints
aria2c -x 8 -s 8 -d ~/ComfyUI/models/checkpoints -o animagine-xl-3.1.safetensors \
  "https://huggingface.co/cagliostrolab/animagine-xl-3.1/resolve/main/animagine-xl-3.1.safetensors"

# (B) Wan 2.1 I2V 14B 480P FP8 圖生影片模型與配套組件
mkdir -p ~/ComfyUI/models/diffusion_models ~/ComfyUI/models/text_encoders ~/ComfyUI/models/vae ~/ComfyUI/models/clip_vision
aria2c -x 8 -s 8 -d ~/ComfyUI/models/diffusion_models -o wan2.1_i2v_480p_14B_fp8_e4m3fn.safetensors \
  "https://huggingface.co/Comfy-Org/Wan_2.1_ComfyUI_repackaged/resolve/main/split_files/diffusion_models/wan2.1_i2v_480p_14B_fp8_e4m3fn.safetensors"
aria2c -x 8 -s 8 -d ~/ComfyUI/models/text_encoders -o umt5_xxl_fp8_e4m3fn_scaled.safetensors \
  "https://huggingface.co/Comfy-Org/Wan_2.1_ComfyUI_repackaged/resolve/main/split_files/text_encoders/umt5_xxl_fp8_e4m3fn_scaled.safetensors"
aria2c -x 8 -s 8 -d ~/ComfyUI/models/vae -o wan_2.1_vae.safetensors \
  "https://huggingface.co/Comfy-Org/Wan_2.1_ComfyUI_repackaged/resolve/main/split_files/vae/wan_2.1_vae.safetensors"
aria2c -x 8 -s 8 -d ~/ComfyUI/models/clip_vision -o clip_vision_h.safetensors \
  "https://huggingface.co/Comfy-Org/Wan_2.1_ComfyUI_repackaged/resolve/main/split_files/clip_vision/clip_vision_h.safetensors"

# 5. 部署 Toonflow 平台
cd ~
if [ ! -d "Toonflow-app" ]; then
  git clone https://github.com/ptechao/Toonflow-app.git
fi
cd ~/Toonflow-app
bun install --frozen-lockfile
bun run build:server
mkdir -p data/workspaces/myProject
```

---

## 四、啟動背景服務與 SSH 加密連線

### 方式 A：完整 Ubuntu VM（Vultr / Lambda / DigitalOcean）使用 `systemd`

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

### 方式 B：容器雲（RunPod Secure Cloud，無 `systemd`）使用 `tmux`

```bash
tmux new -d -s comfyui "cd ~/ComfyUI && ~/ComfyUI/venv/bin/python main.py --listen 127.0.0.1 --port 8188"
tmux new -d -s toonflow "cd ~/Toonflow-app && NODE_ENV=production ~/.bun/bin/bun run start:server"
```

### 從自己電腦建立加密隧道（不暴露任何服務到公網）

```bash
ssh -N -L 3000:127.0.0.1:3000 -L 8188:127.0.0.1:8188 root@<你的VPS_IP>
```
保持終端機開啟，在自己電腦瀏覽器開啟：
- **Toonflow**：`http://127.0.0.1:3000`
- **ComfyUI**：`http://127.0.0.1:8188`

---

## 五、Toonflow 介面內的模型對接

### 1. 語言模型（Ollama）
前往 **設定 → 語言模型 → 添加自訂供應商**：
- **Provider ID**：`localOllama`
- **顯示名稱**：`本地 Ollama`
- **API 地址**：`http://127.0.0.1:11434/v1`
- **API 協議**：`OpenAI` 相容協議
- **API 金鑰**：**留空**
- 點擊「獲取模型列表」，選擇 `qwen2.5:14b` 並儲存。

### 2. 媒體模型（ComfyUI 生圖適配檔）
前往 **設定 → 媒體模型 → 添加自訂供應商 → 貼上程式碼**，貼入以下完整 `localComfy.ts` 內容並儲存：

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
  label: "本地 ComfyUI",
  version: "2.0.0",
  rules: [] as const satisfies readonly ProviderFormRule[],
  models: [
    {
      id: "animagine-xl-3.1.safetensors",
      label: "Animagine XL 3.1 (本地動漫生圖)",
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
          steps: 24,
          cfg: 7,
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
          text: "nsfw, lowres, bad anatomy, bad hands, text, error, missing fingers, worst quality, low quality",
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

> **補充**：在 `http://127.0.0.1:8188`（ComfyUI）把 Wan 2.1 I2V 工作流跑通後，開啟設定內的 **Dev Mode** 並點擊 **Save (API Format)** 匯出 `workflow_api.json`，即可貼給 Toonflow 內建的媒體模型接入助手自動擴充 `generateVideo` 方法。
