"""Keep the rendered walkthrough, both captions and shell examples in sync."""

import html
import json
import re
from pathlib import Path
import shutil
import tempfile
import unittest

from walkthrough import load_tour, render_tour


ROOT = Path(__file__).resolve().parent


class WalkthroughTests(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory(dir=ROOT.parent)
        self.addCleanup(folder.cleanup)
        self.scratch = Path(folder.name)
        self.track = self.scratch / "tour.vtt"
        self.tour = load_tour(ROOT)
        self.messages = {"copy": "Copy", "result": "Output", "sample_more": "Watch"}
        for step in self.tour["steps"]:
            self.messages["chapter_" + step["id"]] = step["title"]
            self.messages["cue_" + step["id"]] = f"See <{step['id']}> & try."

    def test_clean_checkout_explains_how_to_generate_missing_media(self):
        shutil.copy(ROOT / "tour.json", self.scratch)
        shutil.copy(ROOT / "music.js", self.scratch)
        assets = self.scratch / "assets"
        assets.mkdir()
        for name in ("tour.webp", "tour.mp4", "tour.webm"):
            with self.subTest(name=name):
                with self.assertRaisesRegex(ValueError, f"Missing {name}.*npm ci.*render-tour"):
                    load_tour(self.scratch)
                shutil.copy(ROOT / "assets" / name, assets)

    def test_downloads_require_current_timeline_poster_and_music(self):
        shutil.copy(ROOT / "tour.json", self.scratch)
        shutil.copy(ROOT / "music.js", self.scratch)
        files = self.scratch / "assets"
        shutil.copytree(ROOT / "assets", files)
        for path in (
            files / "tour.webp", files / "tour.mp4", files / "tour.webm",
            self.scratch / "tour.json", self.scratch / "music.js",
        ):
            with self.subTest(asset=path.name):
                original = path.read_bytes()
                path.write_bytes(b"{}" if path.suffix == ".json" else b"stale")
                with self.assertRaisesRegex(ValueError, "out of sync"):
                    load_tour(self.scratch)
                path.write_bytes(original)

    def test_cues_escape_markup_and_transcribe_the_exact_commands(self):
        rendered = render_tour(self.tour, self.messages, self.track)
        vtt = self.track.read_text()
        self.assertIn("See &lt;intro&gt; &amp; try.", vtt)
        self.assertIn("See &lt;intro&gt; &amp; try.", rendered["transcript_html"])
        transcript = re.sub(r"</?span>|<wbr>", "", rendered["transcript_html"])
        samples = re.sub(r"</?span>|<wbr>", "", rendered["samples_html"])
        self.assertIn("<span>--</span> mongod <span>--version</span>", rendered["transcript_html"])
        for step in self.tour["steps"][1:]:
            self.assertIn(html.escape(step["command"]), transcript)
            self.assertIn(html.escape(step["output"]), rendered["transcript_html"])
        for step in self.tour["steps"]:
            if step["id"] in ("server", "shell", "offline"):
                self.assertIn(html.escape(step["command"]), samples)
                self.assertIn(html.escape(step["output"]), rendered["samples_html"])

    def test_invalid_times_do_not_produce_a_partial_track(self):
        for index, value in [(0, 1), (1, 0), (1, 0.5), (-1, self.tour["duration"])]:
            with self.subTest(index=index, value=value):
                tour = json.loads((ROOT / "tour.json").read_text())
                tour["steps"][index]["at"] = value
                with self.assertRaisesRegex(ValueError, "zero|increase"):
                    render_tour(tour, self.messages.copy(), self.track)
                self.assertFalse(self.track.exists())

    def test_empty_or_multiline_captions_break_webvtt(self):
        for invalid in (" ", "a\n\nb", "a\rb"):
            with self.subTest(caption=invalid):
                self.messages["cue_install"] = invalid
                with self.assertRaisesRegex(ValueError, "single non-empty line"):
                    render_tour(self.tour, self.messages.copy(), self.track)
