# Security Policy

## Supported Versions

Valoric is pre-1.0. The latest commit on `main` is the only supported version.

## Reporting a Vulnerability

Open a GitHub issue with `[SECURITY]` in the title. We'll respond within 48 hours.

## Sandboxing

The Valoric VM currently has no sandbox. Don't run untrusted code without containment:

- Use `caffeinate` to keep the machine awake during long builds
- Run Valoric in a container or VM for untrusted code
- The `READ_LINE` builtin reads from stdin — be aware in server contexts
