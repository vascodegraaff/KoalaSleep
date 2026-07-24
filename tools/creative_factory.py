#!/usr/bin/env python3
"""Koala Sleep AI creative prompt factory.

Generates paste-ready prompt sheets for Seedance/Superscale/usefastlane-style
video generation from a repo-backed character bible and concept recipe file.
The module intentionally has no third-party dependencies so it can run anywhere
with Python 3.
"""

from __future__ import annotations

import argparse
import csv
import json
from datetime import datetime
from pathlib import Path
from typing import Any, Iterable

DEFAULT_RECIPES_PATH = Path("marketing/ai-creative-system/creative-recipes.json")


def load_system(path: str | Path = DEFAULT_RECIPES_PATH) -> dict[str, Any]:
    """Load the creative system JSON file."""
    recipe_path = Path(path)
    with recipe_path.open("r", encoding="utf-8") as handle:
        return json.load(handle)


def _lookup(system: dict[str, Any], collection: str, item_id: str, label: str) -> dict[str, Any]:
    items = system.get(collection, {})
    if item_id not in items:
        available = ", ".join(sorted(items)) or "none"
        raise ValueError(f"Unknown {label} '{item_id}'. Available: {available}")
    return items[item_id]


def _safe_index(items: list[Any], index: int, label: str) -> Any:
    if not items:
        raise ValueError(f"No {label} are defined for this concept")
    return items[index % len(items)]


def _bullet_lines(values: Iterable[str]) -> str:
    return "\n".join(f"- {value}" for value in values)


def _beat_lines(beats: Iterable[dict[str, str]]) -> str:
    lines: list[str] = []
    for beat in beats:
        time = beat.get("time", "")
        visual = beat.get("visual", "")
        caption = beat.get("caption", "")
        lines.append(f"- {time}: {visual} | on-screen text: {caption}")
    return "\n".join(lines)


def build_prompt(
    system: dict[str, Any],
    *,
    concept_id: str,
    character_id: str,
    style_id: str = "ultra_realistic_ugc",
    hook_index: int = 0,
    cta: str | None = None,
    seed: int | None = None,
    duration_seconds: int | None = None,
) -> str:
    """Build a paste-ready Seedance/Superscale prompt for one creative variant."""
    concept = _lookup(system, "concepts", concept_id, "concept_id")
    character = _lookup(system, "characters", character_id, "character_id")
    style = _lookup(system, "styles", style_id, "style_id")
    brand = system.get("brand", {})

    hooks = concept.get("hooks", [])
    hook = _safe_index(hooks, hook_index, "hooks")
    selected_cta = cta or _safe_index(system.get("ctas", []), hook_index, "CTAs")
    duration = duration_seconds or concept.get("default_duration_seconds", 12)
    seed_line = f"\nSeed: {seed}" if seed is not None else ""

    locked_traits = _bullet_lines(character.get("locked_traits", []))
    camera_rules = _bullet_lines(style.get("camera_rules", []))
    app_moments = _bullet_lines(concept.get("app_moments", []))
    product_truths = _bullet_lines(brand.get("product_truths", []))
    guardrails = _bullet_lines(brand.get("claim_guardrails", []))
    reference_assets = _bullet_lines(character.get("reference_assets", [])) or "- none"
    beats = _beat_lines(concept.get("beats", []))

    return f"""Seedance/Superscale prompt — {brand.get('name', 'Koala Sleep')} / {concept.get('name', concept_id)}

{style.get('prompt_prefix', '')}. {duration}s. Use a single coherent shot sequence with native ad pacing, readable captions, and a clear app reveal.

Hook / first frame:
\"{hook}\"

Locked character: {character.get('name', character_id)} ({character.get('type', 'character')})
Keep these traits consistent in every frame:
{locked_traits}
Reference assets to attach when the generator supports them:
{reference_assets}

Shot beats:
{beats}

Koala app moments to show or composite:
{app_moments}

Camera and realism rules:
{camera_rules}
- real phone-video imperfections are welcome: tiny focus breathing, handheld micro-motion, natural skin texture if a human appears, realistic room/car/bedroom lighting
- keep UI inserts sharp and legible; never invent clinical dashboards or scary red score screens unless the beat explicitly says it is a generic old-app mock

Audio direction:
{concept.get('audio_direction', 'soft, native social-video audio bed; video must still work muted')}

Brand truths to preserve:
{product_truths}

CTA/end card:
\"{selected_cta}\"

Compliance guardrails:
{guardrails}

Negative prompt:
{style.get('negative_prompt', '')}{seed_line}
""".strip()


def make_batch(
    system: dict[str, Any],
    *,
    concept_ids: list[str],
    character_ids: list[str],
    style_id: str = "ultra_realistic_ugc",
    out_dir: str | Path,
    seed: int = 1000,
) -> dict[str, Any]:
    """Create a batch directory with Markdown, CSV, and JSON prompt outputs."""
    output_path = Path(out_dir)
    output_path.mkdir(parents=True, exist_ok=True)

    items: list[dict[str, Any]] = []
    sequence = 0
    for concept_id in concept_ids:
        concept = _lookup(system, "concepts", concept_id, "concept_id")
        hooks = concept.get("hooks", [])
        if not hooks:
            raise ValueError(f"Concept '{concept_id}' has no hooks")
        for character_id in character_ids:
            # Validate once before generating every hook.
            _lookup(system, "characters", character_id, "character_id")
            for hook_index, hook in enumerate(hooks):
                item_seed = seed + sequence
                prompt = build_prompt(
                    system,
                    concept_id=concept_id,
                    character_id=character_id,
                    style_id=style_id,
                    hook_index=hook_index,
                    seed=item_seed,
                )
                items.append(
                    {
                        "id": f"{concept_id}__{character_id}__h{hook_index + 1}",
                        "concept_id": concept_id,
                        "character_id": character_id,
                        "style_id": style_id,
                        "hook_index": hook_index,
                        "hook": hook,
                        "seed": item_seed,
                        "prompt": prompt,
                    }
                )
                sequence += 1

    manifest = {
        "created_at": datetime.now().isoformat(timespec="seconds"),
        "brand": system.get("brand", {}).get("name", "Koala Sleep"),
        "style_id": style_id,
        "items": items,
    }

    _write_markdown(output_path / "prompt_sheet.md", manifest, system)
    _write_csv(output_path / "prompts.csv", items)
    (output_path / "batch.json").write_text(json.dumps(manifest, indent=2), encoding="utf-8")
    return manifest


def _write_markdown(path: Path, manifest: dict[str, Any], system: dict[str, Any]) -> None:
    lines = [
        f"# {manifest['brand']} AI Creative Prompt Sheet",
        "",
        f"Generated: {manifest['created_at']}",
        "",
        "## Workflow",
        "",
        "1. Attach any listed reference assets in Superscale/usefastlane/Seedance when supported.",
        "2. Paste one prompt per video variant.",
        "3. Export 9:16 MP4 and save it beside the generated batch manifest.",
        "4. Review against the character bible before uploading to Meta/TikTok.",
        "",
        "## Variants",
        "",
    ]
    for item in manifest["items"]:
        concept = system["concepts"][item["concept_id"]]
        character = system["characters"][item["character_id"]]
        lines.extend(
            [
                f"### {item['id']}",
                "",
                f"- Concept: {concept.get('name', item['concept_id'])}",
                f"- Character: {character.get('name', item['character_id'])}",
                f"- Hook: {item['hook']}",
                f"- Seed: {item['seed']}",
                "",
                "```text",
                item["prompt"],
                "```",
                "",
            ]
        )
    path.write_text("\n".join(lines), encoding="utf-8")


def _write_csv(path: Path, items: list[dict[str, Any]]) -> None:
    with path.open("w", encoding="utf-8", newline="") as handle:
        writer = csv.DictWriter(
            handle,
            fieldnames=["id", "concept_id", "character_id", "style_id", "hook_index", "hook", "seed", "prompt"],
        )
        writer.writeheader()
        writer.writerows(items)


def _all_ids(system: dict[str, Any], collection: str) -> list[str]:
    return sorted(system.get(collection, {}).keys())


def _slug(value: str) -> str:
    return "".join(ch.lower() if ch.isalnum() else "-" for ch in value).strip("-").replace("--", "-")


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(description="Generate Koala Sleep AI creative prompts")
    parser.add_argument("--recipes", default=str(DEFAULT_RECIPES_PATH), help="Path to creative-recipes.json")
    subparsers = parser.add_subparsers(dest="command", required=True)

    subparsers.add_parser("list", help="List available concepts, characters, and styles")

    make = subparsers.add_parser("make", help="Generate a prompt batch")
    make.add_argument("--concept", action="append", dest="concepts", help="Concept ID; repeatable. Defaults to all concepts.")
    make.add_argument("--character", action="append", dest="characters", help="Character ID; repeatable. Defaults to kappy_plush.")
    make.add_argument("--style", default="ultra_realistic_ugc", help="Style ID")
    make.add_argument("--seed", type=int, default=1000, help="Starting seed for variants")
    make.add_argument("--out", help="Output directory for generated batch")
    return parser


def main(argv: list[str] | None = None) -> int:
    parser = build_parser()
    args = parser.parse_args(argv)
    system = load_system(args.recipes)

    if args.command == "list":
        print("Concepts:")
        for concept_id in _all_ids(system, "concepts"):
            print(f"  {concept_id}: {system['concepts'][concept_id].get('name', '')}")
        print("\nCharacters:")
        for character_id in _all_ids(system, "characters"):
            print(f"  {character_id}: {system['characters'][character_id].get('name', '')}")
        print("\nStyles:")
        for style_id in _all_ids(system, "styles"):
            print(f"  {style_id}: {system['styles'][style_id].get('name', '')}")
        return 0

    if args.command == "make":
        concept_ids = args.concepts or _all_ids(system, "concepts")
        character_ids = args.characters or ["kappy_plush"]
        out_dir = args.out
        if not out_dir:
            date = datetime.now().strftime("%Y-%m-%d")
            concept_slug = _slug("-".join(concept_ids[:2])) or "batch"
            out_dir = f"marketing/ai-creative-system/batches/{date}-{concept_slug}"
        manifest = make_batch(
            system,
            concept_ids=concept_ids,
            character_ids=character_ids,
            style_id=args.style,
            out_dir=out_dir,
            seed=args.seed,
        )
        print(f"Wrote {len(manifest['items'])} prompt variants to {out_dir}")
        return 0

    parser.error("Unknown command")
    return 2


if __name__ == "__main__":
    raise SystemExit(main())
