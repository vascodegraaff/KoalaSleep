// Minimal fal.ai queue client (https://docs.fal.ai/model-apis/queue).
// Hand-rolled on fetch so there is no SDK dependency to keep in sync:
// submit to queue.fal.run, poll the returned status_url, read response_url.

const QUEUE_ORIGIN = "https://queue.fal.run";

export function falKey() {
  return process.env.FAL_KEY || process.env.FAL_API_KEY || "";
}

export function assertFalConfigured() {
  if (!falKey()) {
    throw new Error("Set FAL_KEY in internal/content-studio/.env.local to enable generation.");
  }
}

async function falFetch(url, options = {}) {
  const response = await fetch(url, {
    ...options,
    cache: "no-store",
    headers: {
      Authorization: `Key ${falKey()}`,
      "Content-Type": "application/json",
      Accept: "application/json",
      ...(options.headers || {})
    }
  });
  const text = await response.text();
  let data = null;
  try {
    data = text ? JSON.parse(text) : null;
  } catch {
    data = { raw: text };
  }
  if (!response.ok) {
    const detail =
      data?.detail && typeof data.detail !== "string" ? JSON.stringify(data.detail) : data?.detail;
    throw new Error(`fal ${response.status} on ${url.replace(QUEUE_ORIGIN, "")}: ${detail || data?.error || text?.slice(0, 300) || "request failed"}`);
  }
  return data;
}

export async function submitToQueue(modelId, input) {
  assertFalConfigured();
  return falFetch(`${QUEUE_ORIGIN}/${modelId}`, {
    method: "POST",
    body: JSON.stringify(input)
  });
}

// Runs a model synchronously from the caller's perspective: submit, poll, fetch result.
// onUpdate(status) is invoked on every poll so callers can persist progress.
export async function runModel(modelId, input, { timeoutMs = 15 * 60 * 1000, pollMs = 3000, onUpdate } = {}) {
  const submitted = await submitToQueue(modelId, input);
  const statusUrl = submitted.status_url;
  const responseUrl = submitted.response_url;
  if (!statusUrl || !responseUrl) {
    throw new Error(`fal queue response for ${modelId} is missing status/response URLs.`);
  }

  const startedAt = Date.now();
  for (;;) {
    const status = await falFetch(statusUrl);
    if (onUpdate) {
      try {
        await onUpdate({ requestId: submitted.request_id, status: status.status, queuePosition: status.queue_position });
      } catch {
        // Progress reporting must never kill the run.
      }
    }
    if (status.status === "COMPLETED") break;
    if (status.status === "FAILED" || status.status === "CANCELLED") {
      throw new Error(`fal request ${submitted.request_id} for ${modelId} ended as ${status.status}.`);
    }
    if (Date.now() - startedAt > timeoutMs) {
      throw new Error(`fal request ${submitted.request_id} for ${modelId} timed out after ${Math.round(timeoutMs / 1000)}s.`);
    }
    await sleep(pollMs);
  }

  return { requestId: submitted.request_id, result: await falFetch(responseUrl) };
}

// fal responses vary by model family; pull the first media URL wherever it lives.
export function extractMediaUrl(result, kind) {
  if (!result || typeof result !== "object") return "";
  const candidates = [];
  if (kind === "video" || !kind) candidates.push(result.video?.url, result.videos?.[0]?.url);
  if (kind === "audio" || !kind) candidates.push(result.audio?.url, result.audio_url, result.audio_file?.url);
  if (kind === "image" || !kind) candidates.push(result.image?.url, result.images?.[0]?.url);
  const found = candidates.find(url => typeof url === "string" && url.startsWith("http"));
  if (found) return found;
  // Last resort: scan one level deep for any URL-looking string on a media key.
  for (const value of Object.values(result)) {
    if (typeof value === "string" && /^https?:\/\/.+\.(mp4|mov|webm|mp3|wav|m4a|png|jpe?g|webp)(\?|$)/i.test(value)) {
      return value;
    }
    if (value && typeof value === "object" && typeof value.url === "string" && value.url.startsWith("http")) {
      return value.url;
    }
  }
  return "";
}

function sleep(ms) {
  return new Promise(resolve => setTimeout(resolve, ms));
}
