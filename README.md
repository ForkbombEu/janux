# OpenCode + OpenChamber Self-Hosted Stack

Single-container stack with:

- `openchamber` web UI on `:3000`
- embedded OpenCode in the same container on `:4096`
- HTTP Basic Auth
- persistent Docker volumes for config, data, and cache
- bind-mounted `./workspace` as the only working tree
- LSP tooling preinstalled
- MCP servers prewired
- Playwright + Chromium for browser automation
- local-first memory via `@kunickiaj/codemem`
- isolated `/worktree` and `/devcontainer` flows via `opencode-devcontainers`
- OpenChamber installed from the official npm package instead of the missing GHCR image
- OpenCode and OpenChamber running in the same container to avoid external-proxy drift

The Node/Bun/npm CLI toolchain is managed by `mise` through:

- [`.config/mise/config.toml`](/home/puria/src/github.com/puria/myopencode/.config/mise/config.toml)

## Included Tooling

### LSP

- `typescript-language-server`
- `vscode-langservers-extracted`
- `yaml-language-server`
- `dockerfile-language-server-nodejs`
- `bash-language-server`
- `pyright`
- `prettier`
- `@biomejs/biome`

### MCP

- `@modelcontextprotocol/server-filesystem`
- `@modelcontextprotocol/server-memory`
- `@cyanheads/git-mcp-server`
- `@mako10k/mcp-shell-server`
- `mcp-docker-server`
- `mcp-fetch-server`
- `mcp-sqlite-server`
- `@playwright/mcp`

### Browser Automation

- Playwright
- Chromium

### Memory

- `@kunickiaj/codemem`

### Workflow Plugins

- `opencode-devcontainers`
- `@devcontainers/cli`

## Files

- [`Dockerfile`](/home/puria/src/github.com/puria/myopencode/Dockerfile)
- [`docker-compose.yml`](/home/puria/src/github.com/puria/myopencode/docker-compose.yml)
- [`.env.example`](/home/puria/src/github.com/puria/myopencode/.env.example)
- [`.config/mise/config.toml`](/home/puria/src/github.com/puria/myopencode/.config/mise/config.toml)

## Setup

Create env and workspace:

```bash
cp .env.example .env
mkdir -p workspace
```

Set at minimum in `.env`:

- `OPENCODE_SERVER_PASSWORD`
- `UI_PASSWORD`
- `OPENCODE_SERVER_USERNAME` if you do not want the default `opencode`
- provider keys you actually use
- `GIT_AUTHOR_NAME` and `GIT_AUTHOR_EMAIL` if you want commits created inside the container
- optional `OCDC_PORT_RANGE_START` and `OCDC_PORT_RANGE_END` if you want a different isolated preview port range

For GitHub push / PR from inside Docker:

- set `GITHUB_TOKEN`
- keep your repo remote on GitHub
- the container will auto-configure git HTTPS auth and `gh` on startup

Recommended:

- keep `UI_PASSWORD` equal to `OPENCODE_SERVER_PASSWORD`

## Build

```bash
docker compose build
```

## Start

```bash
docker compose up -d
```

## Endpoint

- OpenChamber UI: `http://localhost:3000`
- raw OpenCode UI: `http://localhost:4096`

If you change ports in `.env`, use those values instead.

## Auth

OpenCode on `:4096` uses HTTP Basic Auth.

Username resolution:

1. `OPENCODE_SERVER_USERNAME`
2. `UI_USERNAME`
3. `opencode`

Password resolution:

1. `OPENCODE_SERVER_PASSWORD`
2. `UI_PASSWORD`

OpenChamber on `:3000` uses its own UI password flow.

If you leave `OPENCHAMBER_UI_PASSWORD` empty, OpenChamber reuses `UI_PASSWORD`, then `OPENCODE_SERVER_PASSWORD`.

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

Rebuild and recreate:

```bash
docker compose up -d --build
```

## Team Workflow

The stack now includes `opencode-devcontainers`, which gives OpenCode two useful commands for isolated task work:

- `/worktree <branch>` for lightweight branch isolation with shared local dependencies
- `/devcontainer <branch>` for full container isolation when the repo already has a `.devcontainer` setup

Recommended team policy:

1. One task or ticket maps to one branch.
2. Start every task in an isolated workspace with `/worktree task-123-short-name` unless the repo specifically needs `/devcontainer`.
3. Make and review changes in that isolated workspace.
4. Run the app preview from that workspace.
5. Review the diff and the preview before commit.
6. Commit, push, and open the PR only after approval.

Recommended branch naming:

- `task-123-short-name`
- `bugfix-login-timeout`
- `feat-checkout-coupons`

Recommended command flow inside OpenCode or OpenChamber:

```text
/worktree task-123-short-name
```

Then do the implementation work in that workspace. Useful plugin commands:

- `/worktree` shows the current targeted worktree
- `/worktree off` returns to the original directory
- `/devcontainer <branch>` starts or targets a branch-scoped devcontainer
- `/devcontainer off` returns to host execution
- `/workspaces` lists managed workspaces
- `/workspaces cleanup` finds stale workspaces

When to use each mode:

- Use `/worktree` for most web app work where branches only need code isolation.
- Use `/devcontainer` when a repo already defines `.devcontainer/devcontainer.json`, or when branch-specific services, toolchains, or databases must be isolated too.

Important limitation:

- `opencode-devcontainers` documents a known OpenCode issue where the "Session changes" panel can keep showing diffs from the original directory after switching workspaces. The practical workaround is to start a fresh session in the target workspace or keep separate sessions per workspace.

This maps well to the workflow you described:

- ask the agent for a change
- switch to a task-isolated worktree
- run the repo preview command from that worktree
- inspect the live result and the diff
- commit and open a PR only after approval

`opencode-devcontainers` gives you the isolated branch workspace. A separate preview service or tunnel still gives you the live URL.

## GitHub Token Setup

If you want `git push` and `gh pr create` to work from inside the container, add a GitHub token to `.env`.

Recommended token type:

- Fine-grained personal access token
- repository `Metadata`: `Read`
- repository `Contents`: `Read and write`
- repository `Pull requests`: `Read and write`

Classic PAT fallback:

- `repo`

Add to `.env`:

```dotenv
GITHUB_TOKEN=github_pat_your_token_here
GIT_AUTHOR_NAME=Your Name
GIT_AUTHOR_EMAIL=you@example.com
```

Then recreate the stack:

```bash
docker compose up -d --build
```

What the container does automatically on startup:

- installs `gh`
- exposes `GITHUB_TOKEN` / `GH_TOKEN` to the GitHub CLI
- configures git to use an internal credential helper for `https://github.com`
- rewrites `git@github.com:...` and `ssh://git@github.com/...` remotes to `https://github.com/...` inside the container
- sets global git `user.name` and `user.email` from `GIT_AUTHOR_NAME` / `GIT_AUTHOR_EMAIL`

That means inside the container you can use:

```bash
git push
gh pr create
```

without mounting your host `~/.gitconfig`, `~/.config/gh`, or SSH keys.

The generated OpenCode config also explicitly allows normal `git` and `gh` shell commands, so OpenChamber/OpenCode can commit, push, and create PRs without stopping for per-command shell approval prompts.

Verify GitHub auth inside the container:

```bash
docker compose exec opencode gh auth status
```

Verify git credential setup inside the container:

```bash
docker compose exec opencode git config --global --get-regexp 'credential|url\..*github\.com'
```

Important note:

- token-based push from inside the container is configured for GitHub HTTPS remotes
- if a repo was cloned with SSH on the host, the container-side git config rewrites it to HTTPS automatically
- if you want SSH instead of a token, that is a different setup and requires mounting an SSH agent or keys

## Verify OpenCode Auth

```bash
set -a && . ./.env && set +a && curl -fsS -u "${OPENCODE_SERVER_USERNAME:-${UI_USERNAME:-opencode}}:${OPENCODE_SERVER_PASSWORD:-$UI_PASSWORD}" "http://localhost:${OPENCODE_HOST_PORT:-4096}/" >/dev/null && echo "auth ok"
```

## Verify OpenChamber

```bash
set -a && . ./.env && set +a && curl -fsS "http://localhost:${OPENCHAMBER_HOST_PORT:-3000}/" >/dev/null && echo "openchamber ok"
```

Verify the OpenChamber UI password and browser session flow:

```bash
set -a && . ./.env && set +a && \
curl -fsS -c /tmp/openchamber.cookies -H 'Content-Type: application/json' \
  -d "{\"password\":\"${OPENCHAMBER_UI_PASSWORD:-${UI_PASSWORD:-$OPENCODE_SERVER_PASSWORD}}\"}" \
  "http://localhost:${OPENCHAMBER_HOST_PORT:-3000}/auth/session" >/dev/null && \
curl -fsS -b /tmp/openchamber.cookies "http://localhost:${OPENCHAMBER_HOST_PORT:-3000}/auth/session"
```

## Persistent Storage

- `opencode-config` -> `/root/.config/opencode`
- `opencode-data` -> `/root/.local/share/opencode`
- `opencode-cache` -> `/root/.cache/opencode`

These volumes keep:

- OpenCode config and state
- local-first memory data
- managed `opencode-devcontainers` clones and worktrees under `/root/.local/share/opencode`

The only host project tree mounted into the container is:

- `./workspace` -> `/workspace`

Additional host integration:

- `/var/run/docker.sock` is mounted so `mcp-docker-server` can inspect and control Docker on the host

## Cloudflare Tunnels

`cloudflared` is installed inside the container so you can expose OpenChamber, OpenCode, or a future preview service directly from the same runtime.

Persistent tunnel state lives in:

- `cloudflared-data` -> `/root/.cloudflared`

Quick tunnel for OpenChamber:

```bash
docker compose exec opencode cloudflared tunnel --url http://127.0.0.1:${OPENCHAMBER_PORT:-3000}
```

Quick tunnel for raw OpenCode:

```bash
docker compose exec opencode cloudflared tunnel --url http://127.0.0.1:${OPENCODE_PORT:-4096}
```

Quick tunnel for a future preview process listening on port `8080` inside the container:

```bash
docker compose exec opencode cloudflared tunnel --url http://127.0.0.1:8080
```

Managed tunnel:

1. Create the tunnel and token in Cloudflare.
2. Put the token in `.env` as `CLOUDFLARED_TUNNEL_TOKEN`.
3. Recreate the stack.
4. Run the managed tunnel from inside the container:

```bash
docker compose exec opencode sh -lc 'cloudflared tunnel run --token "$CLOUDFLARED_TUNNEL_TOKEN"'
```

Useful checks:

```bash
docker compose exec opencode cloudflared --version
docker compose exec opencode ls -la /root/.cloudflared
```

Notes:

- Quick tunnels return a random `trycloudflare.com` URL and do not need a token.
- Managed tunnels are the right long-term path for stable hostnames and team-facing preview URLs.
- If you later add a `preview-runner`, the same `cloudflared` binary can expose per-worktree apps the moment they pass health checks.

## Runtime Notes

- `mise` manages the Node/Bun/npm CLI layer from `/root/.config/mise/config.toml`.
- installed CLI tools are exposed from `/root/.local/share/mise/shims`.
- `opencode` writes `/root/.config/opencode/opencode.json` on startup with the MCP, LSP, and plugin configuration.
- the generated config enables both `@kunickiaj/codemem` and `opencode-devcontainers`.
- the generated `opencode-devcontainers` config is written to `/root/.config/opencode/devcontainers/config.json`.
- default isolated port allocation range for `opencode-devcontainers` is `13000-13099`, configurable through `OCDC_PORT_RANGE_START` and `OCDC_PORT_RANGE_END`.
- The generated OpenCode config now includes MCP entries for filesystem, git, shell, fetch, sqlite, memory, docker, and Playwright.
- `openchamber` is installed from `@openchamber/web` and started by `/usr/local/bin/start-openchamber`.
- `openchamber` runs in foreground mode and starts embedded OpenCode in the same container.
- `OPENCHAMBER_OPENCODE_HOSTNAME` controls how the embedded OpenCode process binds. The default in this stack is `0.0.0.0` so both `:3000` and `:4096` are reachable from the host.
- OpenChamber and OpenCode share the same mounted workspace and persistent OpenCode config/data volumes because they are now the same container.
- Preview workflows and ephemeral deployments should still live in separate services.

## Optional Next Layer

If later you want unattended issue polling and automatic OpenCode session spawning, `opencode-pilot` is the adjacent tool. It is not required for the branch-isolation workflow documented here.
