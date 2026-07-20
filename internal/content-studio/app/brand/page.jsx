"use client";

import { useCallback, useEffect, useMemo, useRef, useState } from "react";

const WEIGHT_PATTERN = /\s*\[weight:\s*(\d+)\s*%?\]\s*$/i;

const IDENTITY_FIELDS = [
  ["positioning", "Positioning", "How Koala Sleep is framed against the category.", "textarea"],
  ["primaryCta", "Primary CTA", "The default call to action for generated content.", "input"],
  ["valuesText", "Brand values", "One value per line.", "lines"],
  ["guardrailsText", "Guardrails", "Hard rules generation must never break. One per line.", "lines"],
  ["proofPointsText", "Proof points", "Claims we can safely make. One per line.", "lines"],
  ["notes", "Notes", "Anything else that should ground generation.", "textarea"]
];

function splitWeight(contentNotes) {
  const text = String(contentNotes || "");
  const match = text.match(WEIGHT_PATTERN);
  return {
    weight: match ? Math.max(0, Math.min(100, Number(match[1]) || 0)) : 0,
    notes: text.replace(WEIGHT_PATTERN, "").trim()
  };
}

function joinWeight(notes, weight) {
  const clean = String(notes || "").trim();
  if (!weight) return clean;
  return `${clean ? `${clean}\n` : ""}[weight: ${weight}%]`;
}

function toLines(array) {
  return (array || []).join("\n");
}

function fromLines(text) {
  return String(text || "")
    .split(/\r?\n/)
    .map(line => line.trim())
    .filter(Boolean);
}

function localSegment(segment) {
  const { weight, notes } = splitWeight(segment.contentNotes);
  return { ...segment, weight, notes };
}

export default function BrandPage() {
  const [loading, setLoading] = useState(true);
  const [loadError, setLoadError] = useState("");
  const [profile, setProfile] = useState(null);
  const [angles, setAngles] = useState([]);
  const [rules, setRules] = useState([]);
  const [segments, setSegments] = useState([]);
  const [competitors, setCompetitors] = useState([]);
  const [newAngle, setNewAngle] = useState("");
  const [newDo, setNewDo] = useState("");
  const [newAvoid, setNewAvoid] = useState("");
  const [newSegment, setNewSegment] = useState("");
  const [toast, setToast] = useState("");
  const timers = useRef({});
  const dirty = useRef(new Set());
  const toastTimer = useRef(null);

  const flash = useCallback(message => {
    setToast(message);
    clearTimeout(toastTimer.current);
    toastTimer.current = setTimeout(() => setToast(""), 2400);
  }, []);

  const postAction = useCallback(async body => {
    const response = await fetch("/api/brand", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify(body)
    });
    const data = await response.json();
    if (!data.ok) throw new Error(data.error || "Save failed.");
    return data;
  }, []);

  useEffect(() => {
    fetch("/api/brand")
      .then(response => response.json())
      .then(data => {
        if (!data.ok) throw new Error(data.error || "Brand context load failed.");
        const p = data.profile || {};
        setProfile({
          name: p.name || "",
          tagline: p.tagline || "",
          positioning: p.positioning || "",
          promise: p.promise || "",
          primaryCta: p.primaryCta || "",
          valuesText: toLines(p.values),
          guardrailsText: toLines(p.guardrails),
          proofPointsText: toLines(p.proofPoints),
          notes: p.notes || ""
        });
        setAngles(data.angles || []);
        setRules(data.toneRules || []);
        setSegments((data.segments || []).map(localSegment));
      })
      .catch(error => setLoadError(error.message))
      .finally(() => setLoading(false));
  }, []);

  useEffect(() => {
    fetch("/api/competitors")
      .then(response => response.json())
      .then(data => {
        const list = (data.competitors || []).slice().sort((a, b) => {
          const rankA = a.metrics?.rank ?? Infinity;
          const rankB = b.metrics?.rank ?? Infinity;
          if (rankA !== rankB) return rankA - rankB;
          return (b.metrics?.rating || 0) - (a.metrics?.rating || 0);
        });
        setCompetitors(list.slice(0, 8));
      })
      .catch(() => {});
  }, []);

  useEffect(() => {
    const pending = timers.current;
    return () => {
      Object.values(pending).forEach(clearTimeout);
      clearTimeout(toastTimer.current);
    };
  }, []);

  const queueSave = useCallback((key, fn) => {
    if (!dirty.current.has(key)) return;
    dirty.current.delete(key);
    clearTimeout(timers.current[key]);
    timers.current[key] = setTimeout(async () => {
      try {
        await fn();
        flash("Saved");
      } catch (error) {
        flash(error.message || "Save failed.");
      }
    }, 600);
  }, [flash]);

  const markDirty = useCallback(key => {
    dirty.current.add(key);
  }, []);

  // ---- profile ------------------------------------------------

  const setProfileField = (field, value) => {
    markDirty("profile");
    setProfile(current => ({ ...current, [field]: value }));
  };

  const saveProfile = next =>
    queueSave("profile", () =>
      postAction({
        action: "update_profile",
        profile: {
          name: next.name,
          tagline: next.tagline,
          positioning: next.positioning,
          promise: next.promise,
          primaryCta: next.primaryCta,
          values: fromLines(next.valuesText),
          guardrails: fromLines(next.guardrailsText),
          proofPoints: fromLines(next.proofPointsText),
          notes: next.notes
        }
      })
    );

  // ---- content angles -----------------------------------------

  const setAngleField = (id, field, value) => {
    markDirty(`angle:${id}`);
    setAngles(current => current.map(angle => (angle.id === id ? { ...angle, [field]: value } : angle)));
  };

  const saveAngle = angle =>
    queueSave(`angle:${angle.id}`, () =>
      postAction({
        action: "upsert_angle",
        angle: {
          id: angle.id,
          title: angle.title,
          description: angle.description,
          cta: angle.cta,
          hookExamples: fromLines(toLines(angle.hookExamples))
        }
      })
    );

  const addAngle = async () => {
    const title = newAngle.trim();
    if (!title) return;
    setNewAngle("");
    try {
      const data = await postAction({ action: "upsert_angle", angle: { title } });
      setAngles(current => [...current, data.changed.angle]);
      flash("Angle added");
    } catch (error) {
      setNewAngle(title);
      flash(error.message || "Add failed.");
    }
  };

  const removeAngle = async angle => {
    setAngles(current => current.filter(entry => entry.id !== angle.id));
    try {
      await postAction({ action: "delete_angle", id: angle.id });
      flash("Angle removed");
    } catch (error) {
      setAngles(current => [...current, angle]);
      flash(error.message || "Delete failed.");
    }
  };

  // ---- tone rules ---------------------------------------------

  const setRuleField = (id, field, value) => {
    markDirty(`rule:${id}`);
    setRules(current => current.map(rule => (rule.id === id ? { ...rule, [field]: value } : rule)));
  };

  const saveRule = rule =>
    queueSave(`rule:${rule.id}`, () =>
      postAction({
        action: "upsert_tone_rule",
        toneRule: { id: rule.id, name: rule.name, rule: rule.rule, type: rule.type }
      })
    );

  const addRule = async type => {
    const text = (type === "avoid" ? newAvoid : newDo).trim();
    if (!text) return;
    (type === "avoid" ? setNewAvoid : setNewDo)("");
    try {
      const data = await postAction({
        action: "upsert_tone_rule",
        toneRule: { name: text, rule: text, type }
      });
      setRules(current => [...current, data.changed.toneRule]);
      flash("Rule added");
    } catch (error) {
      (type === "avoid" ? setNewAvoid : setNewDo)(text);
      flash(error.message || "Add failed.");
    }
  };

  const removeRule = async rule => {
    setRules(current => current.filter(entry => entry.id !== rule.id));
    try {
      await postAction({ action: "delete_tone_rule", id: rule.id });
      flash("Rule removed");
    } catch (error) {
      setRules(current => [...current, rule]);
      flash(error.message || "Delete failed.");
    }
  };

  // ---- segments -----------------------------------------------

  const setSegmentField = (id, field, value) => {
    markDirty(`segment:${id}`);
    setSegments(current => current.map(segment => (segment.id === id ? { ...segment, [field]: value } : segment)));
  };

  const saveSegment = segment =>
    queueSave(`segment:${segment.id}`, () =>
      postAction({
        action: "upsert_segment",
        segment: {
          id: segment.id,
          name: segment.name,
          contentNotes: joinWeight(segment.notes, segment.weight)
        }
      })
    );

  const addSegment = async () => {
    const name = newSegment.trim();
    if (!name) return;
    setNewSegment("");
    try {
      const data = await postAction({ action: "upsert_segment", segment: { name } });
      setSegments(current => [...current, localSegment(data.changed.segment)]);
      flash("Segment added");
    } catch (error) {
      setNewSegment(name);
      flash(error.message || "Add failed.");
    }
  };

  const removeSegment = async segment => {
    setSegments(current => current.filter(entry => entry.id !== segment.id));
    try {
      await postAction({ action: "delete_segment", id: segment.id });
      flash("Segment removed");
    } catch (error) {
      setSegments(current => [...current, segment]);
      flash(error.message || "Delete failed.");
    }
  };

  const dos = useMemo(() => rules.filter(rule => rule.type !== "avoid"), [rules]);
  const avoids = useMemo(() => rules.filter(rule => rule.type === "avoid"), [rules]);
  const weightTotal = useMemo(() => segments.reduce((sum, segment) => sum + (segment.weight || 0), 0), [segments]);
  const barBase = Math.max(weightTotal, 100);

  if (loading) {
    return (
      <main className="brandShell">
        <div className="brandEmpty">Loading brand context…</div>
        <style>{brandCss}</style>
      </main>
    );
  }

  if (loadError || !profile) {
    return (
      <main className="brandShell">
        <div className="brandEmpty">
          <h2>Brand context unavailable</h2>
          <p>{loadError || "The brand API returned no profile."}</p>
        </div>
        <style>{brandCss}</style>
      </main>
    );
  }

  return (
    <main className="brandShell">
      <header className="brandHead">
        <span className="eyebrow">Brand context</span>
        <input
          className="nameInput"
          value={profile.name}
          aria-label="Brand name"
          onChange={event => setProfileField("name", event.target.value)}
          onBlur={() => saveProfile(profile)}
        />
        <input
          className="taglineInput"
          value={profile.tagline}
          placeholder="Add a tagline…"
          aria-label="Tagline"
          onChange={event => setProfileField("tagline", event.target.value)}
          onBlur={() => saveProfile(profile)}
        />
        <p className="brandSub">
          Everything on this page grounds generation across the studio — angles, tone, positioning, and who we are
          talking to. Edits save automatically on blur.
        </p>
      </header>

      <div className="brandGrid">
        <section className="brandSection" aria-label="Content angles">
          <div className="sectionHead">
            <div>
              <h2>Content angles</h2>
              <p>The repeatable stories every piece of content hangs on.</p>
            </div>
            <span className="countPill">{angles.length}</span>
          </div>

          {angles.length ? (
            <div className="angleList">
              {angles.map(angle => (
                <article key={angle.id} className="angleRow">
                  <div className="angleTop">
                    <input
                      className="angleTitle"
                      value={angle.title}
                      aria-label="Angle title"
                      onChange={event => setAngleField(angle.id, "title", event.target.value)}
                      onBlur={() => saveAngle(angle)}
                    />
                    <button className="iconBtn" onClick={() => removeAngle(angle)} aria-label={`Delete ${angle.title}`}>
                      ×
                    </button>
                  </div>
                  <textarea
                    className="angleDesc"
                    value={angle.description}
                    placeholder="What this angle should make the viewer feel…"
                    aria-label="Angle description"
                    onChange={event => setAngleField(angle.id, "description", event.target.value)}
                    onBlur={() => saveAngle(angle)}
                  />
                  <label className="miniField">
                    <span>CTA</span>
                    <input
                      value={angle.cta}
                      aria-label="Angle CTA"
                      onChange={event => setAngleField(angle.id, "cta", event.target.value)}
                      onBlur={() => saveAngle(angle)}
                    />
                  </label>
                  {angle.hookExamples?.length ? (
                    <p className="angleHooks">
                      {angle.hookExamples.slice(0, 2).map(hook => `“${hook}”`).join("  ·  ")}
                    </p>
                  ) : null}
                </article>
              ))}
            </div>
          ) : (
            <div className="sectionEmpty">
              <p>No angles yet. Add the first story Koala content should keep telling.</p>
            </div>
          )}

          <form
            className="addRow"
            onSubmit={event => {
              event.preventDefault();
              addAngle();
            }}
          >
            <input
              value={newAngle}
              placeholder="New angle title, e.g. Wind-down rituals…"
              aria-label="New angle title"
              onChange={event => setNewAngle(event.target.value)}
            />
            <button className="addBtn" type="submit" disabled={!newAngle.trim()}>
              Add angle
            </button>
          </form>
        </section>

        <section className="brandSection" aria-label="Tone and voice">
          <div className="sectionHead">
            <div>
              <h2>Tone &amp; voice</h2>
              <p>What generated copy should always do — and never do.</p>
            </div>
            <span className="countPill">{rules.length}</span>
          </div>

          <div className="toneGrid">
            {[
              ["do", "Do", dos, newDo, setNewDo, "Add a do, e.g. keep advice tiny and doable…"],
              ["avoid", "Don't", avoids, newAvoid, setNewAvoid, "Add a don't, e.g. never shame a rough night…"]
            ].map(([type, label, list, draft, setDraft, placeholder]) => (
              <div key={type} className={`toneCol ${type}`}>
                <span className="toneLabel">{label}</span>
                {list.length ? (
                  list.map(rule => (
                    <article key={rule.id} className="toneRow">
                      <div className="toneRowTop">
                        <input
                          className="toneName"
                          value={rule.name}
                          aria-label="Rule name"
                          onChange={event => setRuleField(rule.id, "name", event.target.value)}
                          onBlur={() => saveRule(rule)}
                        />
                        <button className="iconBtn" onClick={() => removeRule(rule)} aria-label={`Delete ${rule.name}`}>
                          ×
                        </button>
                      </div>
                      <textarea
                        className="toneText"
                        value={rule.rule}
                        aria-label="Rule detail"
                        onChange={event => setRuleField(rule.id, "rule", event.target.value)}
                        onBlur={() => saveRule(rule)}
                      />
                    </article>
                  ))
                ) : (
                  <div className="sectionEmpty small">
                    <p>Nothing here yet — add the first {type === "avoid" ? "don't" : "do"}.</p>
                  </div>
                )}
                <form
                  className="addRow"
                  onSubmit={event => {
                    event.preventDefault();
                    addRule(type);
                  }}
                >
                  <input
                    value={draft}
                    placeholder={placeholder}
                    aria-label={`New ${label} rule`}
                    onChange={event => setDraft(event.target.value)}
                  />
                  <button className="addBtn" type="submit" disabled={!draft.trim()}>
                    Add
                  </button>
                </form>
              </div>
            ))}
          </div>
        </section>

        <section className="brandSection" aria-label="Identity and positioning">
          <div className="sectionHead">
            <div>
              <h2>Identity &amp; positioning</h2>
              <p>The claims and language every asset inherits.</p>
            </div>
          </div>

          <div className="promiseCallout">
            <span>Owned space — the promise</span>
            <textarea
              value={profile.promise}
              placeholder="The one promise Koala Sleep makes…"
              aria-label="Brand promise"
              onChange={event => setProfileField("promise", event.target.value)}
              onBlur={() => saveProfile(profile)}
            />
          </div>

          <div className="identityGrid">
            {IDENTITY_FIELDS.map(([field, label, hint, kind]) => (
              <label key={field} className="identityField">
                <span>{label}</span>
                {kind === "input" ? (
                  <input
                    value={profile[field]}
                    onChange={event => setProfileField(field, event.target.value)}
                    onBlur={() => saveProfile(profile)}
                  />
                ) : (
                  <textarea
                    className={kind === "lines" ? "linesArea" : ""}
                    value={profile[field]}
                    onChange={event => setProfileField(field, event.target.value)}
                    onBlur={() => saveProfile(profile)}
                  />
                )}
                <small>{hint}</small>
              </label>
            ))}
          </div>
        </section>

        <section className="brandSection" aria-label="Customer segments">
          <div className="sectionHead">
            <div>
              <h2>Customer segments</h2>
              <p>Who the content targets, weighted by how much we make for each.</p>
            </div>
            <span className={`countPill${segments.length && weightTotal !== 100 ? " warn" : ""}`}>
              {weightTotal}%
            </span>
          </div>

          {segments.length && weightTotal !== 100 ? (
            <p className="weightWarn">
              Weights add up to {weightTotal}% — aim for 100% so content volume stays proportional per segment.
            </p>
          ) : null}

          {segments.length ? (
            <div className="segmentList">
              {segments.map(segment => (
                <article key={segment.id} className="segmentRow">
                  <div className="segmentTop">
                    <input
                      className="segmentName"
                      value={segment.name}
                      aria-label="Segment name"
                      onChange={event => setSegmentField(segment.id, "name", event.target.value)}
                      onBlur={() => saveSegment(segment)}
                    />
                    <label className="weightField">
                      <input
                        type="number"
                        min="0"
                        max="100"
                        value={segment.weight}
                        aria-label={`${segment.name} weight percent`}
                        onChange={event =>
                          setSegmentField(segment.id, "weight", Math.max(0, Math.min(100, Number(event.target.value) || 0)))
                        }
                        onBlur={() => saveSegment(segment)}
                      />
                      <span>%</span>
                    </label>
                    <button className="iconBtn" onClick={() => removeSegment(segment)} aria-label={`Delete ${segment.name}`}>
                      ×
                    </button>
                  </div>
                  <div className="weightTrack" aria-hidden="true">
                    <span style={{ width: `${(100 * (segment.weight || 0)) / barBase}%` }} />
                  </div>
                  {segment.painPoints?.length ? (
                    <p className="segmentPains">{segment.painPoints.join(" · ")}</p>
                  ) : null}
                  <textarea
                    className="segmentNotes"
                    value={segment.notes}
                    placeholder="Content notes for this segment…"
                    aria-label={`${segment.name} content notes`}
                    onChange={event => setSegmentField(segment.id, "notes", event.target.value)}
                    onBlur={() => saveSegment(segment)}
                  />
                </article>
              ))}
            </div>
          ) : (
            <div className="sectionEmpty">
              <p>No segments yet. Add the first audience Koala content should speak to.</p>
            </div>
          )}

          <form
            className="addRow"
            onSubmit={event => {
              event.preventDefault();
              addSegment();
            }}
          >
            <input
              value={newSegment}
              placeholder="New segment, e.g. The Shift Worker…"
              aria-label="New segment name"
              onChange={event => setNewSegment(event.target.value)}
            />
            <button className="addBtn" type="submit" disabled={!newSegment.trim()}>
              Add segment
            </button>
          </form>
        </section>

        <section className="brandSection wide" aria-label="Competitive set">
          <div className="sectionHead">
            <div>
              <h2>Competitive set</h2>
              <p>Top tracked competitors by App Store rank — managed from the Growth page.</p>
            </div>
            <a className="growthLink" href="/growth">
              Manage in Growth →
            </a>
          </div>
          {competitors.length ? (
            <div className="compChips">
              {competitors.map(entry => (
                <a key={entry.id} className="compChip" href="/growth" title={entry.niche || entry.name}>
                  {entry.iconUrl ? <img src={entry.iconUrl} alt="" loading="lazy" /> : null}
                  <span>{entry.name}</span>
                  <strong>{entry.metrics?.rank ? `#${entry.metrics.rank}` : entry.metrics?.rating ? `★ ${entry.metrics.rating.toFixed(1)}` : "–"}</strong>
                </a>
              ))}
            </div>
          ) : (
            <div className="sectionEmpty small">
              <p>No competitors tracked yet — add them from the Growth page.</p>
            </div>
          )}
        </section>
      </div>

      {toast ? <div className="brandToast">{toast}</div> : null}

      <style>{brandCss}</style>
    </main>
  );
}

const brandCss = `
.brandShell { width: min(1180px, calc(100% - 48px)); margin: 0 auto; padding: 36px 0 90px; }

.brandHead { display: grid; gap: 6px; margin-bottom: 26px; }
.eyebrow { color: var(--muted); font-family: var(--font-mono); font-size: 11px; letter-spacing: 0.09em; text-transform: uppercase; }
.brandHead input { width: 100%; min-height: 0; padding: 2px 6px; margin-left: -6px; border: 1px solid transparent; border-radius: 8px; background: transparent; }
.brandHead input:hover { border-color: var(--line); }
.brandHead input:focus { border-color: var(--accent); background: var(--surface); box-shadow: 0 0 0 3px rgba(13, 117, 102, 0.12); }
.nameInput { font-size: clamp(27px, 3.4vw, 35px); font-weight: 640; letter-spacing: -0.025em; }
.taglineInput { font-family: var(--font-display); font-style: italic; font-size: 19px; color: var(--accent); }
.brandSub { margin-top: 6px; color: var(--muted); font-size: 14px; line-height: 1.55; max-width: 640px; }

.brandGrid { display: grid; grid-template-columns: repeat(2, minmax(0, 1fr)); gap: 16px; align-items: start; }
.brandSection { display: grid; gap: 14px; align-content: start; padding: 18px; border: 1px solid var(--line); border-radius: 14px; background: var(--surface); box-shadow: 0 1px 0 rgba(19, 20, 23, 0.03); }
.brandSection.wide { grid-column: 1 / -1; }

.sectionHead { display: flex; justify-content: space-between; align-items: flex-start; gap: 12px; }
.sectionHead h2 { font-size: 17px; font-weight: 650; letter-spacing: -0.015em; }
.sectionHead p { margin-top: 4px; color: var(--muted); font-size: 12.5px; line-height: 1.45; }
.countPill { flex: 0 0 auto; padding: 4px 10px; border: 1px solid var(--line); border-radius: 999px; background: var(--surface-soft); color: var(--muted); font-family: var(--font-mono); font-size: 12px; }
.countPill.warn { border-color: #ead39f; background: #fff8e9; color: #86611d; }

.sectionEmpty { padding: 22px 16px; border: 1px dashed var(--line-strong); border-radius: 12px; text-align: center; }
.sectionEmpty p { color: var(--muted); font-size: 13px; line-height: 1.5; }
.sectionEmpty.small { padding: 14px; }

.addRow { display: flex; gap: 8px; }
.addRow input { flex: 1; min-height: 38px; padding: 8px 11px; border: 1px solid var(--line-strong); border-radius: 9px; background: var(--surface); font-size: 13px; }
.addBtn { flex: 0 0 auto; padding: 0 14px; min-height: 38px; border: 1px solid var(--ink); border-radius: 9px; background: var(--ink); color: #fff; font-size: 13px; font-weight: 600; }
.addBtn:hover:not(:disabled) { background: #2a2c33; }
.addBtn:disabled { opacity: 0.45; cursor: default; }

.iconBtn { flex: 0 0 auto; width: 26px; height: 26px; display: grid; place-items: center; border: 1px solid transparent; border-radius: 999px; background: transparent; color: var(--muted); font-size: 15px; line-height: 1; }
.iconBtn:hover { border-color: var(--line-strong); color: var(--coral); background: var(--surface-soft); }

.angleList { display: grid; gap: 10px; }
.angleRow { display: grid; gap: 8px; padding: 12px; border: 1px solid var(--line); border-radius: 12px; background: var(--surface); transition: border-color 130ms ease; }
.angleRow:focus-within { border-color: var(--line-strong); }
.angleTop { display: flex; align-items: center; gap: 8px; }
.angleRow input, .angleRow textarea { width: 100%; min-height: 0; padding: 6px 8px; border: 1px solid transparent; border-radius: 8px; background: transparent; font-size: 13px; }
.angleRow input:hover, .angleRow textarea:hover { border-color: var(--line); }
.angleRow input:focus, .angleRow textarea:focus { border-color: var(--accent); background: #fff; box-shadow: 0 0 0 3px rgba(13, 117, 102, 0.1); }
.angleTitle { font-size: 14.5px !important; font-weight: 650; }
.angleDesc { min-height: 48px !important; resize: vertical; line-height: 1.45; color: var(--ink); }
.miniField { display: grid; grid-template-columns: 34px 1fr; gap: 8px; align-items: center; }
.miniField span { color: var(--muted); font-size: 10.5px; font-weight: 750; letter-spacing: 0.06em; text-transform: uppercase; }
.angleHooks { padding: 0 8px; color: var(--muted); font-family: var(--font-display); font-style: italic; font-size: 13.5px; line-height: 1.45; }

.toneGrid { display: grid; grid-template-columns: repeat(2, minmax(0, 1fr)); gap: 12px; align-items: start; }
.toneCol { display: grid; gap: 8px; align-content: start; padding: 10px; border: 1px solid var(--line); border-radius: 12px; background: var(--surface-soft); }
.toneCol.do { border-top: 3px solid var(--accent); }
.toneCol.avoid { border-top: 3px solid var(--coral); }
.toneLabel { font-size: 11px; font-weight: 800; letter-spacing: 0.08em; text-transform: uppercase; }
.toneCol.do .toneLabel { color: var(--accent); }
.toneCol.avoid .toneLabel { color: var(--coral); }
.toneRow { display: grid; gap: 4px; padding: 9px; border: 1px solid var(--line); border-radius: 10px; background: var(--surface); }
.toneRowTop { display: flex; align-items: center; gap: 6px; }
.toneRow input, .toneRow textarea { width: 100%; min-height: 0; padding: 4px 6px; border: 1px solid transparent; border-radius: 7px; background: transparent; font-size: 12.5px; }
.toneRow input:hover, .toneRow textarea:hover { border-color: var(--line); }
.toneRow input:focus, .toneRow textarea:focus { border-color: var(--accent); background: #fff; box-shadow: 0 0 0 3px rgba(13, 117, 102, 0.1); }
.toneName { font-weight: 650; }
.toneText { min-height: 40px !important; resize: vertical; color: var(--muted); line-height: 1.4; }
.toneCol .addRow input { min-height: 34px; font-size: 12.5px; }
.toneCol .addBtn { min-height: 34px; padding: 0 11px; font-size: 12.5px; }

.promiseCallout { display: grid; gap: 7px; padding: 13px 14px; border: 1px solid rgba(13, 117, 102, 0.35); border-radius: 12px; background: var(--accent-soft); }
.promiseCallout span { color: var(--accent); font-size: 10.5px; font-weight: 800; letter-spacing: 0.08em; text-transform: uppercase; }
.promiseCallout textarea { min-height: 52px; padding: 6px 8px; border: 1px solid transparent; border-radius: 8px; background: transparent; font-family: var(--font-display); font-style: italic; font-size: 17px; line-height: 1.4; color: var(--ink); resize: vertical; }
.promiseCallout textarea:hover { border-color: rgba(13, 117, 102, 0.3); }
.promiseCallout textarea:focus { border-color: var(--accent); background: #fff; box-shadow: 0 0 0 3px rgba(13, 117, 102, 0.12); }

.identityGrid { display: grid; grid-template-columns: repeat(2, minmax(0, 1fr)); gap: 12px; }
.identityField { display: grid; gap: 5px; align-content: start; }
.identityField > span { color: var(--muted); font-size: 10.5px; font-weight: 800; letter-spacing: 0.08em; text-transform: uppercase; }
.identityField input, .identityField textarea { width: 100%; padding: 8px 10px; border: 1px solid var(--line-strong); border-radius: 9px; background: var(--surface); font-size: 13px; line-height: 1.45; }
.identityField textarea { min-height: 76px; resize: vertical; }
.identityField .linesArea { font-family: var(--font-mono); font-size: 12px; min-height: 92px; }
.identityField small { color: var(--muted); font-size: 11px; font-weight: 500; }

.weightWarn { padding: 9px 12px; border: 1px solid #ead39f; border-radius: 10px; background: #fff8e9; color: #86611d; font-size: 12.5px; line-height: 1.45; }
.segmentList { display: grid; gap: 10px; }
.segmentRow { display: grid; gap: 8px; padding: 12px; border: 1px solid var(--line); border-radius: 12px; background: var(--surface); }
.segmentRow:focus-within { border-color: var(--line-strong); }
.segmentTop { display: flex; align-items: center; gap: 8px; }
.segmentName { flex: 1; min-height: 0; padding: 6px 8px; border: 1px solid transparent; border-radius: 8px; background: transparent; font-size: 14px; font-weight: 650; }
.segmentName:hover { border-color: var(--line); }
.segmentName:focus { border-color: var(--accent); background: #fff; box-shadow: 0 0 0 3px rgba(13, 117, 102, 0.1); }
.weightField { display: flex; align-items: center; gap: 4px; color: var(--muted); font-size: 12px; }
.weightField input { width: 58px; min-height: 32px; padding: 4px 7px; border: 1px solid var(--line-strong); border-radius: 8px; background: var(--surface); font-family: var(--font-mono); font-size: 13px; text-align: right; }
.weightTrack { height: 8px; border-radius: 999px; background: var(--surface-soft); overflow: hidden; }
.weightTrack span { display: block; height: 100%; border-radius: inherit; background: linear-gradient(90deg, var(--accent), var(--teal)); transition: width 240ms ease; }
.segmentPains { padding: 0 2px; color: var(--muted); font-size: 12px; line-height: 1.45; }
.segmentNotes { width: 100%; min-height: 44px; padding: 6px 8px; border: 1px solid transparent; border-radius: 8px; background: transparent; font-size: 12.5px; line-height: 1.45; color: var(--ink); resize: vertical; }
.segmentNotes:hover { border-color: var(--line); }
.segmentNotes:focus { border-color: var(--accent); background: #fff; box-shadow: 0 0 0 3px rgba(13, 117, 102, 0.1); }

.growthLink { flex: 0 0 auto; color: var(--accent); font-size: 13px; font-weight: 600; text-decoration: none; }
.growthLink:hover { text-decoration: underline; }
.compChips { display: flex; flex-wrap: wrap; gap: 8px; }
.compChip { display: inline-flex; align-items: center; gap: 8px; padding: 6px 12px 6px 6px; border: 1px solid var(--line-strong); border-radius: 999px; background: var(--surface); color: var(--ink); font-size: 13px; font-weight: 600; text-decoration: none; transition: border-color 130ms ease, box-shadow 130ms ease; }
.compChip:hover { border-color: var(--ink); box-shadow: var(--shadow); }
.compChip img { width: 24px; height: 24px; border-radius: 7px; object-fit: cover; background: var(--surface-soft); }
.compChip strong { font-family: var(--font-mono); font-size: 11.5px; font-weight: 500; color: var(--muted); }

.brandEmpty { display: grid; gap: 8px; justify-items: center; padding: 60px 28px; border: 1px dashed var(--line-strong); border-radius: 14px; background: var(--surface); color: var(--muted); text-align: center; }
.brandEmpty h2 { color: var(--ink); font-size: 18px; }
.brandEmpty p { max-width: 460px; font-size: 13.5px; line-height: 1.6; }

.brandToast { position: fixed; bottom: 22px; left: 50%; transform: translateX(-50%); padding: 10px 16px; border-radius: 10px; background: var(--ink); color: #fff; font-size: 13px; z-index: 80; box-shadow: var(--shadow); }

@media (max-width: 960px) {
  .brandGrid, .toneGrid, .identityGrid { grid-template-columns: 1fr; }
}
`;
