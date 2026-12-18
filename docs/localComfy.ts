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
