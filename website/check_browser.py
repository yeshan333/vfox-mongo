"""Exercise the built page in Chrome without touching the system clipboard."""

import os
from pathlib import Path
import shutil
import subprocess
import tempfile

SITE = Path(__file__).resolve().parents[1] / "_site"
PROBE = """
<script>
function checkFallback() {
  const player = document.querySelector(".player");
  const video = player.querySelector("video");
  const music = document.querySelector(".music");
  if (music.hidden || music.getAttribute("aria-pressed") !== "false" || !video.muted)
    throw Error("music must start muted");
  music.click();
  if (music.getAttribute("aria-pressed") !== "true" || video.muted || !video.paused)
    throw Error("enabling music should only change the sound");
  music.click();
  if (music.getAttribute("aria-pressed") !== "false" || !video.muted || !video.paused)
    throw Error("music did not turn off");
  const sources = player.querySelectorAll("source");
  const chapters = player.querySelector(".chapters");
  const transcript = document.querySelector(".transcript");
  const notice = player.querySelector(".media-error");
  const links = [...document.querySelectorAll("a[data-seek]")];
  const steps = links.map(link => link.dataset.seek);

  if (sources.length !== 2 || links.length !== 4 || chapters.hidden || !notice.hidden || transcript.open)
    throw Error("missing initial video controls");
  // A browser that skips MP4 can signal its failure more than once.
  sources[0].dispatchEvent(new Event("error"));
  sources[0].dispatchEvent(new Event("error"));
  if (chapters.hidden || player.querySelector(".play").hidden || !notice.hidden || transcript.open)
    throw Error("did not allow fallback to WebM");
  sources[1].dispatchEvent(new Event("error"));
  if (!music.hidden || !chapters.hidden || !player.querySelector(".screen").hidden || notice.hidden || !notice.textContent.trim())
    throw Error("unavailable player still active");
  if (!transcript.open || transcript.querySelectorAll("li").length !== 6 ||
      player.querySelectorAll("a[download]").length !== 4)
    throw Error("missing transcript or downloads");
  for (const [i, link] of links.entries()) {
    const target = document.querySelector(link.hash);
    if (link.hasAttribute("data-seek") || !transcript.contains(target) ||
        target.querySelector("time").dateTime !== "PT" + steps[i] + "S" ||
        link.textContent !== player.dataset.read)
      throw Error("incorrect transcript link");
    transcript.open = false;
    link.click();
    if (!transcript.open) throw Error("collapsed transcript was not reopened");
  }
}

document.addEventListener("DOMContentLoaded", async () => {
  const button = document.querySelector(".copy");
  const code = button.closest(".command-block").querySelector("code");
  const status = document.getElementById("copy-status");
  const labels = JSON.parse(document.body.dataset.copy);
  let payload, result;
  Object.defineProperty(navigator, "clipboard", { value: {
    writeText(text) { payload = text; return result; }
  }});
  const click = async (promise) => {
    payload = null;
    result = promise;
    button.click();
    await promise.catch(() => {});
    if (!code.textContent || payload !== code.textContent) throw Error("wrong command");
  };

  try {
    await click(Promise.resolve());
    if (button.textContent !== labels.copied || status.textContent !== labels.copied)
      throw Error("missing success");
    await click(Promise.reject(new DOMException("denied", "NotAllowedError")));
    if (button.textContent !== labels.copy || status.textContent !== labels.copy_error ||
        getSelection().toString() !== code.textContent) throw Error("stale success after rejection");

    let finish;
    const pending = click(new Promise(resolve => { finish = resolve; }));
    await click(Promise.reject(new DOMException("denied", "NotAllowedError")));
    finish();
    await pending;
    if (button.textContent !== labels.copy || status.textContent !== labels.copy_error)
      throw Error("late completion replaced a newer result");
    checkFallback();
    document.title = "browser checks passed";
  } catch (error) {
    document.title = error.message;
  }
});
</script>
"""


def check():
    chrome = os.environ.get("CHROME_BIN", "google-chrome")
    with tempfile.TemporaryDirectory(dir=SITE.parent) as tmp:
        site = shutil.copytree(SITE, Path(tmp) / "site")
        for route in ("index.html", "en/index.html"):
            page = site / route
            source = page.read_text(encoding="utf-8")
            page.write_text(source.replace("</body>", PROBE + "</body>"), encoding="utf-8")
            dom = subprocess.check_output(
                [chrome, "--headless", "--disable-background-networking", "--no-first-run",
                 f"--user-data-dir={tmp}/profile", "--dump-dom", page.as_uri()],
                encoding="utf-8", timeout=40,
            )
            title = dom.partition("<title>")[2].partition("</title>")[0]
            if title != "browser checks passed":
                raise RuntimeError(f"{route}: browser checks failed ({title})")
            print(f"{route}: {title}")


if __name__ == "__main__":
    check()
