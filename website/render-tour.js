"use strict";

// The Pages build renders both videos and the artwork before generating localized HTML.
const { createCanvas, Image } = require("@napi-rs/canvas");
const { spawn } = require("node:child_process");
const { music } = require("./music");
const { createHash } = require("node:crypto");
const { once } = require("node:events");
const { readFileSync, renameSync, writeFileSync } = require("node:fs");
const { join } = require("node:path");

const timeline = readFileSync(join(__dirname, "tour.json"));
const { steps, duration } = JSON.parse(timeline);
const assets = join(__dirname, "assets");
const canvas = createCanvas(1280, 720);
const ctx = canvas.getContext("2d");
const fps = 24;
const ink = "#edfff9";
const green = "#60ff9b";
const mono = '"Menlo", "DejaVu Sans Mono", monospace';
const clamp = x => Math.max(0, Math.min(1, x));
const ease = x => 1 - (1 - clamp(x)) ** 3;

function text(value, x, y, size, color = ink, weight = 500) {
  ctx.font = weight + " " + size + "px " + mono;
  ctx.fillStyle = color;
  if (ctx.measureText(value).width > 1230 - x) throw new Error("Line too wide: " + value);
  ctx.fillText(value, x, y);
}

function box(x, y, w, h, radius, fill) {
  ctx.beginPath();
  ctx.roundRect(x, y, w, h, radius);
  ctx.fillStyle = fill;
  ctx.fill();
}

function oval(x, y, w, h, fill) {
  ctx.beginPath();
  ctx.ellipse(x, y, w, h, 0, 0, 2 * Math.PI);
  ctx.fillStyle = fill;
  ctx.fill();
}

function gradient(x, y, endX, endY, colors) {
  const g = ctx.createLinearGradient(x, y, endX, endY);
  colors.forEach((color, i) => g.addColorStop(i / (colors.length - 1), color));
  return g;
}

// Three independent brushed-metal disks and their status lights.
function server(time) {
  const sides = gradient(-170, 0, 170, 0, ["#0a544b", "#158672", "#08453e", "#002c30", "#126e5a"]);
  const top = gradient(-160, -65, 160, 60, ["#bdffbb", "#23ee87", "#0da56e"]);
  for (let i = 0; i < 3; i++) {
    const arrival = ease((time - i * 0.14) / 0.85);
    const y = 110 - i * 110 - 120 * (1 - arrival) + 6 * Math.sin(time * 2 - i * 0.65);
    ctx.globalAlpha = arrival;
    oval(0, y + 84, 170, 63, "#3cf295");
    oval(0, y + 80, 170, 63, sides);
    box(-170, y, 340, 80, 0, sides);
    oval(0, y, 170, 63, "#80ffbf");
    oval(0, y - 4, 170, 63, i === 2 ? top : "#0faf74");
    if (i === 2) {
      oval(0, y - 5, 108, 39, "#005b4d66");
      oval(0, y - 3, 105, 37, top);
    }
    for (let j = 0; j < 3; j++) {
      oval(-121 + j * 21, y + 81 + 6 * j, 5, 6, j === 0 ? ink : "#57efa5");
    }
  }
  ctx.globalAlpha = 1;
}

function cover(logo, time) {
  const glow = ctx.createRadialGradient(970, 290, 40, 970, 290, 825);
  glow.addColorStop(0, "#176858");
  glow.addColorStop(0.55, "#054139");
  glow.addColorStop(1, "#01252b");
  box(0, 0, 1280, 720, 0, glow);
  for (let x = 26; x < 1280; x += 36) {
    for (let y = 24; y < 720; y += 36) box(x, y, 2, 2, 1, "#aeffdc42");
  }
  ctx.save();
  ctx.translate(946, 290);
  for (const r of [237, 293, 354]) {
    ctx.beginPath();
    ctx.ellipse(0, 30, r, r * 0.7, -0.75, 0, Math.PI * 2);
    ctx.strokeStyle = "#8bffc43a";
    ctx.lineWidth = 2;
    ctx.stroke();
  }
  server(time);
  ctx.translate(29, 72 + 70 * (1 - ease((time - 0.5) / 0.65)) + 5 * Math.cos(2 * time));
  ctx.rotate(-0.085);
  box(0, 0, 242, 180, 20, "#a0ffce");
  box(3, 3, 236, 174, 18, "#04262c");
  for (let i = 0; i < 3; i++) oval(25 + 18 * i, 24, 5, 5, "#77cfa8");
  text(">", 35, 135, 86, green, 700);
  box(110, 127, 66, 10, 3, ink);
  ctx.restore();
  ctx.save();
  ctx.translate(72, 24 * (1 - ease(time / 0.6)));
  text("vfox-mongo", 0, 137, 32, green);
  ctx.drawImage(logo, 0, 209, 555, 140);
  text("+ mongosh", 0, 443, 82, green, 700);
  text("macOS  /  Bash", 0, 555, 30, "#b4ded4");
  ctx.restore();
}

function chapter(i, elapsed) {
  const { title, command, output } = steps[i];
  box(0, 0, 1280, 720, 0, "#01252b");
  text("vfox-mongo", 60, 64, 30, green);
  text("0" + i + " / 0" + (steps.length - 1), 765, 60, 26, "#b4ded4");
  for (let n = 1; n < steps.length; n++) {
    box(860 + n * 61, 43, 48, 8, 4, n <= i ? green : "#225453");
  }
  text(title, 55, 164 + 15 * (1 - ease(elapsed / 0.33)), 71, ink, 700);
  box(55, 205, 1170, 339, 20, "#217269");
  box(57, 207, 1166, 335, 18, "#001722");
  text("macOS  /  Bash", 963, 252, 25, "#a5c9c0");
  for (let n = 0; n < 3; n++) oval(96 + n * 27, 243, 8, 8, "#86dbbc");
  let letters = Math.floor((elapsed - 0.24) * 20);
  const rows = command.split("\n");
  let y = 316;
  for (let row = 0; row < rows.length && letters >= 0; row++, y += 58) {
    if (!rows[row - 1]?.endsWith("\\")) text("$", 88, y, 39, green);
    const typed = rows[row].slice(0, letters);
    text(typed, 128, y, 39);
    if (typed.length < rows[row].length) box(132 + ctx.measureText(typed).width, y - 35, 6, 40, 1, green);
    letters -= rows[row].length + 3;
  }
  if (letters >= 0) {
    ctx.globalAlpha = ease(letters / 5);
    for (const line of output.split("\n")) {
      if (y > 513) throw new Error("Too many rows in " + title);
      text(line, 88, y + 8, 35, "#9ffbc6");
      y += 52;
    }
    ctx.globalAlpha = 1;
  }
}

async function main() {
  // Rasterize the original SVG at 8x its natural resolution before scaling down.
  const logo = new Image(1016, 256);
  await new Promise((resolve, reject) => {
    logo.onload = resolve;
    logo.onerror = reject;
    logo.src = readFileSync(join(assets, "logo-on-dark.svg"));
  });
  cover(logo, 2);
  const poster = canvas.toBuffer("image/webp", 94);
  const partial = ext => join(__dirname, "tour.partial." + ext);
  const digest = data => createHash("sha256").update(data).digest("hex");
  const tag = "comment=tour.json:" + digest(timeline) + " poster:" + digest(poster);
  // Give every chapter a keyframe. A short first group helps the player start
  // while the rest of the video is still downloading.
  const keyframes = [0, 1, ...steps.slice(1).map(step => step.at)];
  const scoreHash = createHash("sha256").update(readFileSync(join(__dirname, "music.js"))).digest("hex");
  const track = music(duration, steps);
  const options = [
    "-map", "0:v:0", "-map", "1:a:0",
    "-fflags", "+bitexact", "-pix_fmt", "yuv420p", "-g", String(5 * fps),
    "-force_key_frames", keyframes.join(","), "-metadata", tag + " music.js:" + scoreHash
  ];
  const ffmpeg = spawn("ffmpeg", [
    "-y", "-loglevel", "error", "-f", "rawvideo", "-pixel_format", "rgba",
    "-video_size", "1280x720", "-framerate", String(fps), "-i", "-", ...track.input,
    ...options, ...track.mp4, "-c:v", "libx264", "-threads", "4",
    "-preset", "slow", "-crf", "19", "-movflags", "+faststart", partial("mp4"),
    ...options, ...track.webm, "-c:v", "libvpx-vp9", "-b:v", "0", "-crf", "31", "-row-mt", "1",
    "-threads", "4", "-cpu-used", "2",
    // Let browsers seek to a chapter before the full WebM has downloaded.
    "-cues_to_front", "1", partial("webm")
  ], { stdio: ["pipe", "inherit", "inherit"] });
  ffmpeg.once("close", track.remove);
  const done = once(ffmpeg, "close");
  try {
    for (let n = 0; n < fps * duration; n++) {
      const t = n / fps;
      const index = steps.findLastIndex(step => step.at <= t);
      if (index === 0) cover(logo, t);
      else chapter(index, t - steps[index].at);
      if (!ffmpeg.stdin.write(canvas.data())) await once(ffmpeg.stdin, "drain");
    }
  } finally {
    ffmpeg.stdin.end();
  }
  const [exit] = await done;
  if (exit !== 0) throw new Error("Video encoding failed");
  for (const ext of ["mp4", "webm"]) renameSync(partial(ext), join(assets, "tour." + ext));
  writeFileSync(join(assets, "tour.webp"), poster);
}

main().catch(error => { console.error(error); process.exitCode = 1; });
