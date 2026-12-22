// Local under-100MB Neural LLM engine powered by @huggingface/transformers
// Model: HuggingFaceTB/SmolLM2-135M-Instruct (4-bit ONNX, ~90 MB, cached in browser Cache Storage)

const MODEL_ID = 'HuggingFaceTB/SmolLM2-135M-Instruct';
let pipePromise = null;
let loadedPipe = null;

export async function getLocalLlmPipeline(onProgress) {
  if (loadedPipe) return loadedPipe;
  if (pipePromise) return pipePromise;
  pipePromise = (async () => {
    const { pipeline, env } = await import('@huggingface/transformers');
    env.allowLocalModels = false;
    env.useBrowserCache = true;
    const pipe = await pipeline('text-generation', MODEL_ID, {
      dtype: 'q4',
      progress_callback: (info) => {
        if (info?.status === 'progress' && typeof info.progress === 'number') {
          onProgress?.(Math.min(99, Math.round(info.progress)));
        } else if (info?.status === 'ready') {
          onProgress?.(100);
        }
      },
    });
    loadedPipe = pipe;
    onProgress?.(100);
    return pipe;
  })().catch((e) => {
    pipePromise = null;
    throw e;
  });
  return pipePromise;
}

export async function downloadLocalLlm(onProgress) {
  onProgress?.(2);
  await getLocalLlmPipeline(onProgress);
  localStorage.setItem('opentune_web_mini_model_v2', '1');
  return true;
}

export async function deleteLocalLlm() {
  loadedPipe = null;
  pipePromise = null;
  localStorage.removeItem('opentune_web_mini_model_v2');
  try {
    if (typeof caches !== 'undefined') {
      await caches.delete('transformers-cache');
      await caches.delete('opentune-mini-model-v2');
    }
  } catch {}
}

export async function generateLocalLlmReply(userPrompt, { webContext = '', currentTrack = null } = {}) {
  const pipe = await getLocalLlmPipeline();
  const sysParts = [
    'You are OpenTune Mini, a friendly, smart AI assistant built into OpenTune music player.',
    'Answer clearly and concisely (1-3 sentences) like ChatGPT or Grok.',
  ];
  if (currentTrack?.title) {
    sysParts.push(`Currently playing: "${currentTrack.title}" by ${currentTrack.artist || 'Unknown'}.`);
  }
  if (webContext) {
    sysParts.push(`Live internet search info:\n${webContext}`);
  }
  const messages = [
    { role: 'system', content: sysParts.join('\n') },
    { role: 'user', content: String(userPrompt || '').trim() },
  ];
  const out = await pipe(messages, {
    max_new_tokens: 120,
    temperature: 0.65,
    do_sample: true,
    return_full_text: false,
  });
  const gen = out?.[0]?.generated_text;
  if (Array.isArray(gen)) {
    return String(gen[gen.length - 1]?.content || '').trim();
  }
  return String(gen || '').trim();
}
