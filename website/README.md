# vfox-mongo Pages

[中文演示](https://shansan.top/vfox-mongo/#tour) · [English walkthrough](https://shansan.top/vfox-mongo/en/#tour)

The 46-second animation follows a clean Bash session on macOS arm64 with vfox 1.1.1. It pairs MongoDB 8.0.6 with mongosh 2.8.3. The terminal output is abridged. The last example converts a decimal to Extended JSON in `mongosh --nodb`. None of the examples starts a database.

## Local preview

Run these commands from the repository root. Use Python 3.10+, Node.js 24 with npm, ffprobe, FFmpeg with libx264, libvpx-vp9, AAC, libopus and `cues_to_front` support, and DejaVu Sans Mono (Menlo on macOS). On Ubuntu 24.04, install `ffmpeg` and `fonts-dejavu-core`. The local preview server supports byte ranges for seeking.

```sh
npm ci --prefix website --ignore-scripts --no-audit --no-fund
node website/render-tour.js
python3 -m unittest discover -s website
python3 website/build.py
npx --yes http-server@14.1.1 _site -a 127.0.0.1 -p 8080 -c-1
```

Run `python3 website/check_browser.py` after building to check clipboard feedback and video fallback on both routes in headless Chrome. Losing the first source should leave chapter navigation available. Losing both should open the transcript and point each sample at its matching step. Set `CHROME_BIN` to the browser executable if it is not available as `google-chrome`. The check uses a temporary copy of both routes and leaves the system clipboard untouched.

Open [Chinese](http://127.0.0.1:8080/#tour) and [English](http://127.0.0.1:8080/en/#tour). Both routes come from `template.html`. The build reads product links and shared install commands from `site.json`, and the plugin and minimum vfox versions from `metadata.lua`. Use `--base-url` for another deployment URL. Pages tests pull requests, deploys main and refreshes the site from main after successful plugin publication.

## Editing the walkthrough

- Edit both message files in `locales/`. Each step has a `chapter_<id>` title and a `cue_<id>` caption. The build generates the two WebVTT tracks, navigation and transcripts together. Translation edits only need a site rebuild.
- For a new example, rerun the commands in a fresh project with an isolated vfox home. Update `tour.json` with the commands, actual output excerpts and chapter start times in whole seconds. The server, shell and offline steps also supply the interactive examples.
Commit the sources and any npm dependency changes, including the lockfile. Pages renders `tour.mp4`, `tour.webm` and `tour.webp` under `website/assets/` before the tests. Git ignores these files. Rerun `node website/render-tour.js` after changing the timeline, music or artwork. Once the media exists, caption-only edits need just the Python build. The videos carry SHA-256 digests of the timeline, poster and score. A mismatch fails the build. Keep VP9 WebM for browsers without H.264 support.

## Design and interaction

The opening file folder groups three real terminal results. The green document selects the server, the blue one selects the shell and the copper one selects BSON. Every document has a text label and icon. The active tab rises above the others, and the output stays in the same pocket. Use the paper, pine and terminal colors defined in `assets/site.css`. Keep chrome quiet around the video and allow the terminal to wrap at narrow widths. Original logo sources are in [LOGO-SOURCE.txt](assets/LOGO-SOURCE.txt).

Before publishing, check the following on desktop and a narrow phone.

- Select documents and version managers with a pointer, the arrow keys, Home and End. Copy only the command, including any line continuations.
- Play each chapter, switch caption tracks and change the page language. The new language opens paused at the same time with the same selections.
- At 568 × 320 and 844 × 390, open each language at `#tour`. Tap Play, then jump to 00:23 to check the server binary. After each tap, check that the full picture, captions and seek bar fit without scrolling by hand.
- Verify visible focus and reduced motion. Without site JavaScript, the native player, download, transcript, command sets, FAQ and language link remain available.
- Check version pins on the deployed site with JavaScript disabled. Cloudflare can treat `mongo@8.0.6` as an email address. Keep its [documented markers](https://developers.cloudflare.com/waf/tools/scrape-shield/email-address-obfuscation/#prevent-cloudflare-from-obfuscating-email) around commands and results that contain a pin.

## Optional background music

The MongoDB demo starts paused and muted. Toggle **Music** or **音乐** to hear the instrumental track. The switch follows the native volume controls. Both downloads include the music. The captions and transcript cover every step with the sound off.

Edit the two-bar theme and chord voicings in `website/music.js`. The renderer fits the score to `tour.json`, cues the chapter changes and fades out before the last frame. Run `node website/render-tour.js` again after an edit. The local build needs no music service or audio download. Keep generated media out of Git.

Before publishing, check that the music stays on across a chapter jump and that muting the player updates the switch. The tests check for stereo AAC in MP4, stereo Opus in WebM and audible music in every chapter.
