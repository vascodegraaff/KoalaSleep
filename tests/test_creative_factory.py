import csv
import json
import sys
from pathlib import Path
from tempfile import TemporaryDirectory
import unittest

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))

import importlib.util

MODULE_PATH = ROOT / "tools" / "creative_factory.py"
spec = importlib.util.spec_from_file_location("creative_factory", MODULE_PATH)
creative_factory = importlib.util.module_from_spec(spec)
spec.loader.exec_module(creative_factory)


SAMPLE_SYSTEM = {
    "brand": {
        "name": "Koala Sleep",
        "product_truths": ["free", "phone-first", "gentle sleep score"],
        "claim_guardrails": ["wellness app, not a medical device", "no diagnosis claims"],
    },
    "characters": {
        "kappy_plush": {
            "name": "Kappy",
            "type": "mascot",
            "locked_traits": [
                "round lavender-gray baby koala",
                "oversized ears with pink-purple inner ears",
                "large dark navy oval nose",
                "sleepy half-lidded eyes",
            ],
            "reference_assets": ["docs/assets/koala-character.png"],
        },
        "maya_ugc": {
            "name": "Maya",
            "type": "human_ugc",
            "locked_traits": ["late-20s woman", "warm brown hair", "soft natural makeup"],
            "reference_assets": [],
        },
    },
    "styles": {
        "ultra_realistic_ugc": {
            "name": "Ultra-realistic UGC",
            "prompt_prefix": "Ultra-realistic vertical 9:16 phone video, native TikTok/Reels energy",
            "camera_rules": ["handheld iPhone selfie camera", "natural available light"],
            "negative_prompt": "no AI face warping, no extra fingers, no unreadable UI, no medical diagnosis claims",
        }
    },
    "ctas": ["Track tonight, free", "Meet Kappy"],
    "concepts": {
        "score_without_shame": {
            "name": "A sleep score that doesn't shame you",
            "pillar": "Anti-shame sleep tracking",
            "default_duration_seconds": 14,
            "hooks": [
                "every morning my old sleep app told me I failed",
                "your sleep score should not bully you",
            ],
            "beats": [
                {"time": "0.0-2.0s", "visual": "creator in bed with morning light, looking tired", "caption": "old app: you failed again"},
                {"time": "2.0-5.0s", "visual": "cut to Koala's gentle score and Kappy", "caption": "Koala: here's what happened, kindly"},
            ],
            "app_moments": ["Stats gentle score", "Home with Kappy"],
            "audio_direction": "soft spoken confession over quiet morning room tone",
        }
    },
}


class CreativeFactoryTests(unittest.TestCase):
    def test_build_seedance_prompt_uses_locked_character_and_guardrails(self):
        prompt = creative_factory.build_prompt(
            SAMPLE_SYSTEM,
            concept_id="score_without_shame",
            character_id="kappy_plush",
            style_id="ultra_realistic_ugc",
            hook_index=1,
            cta="Meet Kappy",
            seed=1042,
        )

        self.assertIn("Ultra-realistic vertical 9:16 phone video", prompt)
        self.assertIn("Kappy", prompt)
        self.assertIn("round lavender-gray baby koala", prompt)
        self.assertIn("your sleep score should not bully you", prompt)
        self.assertIn("Seedance/Superscale prompt", prompt)
        self.assertIn("no medical diagnosis claims", prompt)
        self.assertIn("Seed: 1042", prompt)

    def test_make_batch_exports_markdown_csv_and_json(self):
        with TemporaryDirectory() as tmp:
            out_dir = Path(tmp) / "batch"
            manifest = creative_factory.make_batch(
                SAMPLE_SYSTEM,
                concept_ids=["score_without_shame"],
                character_ids=["kappy_plush", "maya_ugc"],
                style_id="ultra_realistic_ugc",
                out_dir=out_dir,
                seed=2000,
            )

            self.assertEqual(len(manifest["items"]), 4)  # 1 concept x 2 chars x 2 hooks
            self.assertTrue((out_dir / "prompt_sheet.md").exists())
            self.assertTrue((out_dir / "prompts.csv").exists())
            self.assertTrue((out_dir / "batch.json").exists())

            with (out_dir / "prompts.csv").open(newline="") as handle:
                rows = list(csv.DictReader(handle))
            self.assertEqual(len(rows), 4)
            self.assertEqual(rows[0]["concept_id"], "score_without_shame")
            self.assertIn("Seedance/Superscale prompt", rows[0]["prompt"])

            saved_manifest = json.loads((out_dir / "batch.json").read_text())
            self.assertEqual(saved_manifest["items"][0]["seed"], 2000)

    def test_unknown_ids_raise_helpful_errors(self):
        with self.assertRaisesRegex(ValueError, "Unknown concept_id 'missing'"):
            creative_factory.build_prompt(
                SAMPLE_SYSTEM,
                concept_id="missing",
                character_id="kappy_plush",
                style_id="ultra_realistic_ugc",
            )

        with self.assertRaisesRegex(ValueError, "Unknown character_id 'ghost'"):
            creative_factory.build_prompt(
                SAMPLE_SYSTEM,
                concept_id="score_without_shame",
                character_id="ghost",
                style_id="ultra_realistic_ugc",
            )


if __name__ == "__main__":
    unittest.main()
