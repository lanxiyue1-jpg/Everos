# Memory Brain Overview Design

## Goal

Add a native, interactive 3D memory-brain scene to the dashboard overview. It should feel like a living map of the user's memory system, while staying useful: clicking a keyword should help pull related EverOS memory.

## Experience

- The dashboard opens with a wide 3D brain-shaped particle network.
- Nodes are memory keywords from the user's current workflow: investing, Hong Kong equities, risk, Codex, Ollama, Qwen, and EverOS.
- The scene slowly breathes: nodes pulse, connection opacity shifts, and the whole graph has subtle motion.
- The user can drag to rotate, scroll or pinch to zoom, and click nodes to select a keyword.
- A selected keyword appears beside the scene with a direct action to use it as the Pull query.

## Architecture

- `EverOSMemoryCore` owns deterministic keyword and graph layout data.
- `EverOSMemoryStudio` owns rendering with native macOS SceneKit through `NSViewRepresentable`.
- `StudioState` stores the selected brain keyword and exposes a method that turns it into a Pull query.
- The SceneKit view does not call EverOS APIs directly; it reports selection back to SwiftUI.

## Visual Direction

Use a light, glassy panel consistent with the existing app. Avoid a single-color palette. The network uses cool blue/cyan for data-memory nodes, green for risk/control nodes, violet for model/agent nodes, and amber accents for selected investment nodes. The brain shape is made from two ellipsoid lobes with a central bridge, not a face or avatar.

## Performance

Keep the first version between 30 and 70 visible nodes, with simple sphere geometry, cylinder links, and label billboards. Animations should be lightweight SceneKit actions, not timer-heavy SwiftUI redraws.

## Testing

- Unit-test default keyword coverage.
- Unit-test deterministic brain layout bounds and connection validity.
- Build and launch the packaged app.
- Capture a dashboard screenshot to confirm the scene appears in the overview.
