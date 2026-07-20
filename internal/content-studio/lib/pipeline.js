// Generation job runner. One job = one finished ad:
//
//   tts       full script → one continuous voice track (MiniMax / ElevenLabs)
//   frame     persona placed into the brief's scene (Seedream edit), or the
//             canonical portrait when no scenePrompt is set
//   avatar    frame + voice track → talking-head video (Kling Avatar / OmniHuman)
//   render    the avatar provider's finished video is saved as the final render
//
// Jobs run durably in Cloudflare Workflows; progress and cost are persisted to
// D1 so the UI can poll across Worker restarts.

import { briefStore, jobStore, personaStore, renderStore } from "./ad-db";
import {
  AD_MODELS,
  TTS_CHARS_PER_SECOND,
  avatarModelFor,
  estimateAvatarUsd,
  estimateImageUsd,
  estimateTtsUsd,
  ttsModelFor
} from "./ad-models";
import { extractMediaUrl, runModel } from "./fal";
import { downloadToBucket } from "./media";
import { buildEditPrompt, personaImageInputUrl } from "./persona-service";
import { cloudflareEnv } from "./cloudflare";

export async function startGenerationJob({ briefId, personaId, options = {} }, bindings) {
  const env = cloudflareEnv(bindings);
  const brief = await briefStore.get(briefId, env);
  if (!brief) throw new Error("Brief not found.");
  const persona = await personaStore.get(personaId || brief.defaultPersonaId, env);
  if (!persona) throw new Error("Pick a persona (none set on the brief).");
  if (!persona.canonicalImage) throw new Error(`Persona "${persona.name}" has no canonical image yet.`);
  if (!effectiveSegments(brief).length) throw new Error("Brief has no script segments.");

  const job = await jobStore.create({
    briefId: brief.id,
    briefTitle: brief.title,
    personaId: persona.id,
    personaName: persona.name,
    label: String(options.label || "").trim(),
    options: {
      tts: options.tts === "elevenlabs" ? "elevenlabs" : persona.voiceProvider || "minimax",
      avatar: options.avatar === "quality" ? "quality" : "standard"
    },
    status: "queued",
    stage: "queued",
    stages: {},
    costUsd: 0,
    error: "",
    artifacts: {},
    renderId: ""
  }, env);

  await env.GENERATION_WORKFLOW.create({ id: `ad-${job.id}`, params: { jobId: job.id } });
  return job;
}

export async function runJob(jobId, bindings) {
  const env = cloudflareEnv(bindings);
  try {
    const job = await jobStore.get(jobId, env);
    if (!job) throw new Error("Generation job not found.");
    const brief = await briefStore.get(job.briefId, env);
    const persona = await personaStore.get(job.personaId, env);
    if (!brief || !persona) throw new Error("Brief or persona disappeared before the job started.");
    await jobStore.update(jobId, { status: "running" }, env);

    const segments = effectiveSegments(brief);
    const scriptText = segments.map(segment => segment.text).join(" ").replace(/\s+/g, " ").trim();
    const estimatedSeconds = Math.max(1, scriptText.length / TTS_CHARS_PER_SECOND);

    // ---- Stage 1: TTS -------------------------------------------------
    const ttsModel = ttsModelFor((await jobStore.get(jobId, env)).options.tts);
    await setStage(jobId, "tts", { status: "running", model: ttsModel.id }, env);
    const ttsInput = buildTtsInput(ttsModel, scriptText, persona);
    const tts = await runModel(ttsModel.id, ttsInput, stageProgress(jobId, "tts", env));
    const audioRemoteUrl = extractMediaUrl(tts.result, "audio");
    if (!audioRemoteUrl) throw new Error("TTS returned no audio URL.");
    const audio = await downloadToBucket(audioRemoteUrl, "audio", `job-${jobId.slice(0, 8)}-voice`, env);
    const ttsCost = estimateTtsUsd(scriptText, ttsModel);
    await setStage(jobId, "tts", {
      status: "done",
      costUsd: round4(ttsCost),
      output: audio.url,
      seconds: round2(estimatedSeconds),
      note: "Duration estimated from script length.",
      chars: scriptText.length
    }, env);

    // ---- Stage 2: scene frame -----------------------------------------
    let frameInputUrl;
    if (brief.script.scenePrompt) {
      await setStage(jobId, "frame", { status: "running", model: AD_MODELS.personaEdit.id }, env);
      const edit = await runModel(
        AD_MODELS.personaEdit.id,
        {
          prompt: buildEditPrompt(persona, brief.script.scenePrompt),
          image_urls: [await personaImageInputUrl(persona, persona.canonicalImage, env)],
          image_size: { width: 1080, height: 1920 }
        },
        stageProgress(jobId, "frame", env)
      );
      const frameRemote = extractMediaUrl(edit.result, "image");
      if (!frameRemote) throw new Error("Scene frame generation returned no image.");
      const frame = await downloadToBucket(frameRemote, "frames", `job-${jobId.slice(0, 8)}-frame`, env);
      frameInputUrl = frameRemote;
      await setStage(jobId, "frame", { status: "done", costUsd: estimateImageUsd(1), output: frame.url }, env);
    } else {
      frameInputUrl = await personaImageInputUrl(persona, persona.canonicalImage, env);
      await setStage(jobId, "frame", { status: "skipped", costUsd: 0, note: "Using canonical portrait." }, env);
    }

    // ---- Stage 3: avatar ----------------------------------------------
    const avatarModel = avatarModelFor((await jobStore.get(jobId, env)).options.avatar);
    if (avatarModel.maxAudioSeconds && estimatedSeconds > avatarModel.maxAudioSeconds) {
      throw new Error(
        `Script is approximately ${Math.round(estimatedSeconds)}s but ${avatarModel.id} caps at ${avatarModel.maxAudioSeconds}s. ` +
          "Shorten the script or switch avatar model."
      );
    }
    await setStage(jobId, "avatar", { status: "running", model: avatarModel.id }, env);
    const avatar = await runModel(
      avatarModel.id,
      buildAvatarInput(avatarModel, frameInputUrl, audioRemoteUrl),
      { ...stageProgress(jobId, "avatar", env), timeoutMs: 30 * 60 * 1000 }
    );
    const avatarRemote = extractMediaUrl(avatar.result, "video");
    if (!avatarRemote) throw new Error("Avatar generation returned no video URL.");
    const avatarRender = await downloadToBucket(avatarRemote, "renders", `ad-${jobId.slice(0, 8)}`, env);
    const avatarCost = estimateAvatarUsd(estimatedSeconds, avatarModel);
    await setStage(jobId, "avatar", { status: "done", costUsd: round4(avatarCost), output: avatarRender.url }, env);

    // No local media processing: the provider's talking-head video is the
    // downloadable render. Brief b-roll notes remain stored but are not
    // composited into the video.
    const timings = allocateTimings(segments, estimatedSeconds);

    const totalCost = sumStageCosts(await jobStore.get(jobId, env));
    const currentJob = await jobStore.get(jobId, env);
    const render = await renderStore.create({
      jobId,
      briefId: brief.id,
      briefTitle: brief.title,
      personaId: persona.id,
      personaName: persona.name,
      label: currentJob.label,
      file: { url: avatarRender.url, fileName: avatarRender.fileName },
      durationSeconds: round2(estimatedSeconds),
      costUsd: round4(totalCost),
      timings,
      reviewStatus: "pending"
    }, env);
    await jobStore.update(jobId, {
      status: "completed",
      stage: "completed",
      costUsd: round4(totalCost),
      renderId: render.id,
      artifacts: { audio: audio.url, avatarClip: avatarRender.url, render: render.file.url }
    }, env);
  } catch (error) {
    const message = error instanceof Error ? error.message : "Generation failed.";
    await jobStore.update(jobId, existing => ({
      status: "failed",
      error: message,
      costUsd: round4(sumStageCosts(existing))
    }), env);
    throw error;
  }
}

// The hook is usually the first spoken line. If the brief keeps it as a
// separate field and the segments don't start with it, speak it first.
export function effectiveSegments(brief) {
  const segments = (brief?.script?.segments || []).filter(segment => String(segment.text || "").trim());
  const hook = String(brief?.script?.hook || "").trim();
  if (!hook) return segments;
  const first = String(segments[0]?.text || "").toLowerCase().slice(0, 24);
  if (first && hook.toLowerCase().startsWith(first.slice(0, 12))) return segments;
  return [{ id: "hook", text: hook, broll: null }, ...segments];
}

// Segment boundaries are retained as render metadata. Without media probing,
// both the total duration and beat boundaries are script-length estimates.
export function allocateTimings(segments, totalSeconds) {
  const totalChars = segments.reduce((sum, segment) => sum + Math.max(1, segment.text.length), 0);
  let cursor = 0;
  return segments.map(segment => {
    const duration = (Math.max(1, segment.text.length) / totalChars) * totalSeconds;
    const start = cursor;
    cursor += duration;
    return { id: segment.id, start: round2(start), end: round2(cursor), text: segment.text };
  });
}

function buildTtsInput(model, text, persona) {
  if (model === undefined) throw new Error("TTS model missing.");
  if (model.id.includes("elevenlabs")) {
    return { text, voice: persona.voiceId || model.defaultVoiceId };
  }
  return {
    text,
    voice_setting: {
      voice_id: persona.voiceId || model.defaultVoiceId,
      speed: 1,
      vol: 1,
      pitch: 0
    }
  };
}

function buildAvatarInput(model, imageUrl, audioUrl) {
  const input = { image_url: imageUrl, audio_url: audioUrl };
  if (model.id.includes("kling-video")) {
    input.prompt = "Person talking naturally to the camera with subtle hand gestures, casual selfie video energy.";
  }
  return input;
}

function setStage(jobId, stage, patch, bindings) {
  return jobStore.update(jobId, existing => ({
    stage,
    stages: { ...existing.stages, [stage]: { ...(existing.stages?.[stage] || {}), ...patch } }
  }), bindings);
}

function stageProgress(jobId, stage, bindings) {
  return {
    onUpdate: update =>
      setStage(jobId, stage, { queueStatus: update.status, queuePosition: update.queuePosition ?? null }, bindings)
  };
}

function sumStageCosts(job) {
  return Object.values(job?.stages || {}).reduce((sum, stage) => sum + (Number(stage?.costUsd) || 0), 0);
}

const round2 = value => Math.round(value * 100) / 100;
const round4 = value => Math.round(value * 10000) / 10000;
