# Repository Agent Instructions

## Integrated Agents

- When integrating an agent into an application, assume the agent should run continuously unless the user explicitly asks for a one-shot/manual workflow.
- Queue-based agent work should drain pending jobs automatically and keep watching for new work while the application is running.
- Prefer a durable worker loop with clear status, logs, retry/failure records, and user-visible pending/completed counts over one-off manual invocations.
- For this app, the screenshot judgment worker should process batches of pending screenshots and then continue watching for new screenshot jobs.

## Verification

- Closed-loop checks should prove that pending work decreases and completed/failed records increase, not merely that a command can be invoked.
- Keep agent inputs and decisions inspectable through durable logs.
