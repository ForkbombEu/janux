# OpenCode Local Stack

Single-container local stack for OpenCode with:

- `opencode web` as the UI
- local auth via `OPENCODE_SERVER_PASSWORD`
- persistent Docker volumes for config, data, and cache
- bind-mounted `./workspace` as the only working tree
- LSP tooling preinstalled
- MCP servers prewired
- Playwright + Chromium for browser automation
- local-first memory via `@kunickiaj/codemem`

This stack intentionally does not depend on `ghcr.io/openchamber/openchamber:latest`.

## What Runs

The container starts `opencode web` on port `4096` by default and writes an OpenCode config at runtime that enables:

- MCP:
  - filesystem
  - git
  - shell
  - fetch
  - playwright
- LSP:
  - TypeScript
  - YAML
  - Bash
  - Dockerfile
  - Python
- Plugin:
  - `@kunickiaj/codemem`

## Files

- [`Dockerfile`](/home/puria/src/github.com/puria/myopencode/Dockerfile)
- [`docker-compose.yml`](/home/puria/src/github.com/puria/myopencode/docker-compose.yml)
- [`.env.example`](/home/puria/src/github.com/puria/myopencode/.env.example)

## Prerequisites

- Docker
- Docker Compose

## Setup

Create your env file:

```bash
cp .env.example .env
```

Create the mounted workspace directory:

```bash
mkdir -p workspace
```

Edit `.env` and set at minimum:

- `OPENCODE_SERVER_PASSWORD`
- `UI_PASSWORD`
- `OPENCODE_API_KEY` if you use it
- any provider API keys you want OpenCode to access

Recommended: keep `UI_PASSWORD` equal to `OPENCODE_SERVER_PASSWORD`.

## Build

```bash
docker compose build
```

## Start

```bash
docker compose up -d
```

Open the UI at:

```text
http://localhost:4096
```

If you changed `OPENCODE_HOST_PORT`, use that port instead.

## Login

Use:

- username: `OPENCODE_SERVER_USERNAME`
- password: `OPENCODE_SERVER_PASSWORD`

If `OPENCODE_SERVER_USERNAME` is empty, the container falls back to `UI_USERNAME`, then `opencode`.
If `OPENCODE_SERVER_PASSWORD` is empty, the container falls back to `UI_PASSWORD`.

## Common Commands

Open a shell in the container:

```bash
docker compose exec opencode bash
```

Show logs:

```bash
docker compose logs -f opencode
```

Stop the stack:

```bash
docker compose down
```

Rebuild after changing the image:

```bash
docker compose up -d --build
```

## Verify Auth

```bash
set -a && . ./.env && set +a && curl -fsS -u "${OPENCODE_SERVER_USERNAME:-opencode}:${OPENCODE_SERVER_PASSWORD:-$UI_PASSWORD}" "http://localhost:${OPENCODE_HOST_PORT:-4096}/" >/dev/null && echo "auth ok"
```

## Persistent Storage

The stack uses Docker volumes for:

- `opencode-config` -> `/root/.config/opencode`
- `opencode-data` -> `/root/.local/share/opencode`
- `opencode-cache` -> `/root/.cache/opencode`

This is where OpenCode state and local-first plugin state, including `codemem`, persist across restarts and rebuilds.

The only project tree mounted into the container is:

- `./workspace` -> `/workspace`

## Installed Tooling

### LSP / Formatting

- `typescript-language-server`
- `vscode-langservers-extracted`
- `yaml-language-server`
- `dockerfile-language-server-nodejs`
- `bash-language-server`
- `pyright`
- `prettier`
- `@biomejs/biome`

### MCP / Automation

- `@modelcontextprotocol/server-filesystem`
- `@cyanheads/git-mcp-server`
- `@mako10k/mcp-shell-server`
- `mcp-fetch-server`
- `@playwright/mcp`
- Chromium via Playwright

## Notes

- This stack uses `opencode web` instead of OpenChamber because the GHCR image pull path was unreliable.
- `codemem` is local-first. It is a better fit for this stack than a hosted memory service.
- If you want to inspect the generated runtime config, open a shell and check:

```bash
cat /root/.config/opencode/opencode.json
```
