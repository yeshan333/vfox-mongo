# vfox-mongo Pages

[中文演示](https://shansan.top/vfox-mongo/#tour) · [English walkthrough](https://shansan.top/vfox-mongo/en/#tour)

The 46-second silent animation follows a clean Bash session on macOS arm64 with vfox 1.1.1. It pairs MongoDB 8.0.6 with mongosh 2.8.3. The terminal output is abridged. The last example converts a decimal to Extended JSON in `mongosh --nodb`. None of the examples starts a database.

## Local preview

Build from the repository root using Python 3.10+ and its standard library. Serve the result with a server that supports HTTP byte ranges so you can test seeking.

```sh
python3 -m unittest discover -s website
python3 website/build.py
npx --yes http-server@14.1.1 _site -a 127.0.0.1 -p 8080 -c-1
```

Run `python3 website/check_browser.py` after building to check clipboard feedback and video fallback on both routes in headless Chrome. Losing the first source should leave chapter navigation available. Losing both should open the transcript and point each sample at its matching step. Set `CHROME_BIN` to the browser executable if it is not available as `google-chrome`. The check uses a temporary copy of both routes and leaves the system clipboard untouched.

Open [Chinese](http://127.0.0.1:8080/#tour) and [English](http://127.0.0.1:8080/en/#tour). Both routes come from `template.html`. The build reads product links and shared install commands from `site.json`, and the plugin and minimum vfox versions from `metadata.lua`. Use `--base-url` for another deployment URL. Pages tests pull requests, deploys main and refreshes the site from main after successful plugin publication.

## Editing the walkthrough

- Edit both message files in `locales/`. Each step has a `chapter_<id>` title and a `cue_<id>` caption. The build generates the two WebVTT tracks, navigation and transcripts together. Translation edits only need a site rebuild.
- For a new example, rerun the commands in a fresh project with an isolated vfox home. Update `tour.json` with the commands, actual output excerpts and chapter start times in whole seconds. The server, shell and offline steps also supply the interactive examples.
- If the timeline or drawing code changes, regenerate the poster and both videos. This authoring step alone uses Node.js 22+, FFmpeg with libx264 and libvpx-vp9, and the canvas package.

```sh
npm install --prefix .tour-tools --no-save --no-package-lock @napi-rs/canvas@0.1.80
NODE_PATH="$PWD/.tour-tools/node_modules" node website/render-tour.js
python3 -m unittest discover -s website
python3 website/build.py
```

Commit the MP4, WebM and WebP files in `website/assets/` together. The videos carry SHA-256 digests of the timeline and poster. A mismatch fails the build. Keep VP9 WebM for browsers without H.264 support.

## Design and interaction

The opening file folder groups three real terminal results. The green document selects the server, the blue one selects the shell and the copper one selects BSON. Every document has a text label and icon. The active tab rises above the others, and the output stays in the same pocket. Use the paper, pine and terminal colors defined in `assets/site.css`. Keep chrome quiet around the video and allow the terminal to wrap at narrow widths. Original logo sources are in [LOGO-SOURCE.txt](assets/LOGO-SOURCE.txt).

Before publishing, check the following on desktop and a narrow phone.

- Select documents and version managers with a pointer, the arrow keys, Home and End. Copy only the command, including any line continuations.
- Play each chapter, switch caption tracks and change the page language. The new language opens paused at the same time with the same selections.
- Verify visible focus and reduced motion. Without site JavaScript, the native player, download, transcript, command sets, FAQ and language link remain available.
- Check version pins on the deployed site with JavaScript disabled. Cloudflare can treat `mongo@8.0.6` as an email address. Keep its [documented markers](https://developers.cloudflare.com/waf/tools/scrape-shield/email-address-obfuscation/#prevent-cloudflare-from-obfuscating-email) around commands and results that contain a pin.
