"use client";

import { useCallback, useEffect, useMemo, useRef, useState } from "react";
import AgentPanel from "./agent-panel";

const EMPTY_PERSONA_FORM = {
  name: "",
  description: "",
  identityPrompt: "",
  voiceProvider: "minimax",
  voiceId: "",
  portraitPrompt: "",
  imageUrl: ""
};

const STAGE_ORDER = ["tts", "frame", "avatar"];

async function api(path, options = {}) {
  const response = await fetch(path, {
    ...options,
    headers: options.body && !(options.body instanceof FormData) ? { "Content-Type": "application/json" } : undefined
  });
  const data = await response.json().catch(() => ({}));
  if (!response.ok || data?.ok === false) {
    throw new Error(data?.error || `Request failed (${response.status})`);
  }
  return data;
}

export default function AdStudioPage() {
  const [view, setView] = useState("briefs");
  const [personas, setPersonas] = useState([]);
  const [briefs, setBriefs] = useState([]);
  const [jobs, setJobs] = useState([]);
  const [renders, setRenders] = useState([]);
  const [selectedBriefId, setSelectedBriefId] = useState("");
  const [draft, setDraft] = useState(null);
  const [personaForm, setPersonaForm] = useState(EMPTY_PERSONA_FORM);
  const [importForm, setImportForm] = useState({ url: "", competitorName: "", notes: "" });
  const [generateForm, setGenerateForm] = useState({ personaId: "", avatar: "standard", tts: "", label: "" });
  const [busy, setBusy] = useState("");
  const [toast, setToast] = useState("");
  const fileInputRef = useRef(null);
  const toastTimer = useRef(null);

  const notify = useCallback(message => {
    setToast(message);
    window.clearTimeout(toastTimer.current);
    toastTimer.current = window.setTimeout(() => setToast(""), 3600);
  }, []);

  const refreshAll = useCallback(async () => {
    const [p, b, j, r] = await Promise.allSettled([
      api("/api/personas"),
      api("/api/briefs"),
      api("/api/generation-jobs"),
      api("/api/renders")
    ]);
    if (p.status === "fulfilled") setPersonas(p.value.personas || []);
    if (b.status === "fulfilled") setBriefs(b.value.briefs || []);
    if (j.status === "fulfilled") setJobs(j.value.jobs || []);
    if (r.status === "fulfilled") setRenders(r.value.renders || []);
    const failed = [p, b, j, r].find(result => result.status === "rejected");
    if (failed) throw new Error(failed.reason?.message || "Some data failed to load.");
  }, []);

  useEffect(() => {
    refreshAll().catch(error => notify(error.message));
  }, [refreshAll, notify]);

  const hasActiveJobs = jobs.some(job => job.status === "queued" || job.status === "running");
  useEffect(() => {
    if (!hasActiveJobs) return undefined;
    const interval = window.setInterval(() => {
      Promise.all([api("/api/generation-jobs"), api("/api/renders")])
        .then(([j, r]) => {
          setJobs(j.jobs || []);
          setRenders(r.renders || []);
        })
        .catch(() => {});
    }, 4000);
    return () => window.clearInterval(interval);
  }, [hasActiveJobs]);

  const selectedBrief = useMemo(
    () => briefs.find(brief => brief.id === selectedBriefId) || null,
    [briefs, selectedBriefId]
  );

  useEffect(() => {
    setDraft(selectedBrief ? JSON.parse(JSON.stringify(selectedBrief)) : null);
    if (selectedBrief?.defaultPersonaId) {
      setGenerateForm(form => ({ ...form, personaId: selectedBrief.defaultPersonaId }));
    }
  }, [selectedBrief]);

  const handleAgentActions = useCallback(
    actions => {
      refreshAll().catch(() => {});
      const briefAction = actions.find(action => action.briefId);
      const jobAction = actions.find(action => action.jobId);
      if (jobAction) setView("jobs");
      else if (briefAction) {
        setSelectedBriefId(briefAction.briefId);
        setView("briefs");
      }
    },
    [refreshAll]
  );

  async function withBusy(key, work) {
    setBusy(key);
    try {
      await work();
    } catch (error) {
      notify(error.message);
    } finally {
      setBusy("");
    }
  }

  function createPersona() {
    if (!personaForm.name.trim()) return notify("Persona needs a name.");
    withBusy("persona-create", async () => {
      await api("/api/personas", { method: "POST", body: JSON.stringify(personaForm) });
      setPersonaForm(EMPTY_PERSONA_FORM);
      await refreshAll();
      notify("Persona created.");
    });
  }

  function buildReferencePack(personaId) {
    withBusy(`refpack-${personaId}`, async () => {
      await api(`/api/personas/${personaId}/reference-pack`, { method: "POST", body: JSON.stringify({}) });
      await refreshAll();
      notify("Reference pack generated.");
    });
  }

  function deletePersona(personaId) {
    withBusy(`persona-delete-${personaId}`, async () => {
      await api(`/api/personas/${personaId}`, { method: "DELETE" });
      await refreshAll();
    });
  }

  function importAd(file) {
    withBusy("import", async () => {
      let result;
      if (file) {
        const form = new FormData();
        form.append("file", file);
        form.append("competitorName", importForm.competitorName);
        form.append("notes", importForm.notes);
        form.append("sourceUrl", importForm.url);
        result = await api("/api/analyze-ad", { method: "POST", body: form });
      } else {
        if (!importForm.url.trim()) return notify("Paste an ad video URL or choose a file.");
        result = await api("/api/analyze-ad", { method: "POST", body: JSON.stringify(importForm) });
      }
      await refreshAll();
      setSelectedBriefId(result.brief.id);
      notify(result.analysisError ? `Imported without analysis: ${result.analysisError}` : "Ad analyzed into a brief.");
    });
  }

  function saveDraft(quiet) {
    if (!draft) return Promise.resolve();
    return withBusy(quiet ? "" : "brief-save", async () => {
      await api(`/api/briefs/${draft.id}`, {
        method: "PATCH",
        body: JSON.stringify({
          title: draft.title,
          status: draft.status,
          caption: draft.caption,
          defaultPersonaId: draft.defaultPersonaId,
          script: draft.script
        })
      });
      await refreshAll();
      if (!quiet) notify("Brief saved.");
    });
  }

  function deleteBrief(briefId) {
    withBusy(`brief-delete-${briefId}`, async () => {
      await api(`/api/briefs/${briefId}`, { method: "DELETE" });
      if (selectedBriefId === briefId) setSelectedBriefId("");
      await refreshAll();
    });
  }

  function generateAd() {
    if (!draft) return;
    if (!generateForm.personaId) return notify("Pick a persona first.");
    withBusy("generate", async () => {
      await api(`/api/briefs/${draft.id}`, {
        method: "PATCH",
        body: JSON.stringify({
          title: draft.title,
          status: draft.status,
          caption: draft.caption,
          defaultPersonaId: draft.defaultPersonaId,
          script: draft.script
        })
      });
      await api("/api/generate-ad", {
        method: "POST",
        body: JSON.stringify({
          briefId: draft.id,
          personaId: generateForm.personaId,
          options: { avatar: generateForm.avatar, tts: generateForm.tts || undefined, label: generateForm.label }
        })
      });
      await refreshAll();
      setView("jobs");
      notify("Render started — follow it in Jobs & renders.");
    });
  }

  function setRenderStatus(renderId, reviewStatus) {
    withBusy(`render-${renderId}`, async () => {
      await api(`/api/renders/${renderId}`, { method: "PATCH", body: JSON.stringify({ reviewStatus }) });
      const r = await api("/api/renders");
      setRenders(r.renders || []);
    });
  }

  function updateSegment(index, patch) {
    setDraft(current => {
      const next = JSON.parse(JSON.stringify(current));
      next.script.segments[index] = { ...next.script.segments[index], ...patch };
      return next;
    });
  }

  function moveSegment(index, delta) {
    setDraft(current => {
      const next = JSON.parse(JSON.stringify(current));
      const target = index + delta;
      if (target < 0 || target >= next.script.segments.length) return current;
      const [segment] = next.script.segments.splice(index, 1);
      next.script.segments.splice(target, 0, segment);
      return next;
    });
  }

  const spend = renders.reduce((sum, render) => sum + (Number(render.costUsd) || 0), 0);

  return (
    <main className="appShell adStudio">
      <header className="topbar">
        <section className="titleBlock">
          <h1>
            Ad Studio<em>.</em>
          </h1>
          <p className="subtitle">
            Describe what you need to the Studio Agent — personas, scripts, and renders — or work the panels directly.
          </p>
          <div className="toolSwitch" aria-label="Ad studio sections">
            {[
              ["personas", `Personas (${personas.length})`],
              ["briefs", `Briefs (${briefs.length})`],
              ["jobs", `Jobs & renders (${renders.length})`]
            ].map(([section, label]) => (
              <button
                key={section}
                type="button"
                className={`switchButton${view === section ? " active" : ""}`}
                onClick={() => setView(section)}
              >
                {label}
              </button>
            ))}
          </div>
        </section>
        <section className="stats" aria-label="Studio stats">
          <div className="stat">
            <strong>${spend.toFixed(2)}</strong>
            <span>lifetime spend</span>
          </div>
          <div className="stat">
            <strong>{renders.length}</strong>
            <span>ads rendered</span>
          </div>
        </section>
      </header>

      {toast ? <div className="adsToast">{toast}</div> : null}

      <section className="adsBody">
        <div className="adsMain">
          {view === "personas" ? (
            <div className="viewPersonas">
              <div className="viewIntro">
                <h2 className="viewTitle">Personas</h2>
                <p className="viewHint">
                  Each persona is one canonical face reused across every ad — that’s what keeps a campaign coherent.
                  Ask the agent for a new creator, or use manual controls below.
                </p>
              </div>

              {personas.length === 0 ? (
                <div className="bigEmpty">
                  <h3>No personas yet</h3>
                  <p>Ask the agent: “Create a persona: a tired new dad in his mid-30s.”</p>
                </div>
              ) : (
                <div className="personaList">
                  {personas.map(persona => (
                    <article key={persona.id} className="personaCard">
                      {persona.canonicalImage ? (
                        <img src={persona.canonicalImage.url} alt={persona.name} />
                      ) : (
                        <div className="personaPlaceholder">No portrait</div>
                      )}
                      <div className="personaBody">
                        <h3>{persona.name}</h3>
                        <p className="cardMetaLine">
                          {persona.voiceProvider} · {persona.voiceId || "default voice"}
                        </p>
                        {persona.description ? <p className="personaDescription">{persona.description}</p> : null}
                        {persona.referencePack?.length ? (
                          <div className="refPack">
                            {persona.referencePack.slice(-6).map(reference => (
                              <img key={reference.fileName} src={reference.url} alt={reference.prompt} title={reference.prompt} />
                            ))}
                          </div>
                        ) : null}
                        <div className="rowWrap">
                          <button
                            type="button"
                            className="softButton"
                            disabled={busy === `refpack-${persona.id}` || !persona.canonicalImage}
                            onClick={() => buildReferencePack(persona.id)}
                          >
                            {busy === `refpack-${persona.id}` ? "Generating…" : "Reference pack (~$0.18)"}
                          </button>
                          <button type="button" className="ghostDanger" onClick={() => deletePersona(persona.id)}>
                            Delete
                          </button>
                        </div>
                      </div>
                    </article>
                  ))}
                </div>
              )}

              <details className="manualDetails">
                <summary>Manual controls — create a persona by hand</summary>
                <div className="manualGrid">
                  <label className="adsField">
                    <span>Name</span>
                    <input
                      value={personaForm.name}
                      onChange={event => setPersonaForm({ ...personaForm, name: event.target.value })}
                      placeholder="Mia — tired new mom"
                    />
                  </label>
                  <label className="adsField">
                    <span>Voice</span>
                    <select
                      value={personaForm.voiceProvider}
                      onChange={event => setPersonaForm({ ...personaForm, voiceProvider: event.target.value })}
                    >
                      <option value="minimax">MiniMax (budget)</option>
                      <option value="elevenlabs">ElevenLabs (quality)</option>
                    </select>
                  </label>
                  <label className="adsField spanTwo">
                    <span>Visual description (drives the portrait)</span>
                    <textarea
                      rows={2}
                      value={personaForm.description}
                      onChange={event => setPersonaForm({ ...personaForm, description: event.target.value })}
                      placeholder="woman in her early 30s, warm friendly face, light freckles, shoulder-length brown hair"
                    />
                  </label>
                  <label className="adsField spanTwo">
                    <span>Identity prompt (locked details reused in every edit)</span>
                    <input
                      value={personaForm.identityPrompt}
                      onChange={event => setPersonaForm({ ...personaForm, identityPrompt: event.target.value })}
                      placeholder="light freckles, shoulder-length brown hair"
                    />
                  </label>
                  <label className="adsField spanTwo">
                    <span>Existing image URL (skips portrait generation)</span>
                    <input
                      value={personaForm.imageUrl}
                      onChange={event => setPersonaForm({ ...personaForm, imageUrl: event.target.value })}
                      placeholder="https://…"
                    />
                  </label>
                  <button
                    className="honeyButton"
                    type="button"
                    disabled={busy === "persona-create"}
                    onClick={createPersona}
                  >
                    {busy === "persona-create" ? "Creating…" : "Create persona (~$0.03)"}
                  </button>
                </div>
              </details>
            </div>
          ) : null}

          {view === "briefs" ? (
            <div className="viewBriefs">
              <div className="briefRail">
                <div className="importCard">
                  <h2 className="viewTitle small">Import a competitor ad</h2>
                  <p className="viewHint">Drop a competitor ad and the analyzer breaks its structure into an editable brief.</p>
                  <label className="adsField">
                    <span>Ad video URL</span>
                    <input
                      value={importForm.url}
                      onChange={event => setImportForm({ ...importForm, url: event.target.value })}
                      placeholder="https://…/ad.mp4"
                    />
                  </label>
                  <label className="adsField">
                    <span>Competitor</span>
                    <input
                      value={importForm.competitorName}
                      onChange={event => setImportForm({ ...importForm, competitorName: event.target.value })}
                      placeholder="Sleep Cycle"
                    />
                  </label>
                  <div className="rowWrap">
                    <button className="honeyButton" type="button" disabled={busy === "import"} onClick={() => importAd(null)}>
                      {busy === "import" ? "Analyzing…" : "Analyze URL"}
                    </button>
                    <button type="button" className="softButton" disabled={busy === "import"} onClick={() => fileInputRef.current?.click()}>
                      Upload file…
                    </button>
                    <input
                      ref={fileInputRef}
                      type="file"
                      accept="video/*"
                      hidden
                      onChange={event => {
                        const file = event.target.files?.[0];
                        event.target.value = "";
                        if (file) importAd(file);
                      }}
                    />
                  </div>
                </div>

                <div className="briefList">
                  {briefs.length === 0 ? (
                    <div className="bigEmpty slim">
                      <p>No briefs yet — ask the agent to draft one, or analyze a competitor ad.</p>
                    </div>
                  ) : (
                    briefs.map(brief => (
                      <button
                        key={brief.id}
                        type="button"
                        className={`briefItem${brief.id === selectedBriefId ? " active" : ""}`}
                        onClick={() => setSelectedBriefId(brief.id)}
                      >
                        <strong>{brief.title}</strong>
                        <span>
                          {brief.status} · {brief.script?.segments?.length || 0} beats
                          {brief.estimate ? ` · ~$${brief.estimate.total.toFixed(2)} / ~${brief.estimate.estimatedSeconds}s` : ""}
                        </span>
                      </button>
                    ))
                  )}
                </div>
              </div>

              <div className="briefEditor">
                {!draft ? (
                  <div className="bigEmpty">
                    <h3>Pick a brief</h3>
                    <p>Select one from the list — or ask the agent to draft one.</p>
                  </div>
                ) : (
                  <>
                    <div className="rowWrap spread">
                      <input
                        className="briefTitle"
                        value={draft.title}
                        onChange={event => setDraft({ ...draft, title: event.target.value })}
                      />
                      <select value={draft.status} onChange={event => setDraft({ ...draft, status: event.target.value })}>
                        <option value="draft">draft</option>
                        <option value="ready">ready</option>
                        <option value="archived">archived</option>
                      </select>
                    </div>

                    {draft.source?.file?.url ? (
                      <details className="adsSource">
                        <summary>
                          Source ad{draft.source.competitorName ? ` — ${draft.source.competitorName}` : ""}
                          {draft.analysis?.whyItWorks ? " · analysis attached" : ""}
                        </summary>
                        <video src={draft.source.file.url} controls playsInline />
                        {draft.analysis?.whyItWorks ? <p className="viewHint">{draft.analysis.whyItWorks}</p> : null}
                        {draft.analysis?.formatNotes ? <p className="viewHint">{draft.analysis.formatNotes}</p> : null}
                      </details>
                    ) : null}

                    <label className="adsField">
                      <span>Hook — the first spoken line</span>
                      <input
                        value={draft.script.hook}
                        onChange={event => setDraft({ ...draft, script: { ...draft.script, hook: event.target.value } })}
                      />
                    </label>
                    <label className="adsField">
                      <span>Scene — where your persona films this</span>
                      <input
                        value={draft.script.scenePrompt}
                        onChange={event =>
                          setDraft({ ...draft, script: { ...draft.script, scenePrompt: event.target.value } })
                        }
                        placeholder="sitting up in bed at night, dim lamp light, cozy hoodie"
                      />
                    </label>

                    <h3 className="beatsHead">Beats</h3>
                    {draft.script.segments.map((segment, index) => (
                      <div key={segment.id || index} className="segmentRow">
                        <span className="beatNumber">{index + 1}</span>
                        <textarea
                          rows={2}
                          value={segment.text}
                          onChange={event => updateSegment(index, { text: event.target.value })}
                          placeholder="Spoken line…"
                        />
                        <div className="segmentControls">
                          <div className="segmentButtons">
                            <button type="button" onClick={() => moveSegment(index, -1)} aria-label="Move up">↑</button>
                            <button type="button" onClick={() => moveSegment(index, 1)} aria-label="Move down">↓</button>
                            <button
                              type="button"
                              className="ghostDanger"
                              aria-label="Delete beat"
                              onClick={() =>
                                setDraft(current => {
                                  const next = JSON.parse(JSON.stringify(current));
                                  next.script.segments.splice(index, 1);
                                  return next;
                                })
                              }
                            >
                              ✕
                            </button>
                          </div>
                        </div>
                      </div>
                    ))}
                    <div className="rowWrap">
                      <button
                        type="button"
                        className="softButton"
                        onClick={() =>
                          setDraft(current => {
                            const next = JSON.parse(JSON.stringify(current));
                            next.script.segments.push({ text: "", broll: null });
                            return next;
                          })
                        }
                      >
                        + Beat
                      </button>
                    </div>

                    <label className="adsField">
                      <span>CTA</span>
                      <input
                        value={draft.script.cta}
                        onChange={event => setDraft({ ...draft, script: { ...draft.script, cta: event.target.value } })}
                      />
                    </label>
                    <label className="adsField">
                      <span>Caption</span>
                      <textarea
                        rows={2}
                        value={draft.caption}
                        onChange={event => setDraft({ ...draft, caption: event.target.value })}
                      />
                    </label>

                    <div className="generateBox">
                      <div className="rowWrap">
                        <label className="adsField">
                          <span>Persona</span>
                          <select
                            value={generateForm.personaId}
                            onChange={event => {
                              setGenerateForm({ ...generateForm, personaId: event.target.value });
                              setDraft({ ...draft, defaultPersonaId: event.target.value });
                            }}
                          >
                            <option value="">Pick…</option>
                            {personas.map(persona => (
                              <option key={persona.id} value={persona.id}>
                                {persona.name}
                              </option>
                            ))}
                          </select>
                        </label>
                        <label className="adsField">
                          <span>Avatar model</span>
                          <select
                            value={generateForm.avatar}
                            onChange={event => setGenerateForm({ ...generateForm, avatar: event.target.value })}
                          >
                            <option value="standard">Kling std — $0.056/s</option>
                            <option value="quality">OmniHuman — $0.14/s (≤30s)</option>
                          </select>
                        </label>
                        <label className="adsField">
                          <span>Variant label</span>
                          <input
                            value={generateForm.label}
                            onChange={event => setGenerateForm({ ...generateForm, label: event.target.value })}
                            placeholder="hook-a"
                          />
                        </label>
                      </div>
                      <div className="rowWrap spread">
                        <span className="viewHint">
                          {draft.estimate
                            ? `~${draft.estimate.estimatedSeconds}s · ~$${draft.estimate.total.toFixed(2)} (voice $${draft.estimate.tts.toFixed(2)} + avatar $${draft.estimate.avatar.toFixed(2)})`
                            : ""}
                        </span>
                        <div className="rowWrap">
                          <button type="button" className="softButton" disabled={busy === "brief-save"} onClick={() => saveDraft(false)}>
                            {busy === "brief-save" ? "Saving…" : "Save"}
                          </button>
                          <button className="honeyButton" type="button" disabled={busy === "generate"} onClick={generateAd}>
                            {busy === "generate" ? "Starting…" : "Generate ad"}
                          </button>
                          <button type="button" className="ghostDanger" onClick={() => deleteBrief(draft.id)}>
                            Delete
                          </button>
                        </div>
                      </div>
                    </div>
                  </>
                )}
              </div>
            </div>
          ) : null}

          {view === "jobs" ? (
            <div className="viewJobs">
              <div className="jobsRail">
                <h2 className="viewTitle small">Jobs</h2>
                {jobs.length === 0 ? (
                  <div className="bigEmpty slim">
                    <p>Nothing rendering — generate an ad from a brief, or ask the agent.</p>
                  </div>
                ) : null}
                {jobs.map(job => (
                  <article key={job.id} className={`jobCard status-${job.status}`}>
                    <div className="rowWrap spread">
                      <strong className="jobTitle">
                        {job.briefTitle} · {job.personaName}
                        {job.label ? ` · ${job.label}` : ""}
                      </strong>
                      <span className={`jobStatus status-${job.status}`}>{job.status}</span>
                    </div>
                    <div className="stageChips">
                      {STAGE_ORDER.map(stage => {
                        const info = job.stages?.[stage];
                        const state = info?.status || "pending";
                        return (
                          <span key={stage} className={`stageChip stage-${state}`} title={info?.note || info?.model || ""}>
                            {stage}
                            {info?.costUsd ? ` $${Number(info.costUsd).toFixed(2)}` : ""}
                          </span>
                        );
                      })}
                    </div>
                    {job.error ? <p className="jobError">{job.error}</p> : null}
                    <p className="cardMetaLine">
                      {job.costUsd ? `$${Number(job.costUsd).toFixed(2)} · ` : ""}
                      {new Date(job.createdAt).toLocaleString()}
                    </p>
                  </article>
                ))}
              </div>

              <div className="rendersPane">
                <h2 className="viewTitle small">Renders</h2>
                {renders.length === 0 ? (
                  <div className="bigEmpty slim">
                    <p>Finished ads land here.</p>
                  </div>
                ) : null}
                <div className="renderGrid">
                  {renders.map(render => (
                    <article key={render.id} className="renderCard">
                      <video src={render.file.url} controls playsInline preload="metadata" />
                      <div className="renderBody">
                        <strong>
                          {render.briefTitle}
                          {render.label ? ` · ${render.label}` : ""}
                        </strong>
                        <span className="cardMetaLine">
                          {render.personaName} · {render.durationSeconds}s · ${Number(render.costUsd).toFixed(2)}
                        </span>
                        <div className="rowWrap">
                          <button
                            type="button"
                            className={render.reviewStatus === "approved" ? "approvedButton" : "softButton"}
                            onClick={() => setRenderStatus(render.id, "approved")}
                          >
                            Approve
                          </button>
                          <button
                            type="button"
                            className={render.reviewStatus === "rejected" ? "ghostDanger active" : "softButton"}
                            onClick={() => setRenderStatus(render.id, "rejected")}
                          >
                            Reject
                          </button>
                          <a className="downloadLink" href={render.file.url} download={render.file.fileName}>
                            ↓ Download
                          </a>
                        </div>
                      </div>
                    </article>
                  ))}
                </div>
              </div>
            </div>
          ) : null}
        </div>

        <AgentPanel onAction={handleAgentActions} />
      </section>

      <style>{adStudioCss}</style>
    </main>
  );
}

const adStudioCss = `
/* ---------- shell ---------- */
.adStudio .topbar h1 em { font-family: var(--font-display); font-style: italic; font-weight: 400; color: var(--accent); }
.adStudio .statLink { text-decoration: none; color: inherit; display: block; }
.adStudio .statLink:hover { border-color: var(--ink); }
.adsToast { position: fixed; top: calc(var(--nav-h) + 12px); right: 16px; z-index: 60; background: var(--ink); color: #fff; padding: 11px 15px; border-radius: 10px; box-shadow: 0 14px 30px rgba(19,20,23,.28); max-width: 420px; font-size: 13px; animation: fadeUp .22s ease both; }
.adsBody { display: grid; grid-template-columns: minmax(0, 1fr) 384px; min-height: 0; }
.adsMain { min-width: 0; padding: 22px 24px 60px; overflow-y: auto; }

/* ---------- shared ---------- */
.viewTitle { font-size: 21px; font-weight: 640; letter-spacing: -0.02em; }
.viewTitle.small { font-size: 15.5px; }
.viewIntro { margin-bottom: 18px; display: grid; gap: 6px; max-width: 640px; }
.viewHint { color: var(--muted); font-size: 12.5px; line-height: 1.5; }
.rowWrap { display: flex; gap: 8px; flex-wrap: wrap; align-items: center; }
.rowWrap.spread { justify-content: space-between; }
.adsField { display: grid; gap: 5px; font-size: 12px; color: var(--muted); font-weight: 600; min-width: 0; }
.adsField input, .adsField select, .adsField textarea, .briefTitle { border: 1px solid var(--line-strong); border-radius: 9px; padding: 9px 11px; background: var(--surface); color: var(--ink); width: 100%; font-weight: 450; }
.adStudio button { border: 1px solid var(--line-strong); background: var(--surface); color: var(--ink); border-radius: 9px; padding: 8px 13px; font-size: 13px; font-weight: 600; transition: border-color 120ms ease, background 120ms ease, transform 120ms ease; }
.adStudio button:hover:not(:disabled) { border-color: var(--ink); }
.adStudio button:active:not(:disabled) { transform: scale(.985); }
.adStudio button:disabled { opacity: .55; cursor: default; }
.honeyButton { background: var(--ink) !important; border-color: var(--ink) !important; color: #fff !important; }
.honeyButton:hover:not(:disabled) { background: #2a2c33 !important; }
.softButton { background: var(--surface-soft) !important; }
.ghostDanger { color: var(--coral) !important; border-color: rgba(217,106,87,.45) !important; background: transparent !important; }
.ghostDanger.active { background: var(--coral) !important; color: #fff !important; }
.approvedButton { background: var(--accent) !important; border-color: var(--accent) !important; color: #fff !important; }
.downloadLink { font-size: 13px; color: var(--accent); font-weight: 650; text-decoration: none; align-self: center; }
.cardMetaLine { color: var(--muted); font-size: 11.5px; font-family: var(--font-mono); }

.bigEmpty { display: grid; justify-items: center; gap: 7px; text-align: center; padding: 48px 20px; border: 1px dashed var(--line-strong); border-radius: 14px; background: var(--surface); color: var(--muted); animation: fadeUp .28s ease both; }
.bigEmpty h3 { color: var(--ink); font-size: 16.5px; font-weight: 640; letter-spacing: -0.01em; }
.bigEmpty p { font-size: 13px; max-width: 340px; line-height: 1.5; }
.bigEmpty.slim { padding: 26px 16px; }

.manualDetails { margin-top: 26px; border: 1px solid var(--line); border-radius: 12px; background: var(--surface); overflow: hidden; }
.manualDetails summary { cursor: pointer; padding: 12px 15px; font-size: 13px; font-weight: 600; color: var(--muted); user-select: none; }
.manualDetails summary:hover { color: var(--ink); }
.manualDetails[open] summary { border-bottom: 1px solid var(--line); }
.manualGrid { padding: 16px; display: grid; grid-template-columns: 1fr 1fr; gap: 12px; align-items: end; }
.manualGrid .spanTwo { grid-column: span 2; }

/* ---------- personas ---------- */
.personaList { display: grid; gap: 14px; grid-template-columns: repeat(auto-fill, minmax(240px, 1fr)); }
.personaCard { border: 1px solid var(--line); border-radius: 14px; overflow: hidden; background: var(--surface); display: grid; transition: border-color 140ms ease, box-shadow 140ms ease; animation: fadeUp .3s ease both; }
.personaCard:hover { border-color: var(--ink); box-shadow: var(--shadow); }
.personaCard > img { width: 100%; aspect-ratio: 9/12; object-fit: cover; }
.personaPlaceholder { aspect-ratio: 9/12; display: grid; place-items: center; background: var(--surface-soft); color: var(--muted); }
.personaBody { padding: 13px 14px 14px; display: grid; gap: 8px; }
.personaBody h3 { font-size: 16px; font-weight: 640; letter-spacing: -0.01em; }
.personaDescription { font-size: 12.5px; color: var(--muted); line-height: 1.45; }
.refPack { display: flex; gap: 5px; overflow-x: auto; padding-bottom: 2px; }
.refPack img { width: 46px; height: 68px; object-fit: cover; border-radius: 7px; border: 1px solid var(--line); transition: transform 140ms ease; }
.refPack img:hover { transform: scale(1.55); border-color: var(--ink); }

/* ---------- briefs ---------- */
.viewBriefs { display: grid; grid-template-columns: 296px minmax(0, 1fr); gap: 16px; align-items: start; }
.briefRail { display: grid; gap: 14px; }
.importCard { border: 1px solid var(--line); border-radius: 12px; background: var(--surface); padding: 15px; display: grid; gap: 10px; animation: fadeUp .26s ease both; }
.briefList { display: grid; gap: 8px; }
.briefItem { text-align: left; display: grid; gap: 4px; padding: 11px 13px; border-radius: 11px !important; animation: fadeUp .3s ease both; }
.briefItem strong { font-size: 13.5px; }
.briefItem span { font-size: 11px; color: var(--muted); font-family: var(--font-mono); font-weight: 450; }
.briefItem.active { border-color: var(--ink) !important; box-shadow: 0 0 0 1px var(--ink); background: var(--surface) !important; }
.briefEditor { border: 1px solid var(--line); border-radius: 14px; background: var(--surface); padding: 18px; display: grid; gap: 12px; animation: fadeUp .32s ease both; min-width: 0; }
.briefTitle { font-weight: 650; font-size: 16px; flex: 1; letter-spacing: -0.01em; }
.adsSource summary { cursor: pointer; font-size: 12.5px; color: var(--muted); font-weight: 600; }
.adsSource video { width: 190px; border-radius: 10px; margin-top: 8px; }
.beatsHead { font-size: 14.5px; font-weight: 640; margin-top: 4px; letter-spacing: -0.01em; }
.segmentRow { display: grid; grid-template-columns: 26px minmax(0, 1fr) 246px; gap: 10px; align-items: start; border-top: 1px solid var(--line); padding-top: 10px; }
.beatNumber { width: 23px; height: 23px; margin-top: 4px; display: grid; place-items: center; border-radius: 7px; background: var(--surface-soft); color: var(--ink); font-size: 11px; font-weight: 600; font-family: var(--font-mono); }
.segmentRow textarea { border: 1px solid var(--line-strong); border-radius: 9px; padding: 8px 10px; background: var(--surface); min-height: 56px; }
.segmentControls { display: grid; gap: 6px; align-content: start; }
.segmentControls select { border: 1px solid var(--line-strong); border-radius: 9px; padding: 7px 8px; background: var(--surface); max-width: 246px; font-size: 12.5px; }
.segmentButtons { display: flex; gap: 6px; }
.segmentButtons button { padding: 3px 9px; font-size: 12px; }
.generateBox { border: 1px solid var(--line); background: var(--surface-warm); border-radius: 12px; padding: 13px; display: grid; gap: 10px; margin-top: 6px; }

/* ---------- jobs ---------- */
.viewJobs { display: grid; grid-template-columns: minmax(280px, 400px) minmax(0, 1fr); gap: 16px; align-items: start; }
.jobsRail, .rendersPane { display: grid; gap: 12px; align-content: start; }
.jobCard { border: 1px solid var(--line); border-radius: 12px; padding: 13px; display: grid; gap: 9px; background: var(--surface); animation: fadeUp .28s ease both; }
.jobCard.status-failed { border-color: rgba(217,106,87,.55); }
.jobCard.status-running { border-color: var(--line-strong); }
.jobTitle { font-size: 13.5px; }
.jobStatus { font-size: 10.5px; font-weight: 600; text-transform: uppercase; letter-spacing: .06em; font-family: var(--font-mono); }
.jobStatus.status-completed { color: var(--accent); }
.jobStatus.status-failed { color: var(--coral); }
.jobStatus.status-running, .jobStatus.status-queued { color: var(--amber); }
.stageChips { display: flex; gap: 6px; flex-wrap: wrap; }
.stageChip { font-size: 11px; border: 1px solid var(--line); border-radius: 999px; padding: 3px 10px; background: var(--surface-soft); color: var(--muted); font-family: var(--font-mono); font-weight: 450; }
.stageChip.stage-running { border-color: var(--amber); color: var(--amber); background: #faf4e3; animation: chipPulse 1.6s ease-in-out infinite; }
.stageChip.stage-done { border-color: rgba(13,117,102,.4); color: var(--accent); background: var(--accent-soft); }
.stageChip.stage-skipped { opacity: .55; }
@keyframes chipPulse { 0%, 100% { opacity: 1; } 50% { opacity: .55; } }
.jobError { color: var(--coral); font-size: 12.5px; line-height: 1.45; }
.renderGrid { display: grid; gap: 14px; grid-template-columns: repeat(auto-fill, minmax(220px, 1fr)); }
.renderCard { border: 1px solid var(--line); border-radius: 14px; overflow: hidden; background: var(--surface); display: grid; transition: border-color 140ms ease, box-shadow 140ms ease; animation: fadeUp .3s ease both; }
.renderCard:hover { border-color: var(--ink); box-shadow: var(--shadow); }
.renderCard video { width: 100%; aspect-ratio: 9/16; background: var(--surface-soft); }
.renderBody { padding: 11px 12px 12px; display: grid; gap: 7px; }
.renderBody strong { font-size: 13px; }

/* ---------- agent dock ---------- */
.agentDock { position: sticky; top: var(--nav-h); align-self: start; height: calc(100dvh - var(--nav-h)); display: grid; grid-template-rows: auto minmax(0, 1fr) auto; border-left: 1px solid var(--line); background: var(--ink); color: #f2f2ef; }
.agentHead { display: flex; gap: 11px; align-items: center; padding: 17px 17px 14px; border-bottom: 1px solid rgba(242,242,239,.12); }
.agentBadge { width: 34px; height: 34px; display: grid; place-items: center; font-size: 15px; border-radius: 10px; background: rgba(242,242,239,.1); border: 1px solid rgba(242,242,239,.18); color: #fff; }
.agentHead h2 { font-size: 15px; font-weight: 640; color: #fff; letter-spacing: -0.01em; }
.agentHead p { color: rgba(242,242,239,.55); font-size: 11.5px; line-height: 1.4; margin-top: 2px; }
.agentScroll { overflow-y: auto; padding: 15px 13px; display: grid; gap: 10px; align-content: start; }
.agentIntro { display: grid; gap: 7px; }
.agentIntroLead { color: rgba(242,242,239,.55); font-size: 12px; margin-bottom: 2px; }
.agentSuggestion { text-align: left; border: 1px solid rgba(242,242,239,.14); background: rgba(242,242,239,.05); color: #e9e9e5; border-radius: 10px; padding: 10px 12px; font-size: 12.5px; line-height: 1.45; transition: border-color 130ms ease, background 130ms ease; animation: fadeUp .3s ease both; }
.agentSuggestion:hover { border-color: rgba(242,242,239,.4); background: rgba(242,242,239,.1); }
.agentMsg { display: flex; animation: fadeUp .2s ease both; }
.agentMsg.fromUser { justify-content: flex-end; }
.agentBubble { max-width: 88%; border-radius: 12px; padding: 9px 12px; font-size: 13px; line-height: 1.5; }
.fromAgent .agentBubble { background: rgba(242,242,239,.07); border: 1px solid rgba(242,242,239,.1); color: #eceae4; border-bottom-left-radius: 4px; }
.fromUser .agentBubble { background: #f2f2ef; color: var(--ink); font-weight: 500; border-bottom-right-radius: 4px; }
.agentMsg.isError .agentBubble { border-color: rgba(217,106,87,.5); color: #f0aa9b; white-space: pre-line; }
.agentBubble p { margin: 0; white-space: pre-line; }
.agentActions { display: grid; gap: 5px; margin-top: 8px; }
.agentActionChip { font-size: 11px; font-family: var(--font-mono); color: #9fd8c9; background: rgba(13,117,102,.18); border: 1px solid rgba(13,117,102,.4); border-radius: 7px; padding: 4px 8px; width: fit-content; }
.agentTyping { display: flex; gap: 5px; padding: 12px 13px; }
.agentTyping span { width: 6px; height: 6px; border-radius: 50%; background: #f2f2ef; opacity: .35; animation: typingBounce 1.2s ease-in-out infinite; }
.agentTyping span:nth-child(2) { animation-delay: .15s; }
.agentTyping span:nth-child(3) { animation-delay: .3s; }
@keyframes typingBounce { 0%, 60%, 100% { transform: translateY(0); opacity: .35; } 30% { transform: translateY(-4px); opacity: 1; } }
.agentComposer { display: flex; gap: 8px; padding: 12px 13px 15px; border-top: 1px solid rgba(242,242,239,.12); }
.agentComposer input { flex: 1; border: 1px solid rgba(242,242,239,.18); border-radius: 10px; background: rgba(242,242,239,.06); color: #f2f2ef; padding: 10px 12px; font-size: 13px; min-height: 40px; outline: none; transition: border-color 130ms ease; }
.agentComposer input::placeholder { color: rgba(242,242,239,.4); }
.agentComposer input:focus { border-color: rgba(242,242,239,.5); }
.agentSend { width: 40px; height: 40px; flex-shrink: 0; border-radius: 10px !important; border: none !important; background: #f2f2ef !important; color: var(--ink) !important; font-size: 16px; font-weight: 700; }

@media (max-width: 1180px) {
  .adsBody { grid-template-columns: 1fr; }
  .agentDock { position: relative; top: 0; height: auto; max-height: 500px; border-left: none; border-top: 1px solid var(--line); }
  .viewBriefs, .viewJobs { grid-template-columns: 1fr; }
}
`;
