"""Build the chapter navigation, terminal examples and timed text from one timeline."""

from hashlib import sha256
from html import escape
import json
import re


def rendered_asset(root, name):
    path = root / "assets" / name
    if not path.is_file() or not path.stat().st_size:
        raise ValueError(
            f"Missing {name}. Run npm ci --prefix website --ignore-scripts "
            "and then node website/render-tour.js from the repository root."
        )
    return path


def load_tour(root):
    source = (root / "tour.json").read_bytes()
    poster = rendered_asset(root, "tour.webp").read_bytes()
    marker = f"tour.json:{sha256(source).hexdigest()} poster:{sha256(poster).hexdigest()}".encode()
    marker += b" music.js:" + sha256((root / "music.js").read_bytes()).hexdigest().encode("ascii")
    for name in ("tour.mp4", "tour.webm"):
        if marker not in rendered_asset(root, name).read_bytes():
            raise ValueError(f"{name} is out of sync. Run node website/render-tour.js")
    return json.loads(source)


def clock(seconds):
    return f"{seconds // 60:02}:{seconds % 60:02}"


def chapters(tour, messages):
    steps, duration = tour["steps"], tour["duration"]
    if not steps or steps[0]["at"] != 0 or type(duration) is not int or not 0 < duration < 3600:
        raise ValueError("Start at zero and keep the tour under one hour")
    seen = set()
    for step, following in zip(steps, steps[1:] + [{"at": duration}]):
        key = step["id"]
        if not re.fullmatch("[a-z][a-z0-9_]*", key) or key in seen:
            raise ValueError(f"Invalid or duplicate chapter id {key}")
        seen.add(key)
        start, end = step["at"], following["at"]
        if type(start) is not int or not start < end:
            raise ValueError("Chapter times must increase and fit the video")
        title, cue = messages.pop("chapter_" + key), messages.pop("cue_" + key)
        if any(not value.strip() or value.splitlines() != [value]
               for value in (title, cue)):
            raise ValueError(f"Expected a single non-empty line for {key}")
        yield step, end, escape(title), escape(cue, quote=False)
    if not {"server", "shell", "offline"} <= seen:
        raise ValueError("The three command samples need matching chapters")


def protect_versions(markup):
    # Cloudflare can mistake mongo@8.0.6 for an email and hide it without JS.
    return f"<!--email_off-->{markup}<!--/email_off-->" if "@" in markup else markup


def shell_html(command):
    # Keep -- and --flags together on narrow screens. Allow breaks in long calls.
    escaped = escape(command).replace("(", "(<wbr>")
    return protect_versions(re.sub(r"(?<!\S)--[\w-]*", r"<span>\g<0></span>", escaped))


def render_tour(tour, messages, track):
    """Return HTML for the three views of the same escaped terminal content."""
    cues = ["WEBVTT\n"]
    menu, transcript, samples = [], [], []
    copy = f'<button class="copy" type="button">{escape(messages["copy"])}</button>'
    for step, end, title, cue in chapters(tour, messages):
        key, at = step["id"], step["at"]
        time = clock(at)
        cues.append(f"00:{time}.000 --> 00:{clock(end)}.000\n{cue}\n")
        menu.append(
            f'<li><button type="button" data-seek="{at}"><time datetime="PT{at}S">{time}</time>'
            f'<span>{title}</span></button></li>'
        )
        terminal = ""
        if step["command"]:
            output = protect_versions(escape(step["output"]))
            terminal = (
                f'<div class="command-block"><div class="command-title"><span>Bash</span>{copy}</div>'
                f'<pre><code>{shell_html(step["command"])}</code></pre>'
                f'<samp><span>{escape(messages["result"])}</span>{output}</samp></div>'
            )
        transcript.append(
            f'<li id="step-{at}"><h3><time datetime="PT{at}S">{time}</time> {title}</h3><p>{cue}</p>{terminal}</li>'
        )
        if key in {"server", "shell", "offline"}:
            samples.append(
                f'<section data-panel="{key}" id="sample-{key}"><h3>{title}</h3>{terminal}'
                f'<a href="#tour" data-seek="{at}">{escape(messages["sample_more"])}'
                f' <time datetime="PT{at}S">{time}</time> <span aria-hidden="true">↘</span></a></section>'
            )
    track.write_text("\n".join(cues), encoding="utf-8")
    return {"chapters_html": "\n".join(menu), "transcript_html": "\n".join(transcript),
            "samples_html": "\n".join(samples)}
