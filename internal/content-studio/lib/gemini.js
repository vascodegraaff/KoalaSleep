// Gemini video understanding for the analyze stage: competitor ad mp4 in,
// structured hook/script/shot-list JSON out, plus a first-draft Koala
// adaptation rewritten for our product in the same call.

import path from "node:path";

const API_ORIGIN = "https://generativelanguage.googleapis.com";
const INLINE_LIMIT_BYTES = 15 * 1024 * 1024; // inline under ~15MB, Files API above

export function geminiKey() {
  return process.env.GEMINI_API_KEY || process.env.GOOGLE_API_KEY || "";
}

export function geminiModel() {
  return process.env.GEMINI_MODEL || "gemini-2.5-flash";
}

export function assertGeminiConfigured() {
  if (!geminiKey()) {
    throw new Error("Set GEMINI_API_KEY in internal/content-studio/.env.local to enable ad analysis.");
  }
}

const KOALA_CONTEXT = `
Our product: Koala Sleep, an iOS sleep app. Core moments worth showing on
screen: gentle sleep score dashboard, one-tap sleep tracking, bedtime wind-down
routine, sleep sounds library, smart alarm wake window, morning review, streak
and achievement screens. Content pillars: doomscrolling at night, gentle
non-judgmental sleep score, tiny bedtime wins, privacy, morning review, sleep
sounds. Tone: warm, casual, native to TikTok/Reels — never corporate.
`.trim();

const ANALYSIS_PROMPT = `
You are analyzing a competitor's short-form video ad so we can produce our own
ad with the same proven structure (not a copy).

Return STRICT JSON (no markdown fences) with exactly this shape:
{
  "durationSeconds": number,
  "hook": "the opening line / visual hook, verbatim if spoken",
  "transcript": "full spoken transcript",
  "structure": [
    {
      "start": seconds, "end": seconds,
      "spoken": "what is said in this beat",
      "visual": "what is on screen (shot type, setting, camera style)",
      "onScreenText": "overlaid captions/text or empty string",
      "role": "hook | problem | agitate | solution | demo | social-proof | cta | other"
    }
  ],
  "cta": "closing call to action",
  "whyItWorks": "2-3 sentences on the persuasion mechanics",
  "formatNotes": "pacing, cut frequency, caption style, music/sfx, aspect notes",
  "koalaAdaptation": {
    "hook": "adapted opening line for Koala Sleep",
    "segments": [
      { "text": "voiceover line" }
    ],
    "cta": "adapted CTA",
    "scenePrompt": "one sentence describing the setting/outfit for our UGC creator in this ad"
  }
}

${KOALA_CONTEXT}

Keep koalaAdaptation segments to 4-8 short spoken lines totalling 60-110 words
(a 25-40 second read). Adapt the structure and psychology, not the exact words.
The generated creative is a single talking-head video, so keep every line
natural for the same on-camera persona and scene.
`.trim();

export async function analyzeAdVideo(media) {
  assertGeminiConfigured();
  const mimeType = media.mimeType || mimeFor(media.fileName || "video.mp4");
  const size = Number(media.size || 0);

  const mediaPart =
    size <= INLINE_LIMIT_BYTES
      ? { inline_data: { mime_type: mimeType, data: Buffer.from(await media.arrayBuffer()).toString("base64") } }
      : { file_data: { mime_type: mimeType, file_uri: await uploadToFilesApi(media, mimeType, size) } };

  const body = {
    contents: [{ parts: [mediaPart, { text: ANALYSIS_PROMPT }] }],
    generationConfig: { response_mime_type: "application/json", temperature: 0.4 }
  };

  const response = await fetch(
    `${API_ORIGIN}/v1beta/models/${geminiModel()}:generateContent?key=${geminiKey()}`,
    { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify(body), cache: "no-store" }
  );
  const data = await response.json().catch(() => null);
  if (!response.ok) {
    throw new Error(`Gemini ${response.status}: ${data?.error?.message || "analysis request failed"}`);
  }

  const text = data?.candidates?.[0]?.content?.parts?.map(part => part.text || "").join("") || "";
  return parseJsonLoose(text);
}

async function uploadToFilesApi(media, mimeType, sizeBytes) {
  const startResponse = await fetch(`${API_ORIGIN}/upload/v1beta/files?key=${geminiKey()}`, {
    method: "POST",
    headers: {
      "X-Goog-Upload-Protocol": "resumable",
      "X-Goog-Upload-Command": "start",
      "X-Goog-Upload-Header-Content-Length": String(sizeBytes),
      "X-Goog-Upload-Header-Content-Type": mimeType,
      "Content-Type": "application/json"
    },
    body: JSON.stringify({ file: { display_name: path.basename(media.fileName || "competitor-video.mp4") } })
  });
  const uploadUrl = startResponse.headers.get("x-goog-upload-url");
  if (!startResponse.ok || !uploadUrl) {
    throw new Error(`Gemini file upload could not start (${startResponse.status}).`);
  }

  const uploadResponse = await fetch(uploadUrl, {
    method: "POST",
    headers: {
      "X-Goog-Upload-Command": "upload, finalize",
      "X-Goog-Upload-Offset": "0",
      "Content-Length": String(sizeBytes)
    },
    body: media.body
  });
  const uploaded = await uploadResponse.json().catch(() => null);
  const file = uploaded?.file;
  if (!uploadResponse.ok || !file?.uri) {
    throw new Error(`Gemini file upload failed (${uploadResponse.status}).`);
  }

  // Video needs server-side processing before it is usable.
  let state = file.state;
  let fileName = file.name;
  const deadline = Date.now() + 2 * 60 * 1000;
  while (state === "PROCESSING") {
    if (Date.now() > deadline) throw new Error("Gemini file processing timed out.");
    await new Promise(resolve => setTimeout(resolve, 2000));
    const poll = await fetch(`${API_ORIGIN}/v1beta/${fileName}?key=${geminiKey()}`, { cache: "no-store" });
    const polled = await poll.json().catch(() => null);
    state = polled?.state || "FAILED";
  }
  if (state !== "ACTIVE") throw new Error(`Gemini file ended in state ${state}.`);
  return file.uri;
}

function parseJsonLoose(text) {
  const trimmed = String(text || "").trim();
  const unfenced = trimmed.replace(/^```(?:json)?\s*/i, "").replace(/\s*```$/, "");
  try {
    return JSON.parse(unfenced);
  } catch {
    const start = unfenced.indexOf("{");
    const end = unfenced.lastIndexOf("}");
    if (start >= 0 && end > start) {
      return JSON.parse(unfenced.slice(start, end + 1));
    }
    throw new Error("Gemini returned non-JSON analysis output.");
  }
}

function mimeFor(filePath) {
  const byExt = {
    ".mp4": "video/mp4",
    ".mov": "video/quicktime",
    ".webm": "video/webm",
    ".m4v": "video/x-m4v"
  };
  return byExt[path.extname(filePath).toLowerCase()] || "video/mp4";
}
