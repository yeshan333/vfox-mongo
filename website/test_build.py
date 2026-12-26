"""Check the actual, script-free HTML and captions that Pages deploys."""

import html
from html.parser import HTMLParser
import json
from pathlib import Path
import re
import tempfile
import unittest

import build


class Markup(HTMLParser):
    def __init__(self, path):
        super().__init__()
        self.attrs = []
        self.feed(path.read_text(encoding="utf-8"))

    def handle_starttag(self, tag, attrs):
        self.attrs.append((tag, dict(attrs)))

    def tags(self, tag):
        return [a for name, a in self.attrs if name == tag]


class PublishedTourTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        folder = tempfile.TemporaryDirectory(dir=build.ROOT.parent)
        cls.addClassCleanup(folder.cleanup)
        cls.site = Path(folder.name)
        build.build(cls.site, "http://shansan.top/vfox-mongo/")
        cls.steps = json.loads((build.ROOT / "tour.json").read_text())["steps"]

    def pages(self):
        for locale, lang, suffix in (("zh", "zh-CN", ""), ("en", "en", "en/")):
            path = self.site / suffix / "index.html"
            yield locale, lang, suffix, path, Markup(path)

    def test_locale_default_and_both_formats_resolve_from_each_route(self):
        for locale, lang, suffix, path, page in self.pages():
            with self.subTest(route=suffix):
                self.assertEqual(page.tags("html")[0]["lang"], lang)
                canonical, = [a["href"] for a in page.tags("link") if a["rel"] == "canonical"]
                self.assertEqual(canonical, "https://shansan.top/vfox-mongo/" + suffix)
                video, = page.tags("video")
                self.assertIn("controls", video)
                self.assertIn("muted", video)
                self.assertNotIn("autoplay", video)
                self.assertEqual(video["preload"], "none")
                self.assertTrue((path.parent / video["poster"]).is_file())
                self.assertEqual(
                    [a["type"] for a in page.tags("source")],
                    ['video/mp4; codecs="avc1.64001f, mp4a.40.2"', 'video/webm; codecs="vp9, opus"'],
                )
                tracks = page.tags("track")
                self.assertEqual({t["srclang"] for t in tracks}, {"en", "zh-CN"})
                self.assertEqual([t["srclang"] for t in tracks if "default" in t], [lang])
                downloads = [a for a in page.tags("a") if "download" in a]
                self.assertEqual(
                    [a["href"] for a in downloads],
                    [item["src"] for item in page.tags("source") + tracks],
                )
                self.assertEqual(
                    [a["download"] for a in downloads],
                    ["vfox-mongo.mp4", "vfox-mongo.webm"] + [f"vfox-mongo-{t['srclang'][:2]}.vtt" for t in tracks],
                )
                for link, track in zip(downloads[2:], tracks, strict=True):
                    self.assertEqual(link["lang"], track["srclang"])
                    self.assertEqual(link["hreflang"], track["srclang"])
                for item in page.tags("source") + tracks:
                    media = (path.parent / item["src"]).resolve()
                    self.assertEqual(media.parent, (self.site / "assets").resolve())
                    self.assertTrue(media.is_file())
                    if "srclang" in item:
                        self.assertEqual(media.name, "tour." + item["srclang"][:2] + ".vtt")

    def test_captions_follow_the_same_chapters_and_locale_as_the_transcript(self):
        for locale, _, _, path, page in self.pages():
            with self.subTest(locale=locale):
                messages = json.loads((build.ROOT / "locales" / f"{locale}.json").read_text(encoding="utf-8"))
                track = (self.site / "assets" / f"tour.{locale}.vtt").read_text(encoding="utf-8")
                cues = track.strip().split("\n\n")
                self.assertEqual(cues.pop(0), "WEBVTT")
                self.assertEqual(len(cues), len(self.steps))
                transcript = html.unescape(path.read_text(encoding="utf-8").split('id="transcript"')[1].split("</details>")[0])
                self.assertEqual([int(b["data-seek"]) for b in page.tags("button") if "data-seek" in b],
                                 [step["at"] for step in self.steps])
                previous_end = "00:00:00.000"
                for step, cue in zip(self.steps, cues):
                    times, text = cue.splitlines()
                    start, end = times.split(" --> ")
                    self.assertEqual(start, previous_end)
                    self.assertEqual(start, f"00:{step['at'] // 60:02}:{step['at'] % 60:02}.000")
                    self.assertEqual(html.unescape(text), messages["cue_" + step["id"]])
                    self.assertIn(html.unescape(text), transcript)
                    previous_end = end
                seconds = int(page.tags("video")[0]["data-duration"])
                self.assertEqual(previous_end, f"00:{seconds // 60:02}:{seconds % 60:02}.000")

    def test_tab_and_fragment_targets_exist_without_javascript(self):
        for _, _, suffix, _, page in self.pages():
            with self.subTest(route=suffix):
                targets = [a["id"] for _, a in page.attrs if "id" in a]
                self.assertEqual(len(set(targets)), len(targets))
                self.assertIn("tour", targets)
                for anchor in page.tags("a"):
                    if anchor["href"].startswith("#"):
                        self.assertIn(anchor["href"][1:], targets)
                panels = {a["id"]: a for a in page.tags("section") if "data-panel" in a}
                self.assertEqual({a["data-panel"] for a in panels.values()},
                                 {"server", "shell", "offline", "vfox", "mise"})
                for tab in page.tags("button"):
                    if "data-tab" in tab:
                        panel = panels[tab["aria-controls"]]
                        self.assertEqual(tab["data-tab"], panel["data-panel"])
                        self.assertNotIn("hidden", panel)

    def test_version_pins_remain_readable_without_cloudflare_javascript(self):
        def contents(source, pattern):
            blocks = re.findall(pattern, source, flags=re.S)
            return [html.unescape(re.sub(r"<[^>]+>", "", block)) for block in blocks]

        config = json.loads((build.ROOT / "site.json").read_text())
        commands = [value for key, value in config.items() if key.endswith("_code")]
        commands += [step["command"] for step in self.steps if step["command"]]
        commands += [step["command"] for step in self.steps if step["id"] in {"server", "shell", "offline"}]
        terminal = commands + [step["output"] for step in self.steps]
        pins = [line for line in terminal if "@" in line]
        for _, _, suffix, path, _ in self.pages():
            with self.subTest(route=suffix):
                source = path.read_text(encoding="utf-8")
                self.assertCountEqual(contents(source, r"<code>(.*?)</code>"), commands)
                # Only the versioned commands and their output should opt out.
                self.assertCountEqual(contents(source, r"<!--email_off-->(.*?)<!--/email_off-->"), pins)
