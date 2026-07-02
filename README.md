# EverOS Memory Studio

Native macOS companion app for working with an EverOS memory layer from local agent workflows.

The app is designed around a local-first investment research setup:

- push notes into EverOS
- pull memory back into Codex projects
- inspect and edit local memory Markdown files
- view a 3D memory-brain overview
- plan the next upgrade toward editable memory graph relations

## Requirements

- macOS
- Swift Package Manager
- EverOS installed separately under `~/ai-lab/everos-test`

## Run

```bash
swift run EverOSMemoryStudio
```

## Test

```bash
swift test
```

## Package

```bash
./scripts/package_app.sh
```

The package script creates a local app bundle for desktop use. Build output is intentionally ignored by git.

## Safety

This repository should not contain API keys, `.env` files, generated memory exports, or local EverOS runtime data. Project memory files generated for Codex live under `.codex/` and are ignored by default.
