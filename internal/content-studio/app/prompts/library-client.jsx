"use client";

import { useEffect, useMemo, useState } from "react";

const TYPE_OPTIONS = ["All", "Prompt", "Skill"];
const ALL_VALUE = "All";

export default function ExpertLibraryClient({ initialLibrary }) {
  const [library] = useState(initialLibrary);
  const [query, setQuery] = useState("");
  const [type, setType] = useState(ALL_VALUE);
  const [category, setCategory] = useState(ALL_VALUE);
  const [expert, setExpert] = useState(ALL_VALUE);
  const [selectedKey, setSelectedKey] = useState("");
  const [toast, setToast] = useState("");

  useEffect(() => {
    if (!toast) return undefined;
    const timer = window.setTimeout(() => setToast(""), 2600);
    return () => window.clearTimeout(timer);
  }, [toast]);

  const items = library?.items || [];
  const categories = useMemo(() => uniqueSorted(items.map(item => item.category).filter(Boolean)), [items]);
  const experts = useMemo(() => uniqueSorted(items.map(item => item.expertAuthor).filter(Boolean)), [items]);

  const filteredItems = useMemo(() => {
    const needle = query.trim().toLowerCase();
    return items.filter(item => {
      if (type !== ALL_VALUE && item.type !== type) return false;
      if (category !== ALL_VALUE && item.category !== category) return false;
      if (expert !== ALL_VALUE && item.expertAuthor !== expert) return false;
      if (!needle) return true;
      return [item.title, item.summary, item.body, item.category, item.expertAuthor]
        .filter(Boolean)
        .some(value => value.toLowerCase().includes(needle));
    });
  }, [category, expert, items, query, type]);

  const selectedItem = useMemo(() => {
    if (!filteredItems.length) return null;
    return filteredItems.find(item => itemKey(item) === selectedKey) || filteredItems[0];
  }, [filteredItems, selectedKey]);

  useEffect(() => {
    if (!selectedItem) return;
    const key = itemKey(selectedItem);
    if (key !== selectedKey) setSelectedKey(key);
  }, [selectedItem, selectedKey]);

  const visibleStats = useMemo(
    () => ({
      total: filteredItems.length,
      prompts: filteredItems.filter(item => item.type === "Prompt").length,
      skills: filteredItems.filter(item => item.type === "Skill").length,
      experts: new Set(filteredItems.map(item => item.expertAuthor)).size
    }),
    [filteredItems]
  );

  const copyBody = async item => {
    if (!item) return;
    try {
      if (navigator.clipboard?.writeText) {
        await navigator.clipboard.writeText(item.body);
      } else {
        fallbackCopy(item.body);
      }
      setToast(`${item.type} copied.`);
    } catch {
      if (fallbackCopy(item.body)) {
        setToast(`${item.type} copied.`);
      } else {
        selectDetailBody();
        setToast("Copy blocked. Text selected.");
      }
    }
  };

  const resetFilters = () => {
    setQuery("");
    setType(ALL_VALUE);
    setCategory(ALL_VALUE);
    setExpert(ALL_VALUE);
  };

  if (!library) {
    return (
      <main className="libraryShell">
        <div className="libraryError">Expert library data is unavailable.</div>
        <style>{libraryCss}</style>
      </main>
    );
  }

  return (
    <main className="libraryShell">
      <header className="libraryHeader">
        <div>
          <p className="libraryKicker">Superscale Expert Library</p>
          <h1>Prompt and skill library</h1>
        </div>
        <div className="libraryStats" aria-label="Library stats">
          <Stat label="Visible" value={visibleStats.total} />
          <Stat label="Prompts" value={visibleStats.prompts} />
          <Stat label="Skills" value={visibleStats.skills} />
          <Stat label="Experts" value={visibleStats.experts} />
        </div>
      </header>

      <section className="libraryFilters" aria-label="Filters">
        <label className="librarySearch">
          <span>Search</span>
          <input
            value={query}
            onChange={event => setQuery(event.target.value)}
            placeholder="Search titles, bodies, categories, experts"
          />
        </label>
        <label>
          <span>Type</span>
          <select value={type} onChange={event => setType(event.target.value)}>
            {TYPE_OPTIONS.map(option => (
              <option key={option} value={option}>
                {option}
              </option>
            ))}
          </select>
        </label>
        <label>
          <span>Category</span>
          <select value={category} onChange={event => setCategory(event.target.value)}>
            <option value={ALL_VALUE}>All</option>
            {categories.map(option => (
              <option key={option} value={option}>
                {option}
              </option>
            ))}
          </select>
        </label>
        <label>
          <span>Expert</span>
          <select value={expert} onChange={event => setExpert(event.target.value)}>
            <option value={ALL_VALUE}>All</option>
            {experts.map(option => (
              <option key={option} value={option}>
                {option}
              </option>
            ))}
          </select>
        </label>
        <button className="libraryReset" type="button" onClick={resetFilters}>
          Reset
        </button>
      </section>

      <section className="libraryBody">
        <div className="libraryList" aria-label="Prompts and skills">
          {filteredItems.length ? (
            filteredItems.map(item => {
              const active = selectedItem && itemKey(item) === itemKey(selectedItem);
              return (
                <button
                  key={itemKey(item)}
                  className={`libraryItem${active ? " active" : ""}`}
                  type="button"
                  onClick={() => setSelectedKey(itemKey(item))}
                >
                  <span className={`libraryPill ${item.type.toLowerCase()}`}>{item.type}</span>
                  <strong>{item.title}</strong>
                  <span>{item.expertAuthor}</span>
                  <small>{item.category}</small>
                </button>
              );
            })
          ) : (
            <div className="libraryEmpty">No matches.</div>
          )}
        </div>

        <article className="libraryDetail">
          {selectedItem ? (
            <>
              <div className="detailTop">
                <div>
                  <div className="detailMeta">
                    <span className={`libraryPill ${selectedItem.type.toLowerCase()}`}>{selectedItem.type}</span>
                    <span>{selectedItem.category}</span>
                    <span>{selectedItem.expertAuthor}</span>
                  </div>
                  <h2>{selectedItem.title}</h2>
                </div>
                <button className="copyButton" type="button" onClick={() => copyBody(selectedItem)}>
                  Copy
                </button>
              </div>
              {selectedItem.summary ? <p className="detailSummary">{selectedItem.summary}</p> : null}
              <pre className="detailBody">{selectedItem.body}</pre>
            </>
          ) : (
            <div className="libraryEmpty">No item selected.</div>
          )}
        </article>
      </section>

      {toast ? <div className="libraryToast">{toast}</div> : null}
      <style>{libraryCss}</style>
    </main>
  );
}

function Stat({ label, value }) {
  return (
    <div className="libraryStat">
      <strong>{value}</strong>
      <span>{label}</span>
    </div>
  );
}

function uniqueSorted(values) {
  return Array.from(new Set(values)).sort((a, b) => a.localeCompare(b));
}

function itemKey(item) {
  return `${item.expertAuthor}:${item.indexWithinExpert}:${item.type}:${item.title}`;
}

function fallbackCopy(text) {
  if (typeof document === "undefined") return false;

  const textArea = document.createElement("textarea");
  textArea.value = text;
  textArea.setAttribute("readonly", "");
  textArea.style.position = "fixed";
  textArea.style.left = "-9999px";
  textArea.style.top = "0";
  textArea.style.width = "1px";
  textArea.style.height = "1px";
  textArea.style.opacity = "0";
  document.body.appendChild(textArea);
  textArea.focus();
  textArea.select();
  textArea.setSelectionRange(0, textArea.value.length);

  let copied = false;
  try {
    copied = document.execCommand("copy");
  } catch {
    copied = false;
  } finally {
    document.body.removeChild(textArea);
  }

  return copied;
}

function selectDetailBody() {
  if (typeof document === "undefined" || typeof window === "undefined") return;

  const detailBody = document.querySelector(".detailBody");
  if (!detailBody) return;

  const selection = window.getSelection();
  const range = document.createRange();
  range.selectNodeContents(detailBody);
  selection.removeAllRanges();
  selection.addRange(range);
}

const libraryCss = `
.libraryShell { width: min(1280px, calc(100% - 44px)); margin: 0 auto; padding: 32px 0 56px; }
.libraryHeader { display: flex; justify-content: space-between; align-items: end; gap: 24px; margin-bottom: 18px; }
.libraryKicker { color: var(--muted); font-family: var(--font-mono); font-size: 11px; text-transform: uppercase; margin-bottom: 8px; }
.libraryHeader h1 { font-size: 30px; line-height: 1.05; }
.libraryStats { display: grid; grid-template-columns: repeat(4, minmax(92px, 1fr)); gap: 8px; min-width: 430px; }
.libraryStat { border: 1px solid var(--line); border-radius: 10px; background: var(--surface); padding: 10px 12px; }
.libraryStat strong { display: block; font-family: var(--font-mono); font-size: 20px; font-weight: 560; }
.libraryStat span { display: block; margin-top: 4px; color: var(--muted); font-size: 12px; }
.libraryFilters { display: grid; grid-template-columns: minmax(260px, 1.4fr) minmax(120px, 0.6fr) minmax(170px, 0.8fr) minmax(170px, 0.8fr) auto; gap: 10px; align-items: end; margin-bottom: 14px; padding: 12px; border: 1px solid var(--line); border-radius: 12px; background: var(--surface); }
.libraryFilters label { display: grid; gap: 6px; }
.libraryFilters label span { color: #394034; font-size: 12px; font-weight: 800; }
.libraryFilters input, .libraryFilters select { min-height: 38px; }
.libraryReset, .copyButton { min-height: 38px; border: 1px solid var(--line-strong); border-radius: 10px; background: var(--night); color: white; padding: 0 14px; font-size: 13px; font-weight: 760; }
.libraryReset { background: white; color: var(--ink); }
.libraryBody { display: grid; grid-template-columns: minmax(300px, 390px) minmax(0, 1fr); gap: 14px; align-items: start; min-height: 640px; }
.libraryList { display: grid; gap: 8px; max-height: calc(100vh - 236px); min-height: 640px; overflow: auto; padding-right: 5px; }
.libraryItem { display: grid; grid-template-columns: auto 1fr; gap: 6px 8px; align-items: center; text-align: left; border: 1px solid var(--line); border-radius: 10px; background: var(--surface); color: inherit; padding: 11px 12px; transition: border-color 140ms ease, box-shadow 140ms ease; }
.libraryItem:hover, .libraryItem.active { border-color: var(--accent); box-shadow: 0 0 0 2px rgba(13, 117, 102, 0.1); }
.libraryItem strong { grid-column: 1 / -1; font-size: 13.5px; line-height: 1.25; }
.libraryItem span:not(.libraryPill), .libraryItem small { color: var(--muted); font-size: 12px; min-width: 0; overflow: hidden; text-overflow: ellipsis; white-space: nowrap; }
.libraryItem small { text-align: right; }
.libraryPill { display: inline-flex; width: fit-content; align-items: center; border-radius: 999px; padding: 3px 8px; font-family: var(--font-mono); font-size: 10px; font-weight: 650; text-transform: uppercase; }
.libraryPill.prompt { background: #fff0e8; color: #b75526; }
.libraryPill.skill { background: #e7f0fb; color: #315f9a; }
.libraryDetail { min-height: 640px; max-height: calc(100vh - 236px); overflow: auto; border: 1px solid var(--line); border-radius: 12px; background: var(--surface); padding: 18px; }
.detailTop { display: flex; align-items: start; justify-content: space-between; gap: 16px; padding-bottom: 14px; border-bottom: 1px solid var(--line); margin-bottom: 14px; }
.detailMeta { display: flex; flex-wrap: wrap; align-items: center; gap: 7px; margin-bottom: 10px; color: var(--muted); font-size: 12px; }
.detailTop h2 { font-size: 24px; line-height: 1.14; }
.detailSummary { color: var(--muted); line-height: 1.5; font-size: 14px; margin-bottom: 14px; }
.detailBody { margin: 0; white-space: pre-wrap; overflow-wrap: anywhere; border: 1px solid var(--line); border-radius: 10px; background: #fbfbf9; color: #222426; padding: 14px; font-family: var(--font-mono); font-size: 12.5px; line-height: 1.62; }
.libraryLoading, .libraryError, .libraryEmpty { border: 1px solid var(--line); border-radius: 12px; background: var(--surface); padding: 22px; color: var(--muted); }
.libraryToast { position: fixed; right: 18px; bottom: 18px; z-index: 40; border: 1px solid var(--line); border-radius: 999px; background: var(--night); color: white; padding: 10px 14px; font-size: 13px; box-shadow: var(--shadow); }
@media (max-width: 980px) {
  .libraryHeader { display: grid; }
  .libraryStats { min-width: 0; width: 100%; grid-template-columns: repeat(2, 1fr); }
  .libraryFilters { grid-template-columns: 1fr 1fr; }
  .librarySearch { grid-column: 1 / -1; }
  .libraryReset { width: 100%; }
  .libraryBody { grid-template-columns: 1fr; }
  .libraryList, .libraryDetail { max-height: none; min-height: auto; }
}
@media (max-width: 620px) {
  .libraryFilters { grid-template-columns: 1fr; }
  .libraryHeader h1 { font-size: 26px; }
  .detailTop { display: grid; }
}
`;
