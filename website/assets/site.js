"use strict";

const params = new URLSearchParams(location.search);
const labels = JSON.parse(document.body.dataset.copy);
const statusLine = document.getElementById("copy-status");
let statusTimer;

function setUpTabs(group) {
  const list = group.querySelector(".tabs");
  const tabs = [...list.querySelectorAll("[data-tab]")];
  list.setAttribute("role", "tablist");
  for (const tab of tabs) {
    tab.setAttribute("role", "tab");
    const panel = document.getElementById(tab.getAttribute("aria-controls"));
    panel.setAttribute("role", "tabpanel");
    panel.setAttribute("aria-labelledby", tab.id);
    panel.tabIndex = 0;
    tab.addEventListener("click", () => select(tab));
    tab.addEventListener("keydown", event => {
      const index = tabs.indexOf(tab);
      const next = {
        ArrowRight: (index + 1) % tabs.length,
        ArrowLeft: (index - 1 + tabs.length) % tabs.length,
        Home: 0, End: tabs.length - 1
      }[event.key];
      if (!Number.isInteger(next)) return;
      event.preventDefault();
      select(tabs[next]);
      tabs[next].focus();
    });
  }
  function select(active) {
    for (const tab of tabs) {
      const chosen = tab === active;
      tab.setAttribute("aria-selected", String(chosen));
      tab.tabIndex = chosen ? 0 : -1;
      // Stack dormant samples behind the current one so a longer command never moves the tabs.
      const panel = document.getElementById(tab.getAttribute("aria-controls"));
      panel.toggleAttribute(group.dataset.switcher === "sample" ? "inert" : "hidden", !chosen);
    }
  }
  const key = params.get(group.dataset.switcher);
  select(tabs.find(tab => tab.dataset.tab === key) || tabs[0]);
}

for (const group of document.querySelectorAll("[data-switcher]")) setUpTabs(group);

let latestCopy = 0;
for (const button of document.querySelectorAll(".copy")) {
  const code = button.closest(".command-block").querySelector("code");
  let reset;
  button.addEventListener("click", async () => {
    const request = ++latestCopy;
    clearTimeout(reset);
    clearTimeout(statusTimer);
    button.textContent = labels.copy;
    statusLine.textContent = "";

    let copied;
    try {
      await navigator.clipboard.writeText(code.textContent);
      copied = true;
    } catch {
      copied = false;
    }
    // A permission prompt may finish after another command was clicked.
    if (request !== latestCopy) return;
    if (copied) {
      button.textContent = labels.copied;
      statusLine.textContent = labels.copied;
      reset = setTimeout(() => { button.textContent = labels.copy; }, 2000);
    } else {
      window.getSelection()?.selectAllChildren(code);
      statusLine.textContent = labels.copy_error;
    }
    statusTimer = setTimeout(() => { statusLine.textContent = ""; }, 3500);
  });
}
document.body.classList.add("enhanced");

const video = document.querySelector("video");
const play = document.querySelector(".play");
const chapters = document.querySelector(".chapters");
const buttons = [...chapters.querySelectorAll("button")];
let active;
let requestedTime = 0;

function highlight(seconds) {
  const current = buttons.filter(button => Number(button.dataset.seek) <= seconds).pop();
  if (current !== active) {
    active?.removeAttribute("aria-current");
    current?.setAttribute("aria-current", "step");
    active = current;
  }
}

function openVideo(seconds, resumePaused = false) {
  play.hidden = true;
  video.controls = true;
  // Move one frame inside a chapter so browsers don't show the previous cue.
  requestedTime = resumePaused || !seconds ? seconds : seconds + 0.05;
  if (video.readyState >= 1) video.currentTime = requestedTime;
  highlight(requestedTime);
  if (resumePaused) {
    if (!video.readyState) {
      video.preload = "metadata";
      video.load();
    }
    return;
  }
  history.replaceState(history.state, "", "#tour");
  video.play().catch(() => {
    // Keep native controls and the download available if playback is blocked.
    video.controls = true;
  });
}

video.addEventListener("loadedmetadata", () => {
  if (requestedTime) video.currentTime = requestedTime;
  if (![...video.textTracks].some(track => track.mode === "showing")) {
    video.querySelector("track[default]").track.mode = "showing";
  }
}, { once: true });
video.addEventListener("timeupdate", () => highlight(video.currentTime));

const transcript = document.querySelector(".transcript");
function showTranscript() {
  music.hidden = true;
  const player = document.querySelector(".player");
  player.querySelector(".screen").hidden = true;
  // A cached page may still have the previous markup.
  const notice = player.querySelector(".media-error");
  if (notice) notice.hidden = false;
  play.hidden = true;
  chapters.hidden = true;
  transcript.open = true;
  for (const link of document.querySelectorAll("a[data-seek]")) {
    const step = document.getElementById("step-" + link.dataset.seek);
    link.href = "#" + (step || transcript).id;
    link.textContent = player.dataset.read || transcript.querySelector("summary").textContent;
    link.removeAttribute("data-seek");
    link.addEventListener("click", () => { transcript.open = true; });
  }
}

const music = document.querySelector(".music");
function syncMusic() {
  const on = !video.muted && video.volume > 0;
  music.setAttribute("aria-pressed", String(on));
  music.querySelector("span").textContent = on ? music.dataset.on : music.dataset.off;
}

const sources = [...video.querySelectorAll("source")];
if (sources.some(source => video.canPlayType(source.type))) {
  music.addEventListener("click", () => {
    if (video.volume === 0) {
      video.volume = 0.5;
      video.muted = false;
    } else {
      video.muted = !video.muted;
    }
    syncMusic();
  });
  video.addEventListener("volumechange", syncMusic);
  syncMusic();
  music.hidden = false;
  // A failed MP4 can still fall through to WebM. Source errors do not bubble.
  sources.at(-1).addEventListener("error", showTranscript, { once: true });
  video.addEventListener("error", showTranscript, { once: true });
  video.controls = false;
  chapters.hidden = false;
  play.hidden = false;
  highlight(0);
  const time = Number(params.get("t"));
  if (time > 0 && time < Number(video.dataset.duration)) openVideo(time, true);
  play.addEventListener("click", () => {
    openVideo(0);
    video.focus({ preventScroll: true });
    video.scrollIntoView({ block: "nearest" });
  });
  for (const control of document.querySelectorAll("[data-seek]")) {
    control.addEventListener("click", event => {
      if (!control.hasAttribute("data-seek") || event.metaKey || event.ctrlKey || event.altKey || event.shiftKey) return;
      event.preventDefault();
      openVideo(Number(control.dataset.seek));
      if (control.tagName === "A") video.focus({ preventScroll: true });
      if (control.tagName === "A" && innerHeight > video.clientHeight + 240) {
        document.getElementById("tour").scrollIntoView({ block: "start" });
      } else {
        video.scrollIntoView({ block: "nearest" });
      }
    });
  }
} else showTranscript();

// Carry only the visitor's selections. An ordinary visit never preloads a movie.
const language = document.querySelector(".language");
const destination = new URL(language.href);
language.addEventListener("click", () => {
  const target = new URL(destination);
  target.hash = location.hash;
  for (const group of document.querySelectorAll("[data-switcher]")) {
    const selected = group.querySelector('[aria-selected="true"]');
    if (selected !== group.querySelector("[data-tab]")) {
      target.searchParams.set(group.dataset.switcher, selected.dataset.tab);
    }
  }
  if (video.currentTime > 0 && !video.ended) target.searchParams.set("t", video.currentTime.toFixed(2));
  language.href = target.href;
});
