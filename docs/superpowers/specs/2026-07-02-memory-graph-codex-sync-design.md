# Memory Graph And Codex Sync Design

## Goal

Upgrade EverOS Memory Studio from an editable keyword brain into a practical memory graph that records relationships between memory nodes and exports the most useful graph context into each Codex project.

## Current State

- The app already has a native SwiftUI and SceneKit dashboard with 28 enabled memory keywords.
- `memory-brain.json` stores keyword nodes with `id`, `title`, `category`, `query`, `weight`, and `isEnabled`.
- `MemoryBrainLayout.generate(keywords:)` creates deterministic positions and auto-generated visual edges.
- The Projects view can write EverOS search context to `.codex/everos-memory.md` and update `AGENTS.md` with an instruction that lets Codex read the file when present.
- The current keyword suggester only finds missing default keywords by text match. It does not propose relationships or maintain a review queue.

## Desired User Outcome

The user can open the native app, select a memory node such as `Tencent`, see related concepts such as `Hong Kong equities`, `core PE`, `downside risk`, and `position sizing`, edit those relations, and sync a compact graph summary into a Codex project. Codex then has project-local memory context without needing the user to manually paste notes.

## Scope

This design covers the first practical graph upgrade:

- Add editable graph relations to `memory-brain.json`.
- Render relation-backed edges while keeping deterministic fallback edges.
- Add a reviewed suggestion queue for new keywords and relations discovered from pulled memory text.
- Add relation editing and suggestion review to the dashboard brain panel.
- Add graph context to project sync output so Codex receives both memory excerpts and the structure around them.

## Non-Goals

- No remote account, hosted sync, or cloud memory browser.
- No automatic API key insertion.
- No destructive rewrite of existing memory files.
- No replacement of EverOS internals. EverOS remains the memory server and store; this app remains an editor, viewer, and Codex bridge.
- No dependence on a browser UI.

## Architecture

`EverOSMemoryCore` remains the source of truth for graph data structures, normalization, deterministic layout, and suggestion extraction. `EverOSMemoryStudio` remains responsible for app state, file persistence, local backups, project sync, and SwiftUI editing screens. `MemoryBrainSceneView` remains a rendering component; it receives graph nodes and edges and reports selection back up to SwiftUI.

The data flow is:

1. `StudioState.loadBrainConfiguration()` reads `~/ai-lab/everos-test/memory-brain.json`.
2. `MemoryBrainConfiguration.normalized()` cleans keywords, relations, and suggestions.
3. `MemoryBrainLayout.generate(configuration:)` produces nodes and relation-aware edges for SceneKit.
4. Dashboard actions edit keywords, relations, and queued suggestions through `StudioState`.
5. Project sync renders both EverOS search results and graph context into `.codex/everos-memory.md`, and optionally writes a machine-readable `.codex/memory-brain.json` snapshot for local tools.

## Data Model

Add a first-class relation model:

- `MemoryRelationType`: `supports`, `tracks`, `constrains`, `uses`, `recalls`, `related`.
- `MemoryBrainRelation`: `id`, `fromID`, `toID`, `type`, `weight`, `note`, `isEnabled`.
- `MemoryBrainConfiguration`: `version`, `keywords`, `relations`, `suggestions`.
- `MemoryBrainSuggestion`: a reviewed queue item for a proposed keyword or relation, with `source`, `confidence`, and `createdAt`.

Backward compatibility is required. A version 1 config without `relations` and `suggestions` must decode successfully and normalize to empty arrays for those fields.

## Graph Behavior

Explicit enabled relations should become the strongest visible edges. Deterministic fallback edges should remain so the graph does not look broken when the user has few relations. Disabled keywords must remove their related relation edges from the rendered graph.

When a node is selected, the app should surface:

- The node title, category, query, and weight.
- Incoming and outgoing relations.
- A one-click action to use the node query for EverOS Pull.
- A relation add/edit flow that uses existing nodes only.

## Suggestion Behavior

`From memory` should no longer silently append keywords. It should create a review queue:

- Existing default keyword matches become keyword suggestions.
- Co-occurring known keywords in search results become relation suggestions.
- The user can accept or reject each suggestion.
- Accepting a keyword or relation writes to `memory-brain.json`.
- Rejecting removes it from the queue.

The first implementation should be deterministic and local-only. A later model-assisted extractor can use Ollama/Qwen through an OpenAI-compatible endpoint, but this spec does not require that dependency.

## Codex Sync Behavior

Project sync should continue writing `.codex/everos-memory.md`, but the file should include a `Memory Graph` section before the raw memory excerpts:

- Active keywords grouped by category.
- Top relations touching selected or highly weighted nodes.
- Current query and project metadata.
- A short instruction that Codex should use this graph as context, not as a substitute for source verification.

The app should also write `.codex/memory-brain.json` with a compact snapshot containing enabled keywords and enabled relations. The app should ensure `.codex/everos-memory.md` and `.codex/memory-brain.json` are ignored by project git when possible, while keeping `AGENTS.md` safe to commit because it only points to local files.

## Persistence And Safety

Every save of `memory-brain.json` should first write a timestamped backup under `~/ai-lab/everos-test/backups/memory-brain/`. Resetting defaults should also create a backup. The app should not output API keys, delete memory files, or kill unknown processes.

## Testing

Unit tests should cover:

- Decoding old config JSON without relations.
- Normalizing relation IDs, weights, invalid node references, disabled relations, and duplicate relation IDs.
- Rendering explicit relation-backed graph edges.
- Removing relation edges for disabled keywords.
- Creating deterministic keyword and relation suggestions from memory text.
- Rendering Codex graph context with grouped keywords and relation lines.

Manual verification should cover:

- `swift test`
- App launch
- Dashboard relation editing
- Project sync writing `.codex/everos-memory.md`
- Confirming no API keys are written to generated files

## Acceptance Criteria

- Existing `memory-brain.json` loads without manual migration.
- New relations can be added, edited, disabled, and persisted.
- The 3D graph shows relation-backed curved edges.
- Suggestions are reviewed before they change the graph.
- Project sync gives Codex both memory excerpts and graph context.
- All existing tests plus new graph tests pass.
