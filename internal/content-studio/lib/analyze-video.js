// Gemini accepts the uploaded video directly, so competitor analysis does not
// need local frame extraction, audio conversion, or other media tooling.

import { analyzeAdVideo as analyzeWithGemini, geminiKey } from "./gemini";

export async function analyzeAdVideo(media) {
  if (geminiKey()) return analyzeWithGemini(media);
  throw new Error("Set GEMINI_API_KEY in internal/content-studio/.env.local to enable direct video analysis.");
}
