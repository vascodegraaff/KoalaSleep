// Central registry of fal.ai endpoints used by the ad pipeline, with pricing
// for cost tracking. Prices verified against fal.ai model pages on 2026-07-02
// (see internal/growth-wiki/ai-ugc-ad-pipeline.md). Every endpoint can be
// overridden by env so model swaps never require code changes.

const env = (key, fallback) => process.env[key] || fallback;

export const AD_MODELS = {
  // Persona canonical portrait, text → image.
  portrait: {
    id: env("AD_STUDIO_PORTRAIT_MODEL", "fal-ai/bytedance/seedream/v4/text-to-image"),
    kind: "image",
    usdPerImage: 0.03
  },
  // Identity-preserving edit: persona image + prompt → restyled persona image.
  personaEdit: {
    id: env("AD_STUDIO_EDIT_MODEL", "fal-ai/bytedance/seedream/v4/edit"),
    kind: "image",
    usdPerImage: 0.03
  },
  // TTS options. Voice id lives on the persona, not here.
  ttsMinimax: {
    id: env("AD_STUDIO_TTS_MINIMAX_MODEL", "fal-ai/minimax/speech-02-hd"),
    kind: "audio",
    usdPer1kChars: 0.1,
    defaultVoiceId: "Wise_Woman"
  },
  ttsElevenlabs: {
    id: env("AD_STUDIO_TTS_ELEVENLABS_MODEL", "fal-ai/elevenlabs/tts/eleven-v3"),
    kind: "audio",
    usdPer1kChars: 0.1,
    defaultVoiceId: "Rachel"
  },
  // Audio-driven avatar: persona image + audio → talking-head video.
  avatarStandard: {
    id: env("AD_STUDIO_AVATAR_MODEL", "fal-ai/kling-video/ai-avatar/v2/standard"),
    kind: "video",
    usdPerSecond: 0.0562,
    maxAudioSeconds: 60
  },
  avatarQuality: {
    id: env("AD_STUDIO_AVATAR_QUALITY_MODEL", "fal-ai/bytedance/omnihuman"),
    kind: "video",
    usdPerSecond: 0.14,
    maxAudioSeconds: 30
  },
  // Optional generated b-roll (real app captures are preferred and free).
  brollVideo: {
    id: env("AD_STUDIO_BROLL_MODEL", "fal-ai/bytedance/seedance/v1/lite/image-to-video"),
    kind: "video",
    usdPerFiveSeconds: 0.18
  }
};

export function ttsModelFor(name) {
  return name === "elevenlabs" ? AD_MODELS.ttsElevenlabs : AD_MODELS.ttsMinimax;
}

export function avatarModelFor(name) {
  return name === "quality" ? AD_MODELS.avatarQuality : AD_MODELS.avatarStandard;
}

export function estimateTtsUsd(text, model = AD_MODELS.ttsMinimax) {
  return (String(text || "").length / 1000) * model.usdPer1kChars;
}

export function estimateAvatarUsd(seconds, model = AD_MODELS.avatarStandard) {
  return Math.max(0, seconds) * model.usdPerSecond;
}

export function estimateImageUsd(count, model = AD_MODELS.personaEdit) {
  return Math.max(0, count) * model.usdPerImage;
}

// Rough planning estimate for a brief before anything is generated.
// ~15.5 chars/second is a typical conversational TTS pace.
export const TTS_CHARS_PER_SECOND = 15.5;

export function estimateBriefUsd(brief, options = {}) {
  const segments = brief?.script?.segments || [];
  const text = segments.map(segment => segment.text || "").join(" ");
  const seconds = text.length / TTS_CHARS_PER_SECOND;
  const ttsModel = ttsModelFor(options.ttsModel);
  const avatarModel = avatarModelFor(options.avatarModel);
  const sceneFrame = brief?.script?.scenePrompt ? AD_MODELS.personaEdit.usdPerImage : 0;
  return {
    estimatedSeconds: Math.round(seconds),
    tts: round4(estimateTtsUsd(text, ttsModel)),
    sceneFrame: round4(sceneFrame),
    avatar: round4(estimateAvatarUsd(seconds, avatarModel)),
    total: round4(estimateTtsUsd(text, ttsModel) + sceneFrame + estimateAvatarUsd(seconds, avatarModel))
  };
}

function round4(value) {
  return Math.round(value * 10000) / 10000;
}
