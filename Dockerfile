FROM node:22-bookworm

ENV DEBIAN_FRONTEND=noninteractive \
    PATH="/root/.opencode/bin:/root/.bun/bin:/root/.local/bin:${PATH}" \
    PLAYWRIGHT_BROWSERS_PATH=/ms-playwright \
    OPENCODE_CONFIG_DIR=/root/.config/opencode \
    OPENCODE_DATA_DIR=/root/.local/share/opencode \
    BROWSER=none

RUN apt-get update && apt-get install -y --no-install-recommends \
    bash \
    build-essential \
    ca-certificates \
    curl \
    fd-find \
    git \
    jq \
    less \
    openssh-client \
    procps \
    python3 \
    python3-pip \
    python3-venv \
    ripgrep \
    shellcheck \
    shfmt \
    tini \
    unzip \
    xz-utils \
    && rm -rf /var/lib/apt/lists/*

RUN curl -fsSL https://opencode.ai/install | bash

RUN curl -LsSf https://astral.sh/uv/install.sh | sh

RUN curl -fsSL https://bun.sh/install | bash

RUN npm install -g \
    @biomejs/biome \
    @cyanheads/git-mcp-server \
    @mako10k/mcp-shell-server \
    @modelcontextprotocol/server-filesystem \
    @playwright/mcp \
    bash-language-server \
    dockerfile-language-server-nodejs \
    mcp-fetch-server \
    playwright \
    prettier \
    pyright \
    typescript \
    typescript-language-server \
    vscode-langservers-extracted \
    yaml-language-server \
    && npm cache clean --force

RUN playwright install --with-deps chromium

RUN mkdir -p /workspace "${OPENCODE_CONFIG_DIR}" "${OPENCODE_DATA_DIR}"

RUN cat <<'EOF' >/usr/local/bin/start-opencode
#!/usr/bin/env bash
set -euo pipefail

mkdir -p "${OPENCODE_CONFIG_DIR:-/root/.config/opencode}" \
  "${OPENCODE_DATA_DIR:-/root/.local/share/opencode}" \
  /workspace

auth_password="${OPENCODE_SERVER_PASSWORD:-${UI_PASSWORD:-}}"
if [ -z "${auth_password}" ]; then
  echo "Set OPENCODE_SERVER_PASSWORD or UI_PASSWORD in .env before starting the stack." >&2
  exit 1
fi

export OPENCODE_SERVER_PASSWORD="${auth_password}"
export OPENCODE_SERVER_USERNAME="${OPENCODE_SERVER_USERNAME:-${UI_USERNAME:-opencode}}"
export OPENCODE_PORT="${OPENCODE_PORT:-4096}"
opencode_bin="${OPENCODE_BIN:-$(command -v opencode || true)}"
if [ -z "${opencode_bin}" ] && [ -x /root/.opencode/bin/opencode ]; then
  opencode_bin=/root/.opencode/bin/opencode
fi
if [ -z "${opencode_bin}" ]; then
  echo "OpenCode binary not found. Expected opencode on PATH or /root/.opencode/bin/opencode." >&2
  exit 1
fi

cat >"${OPENCODE_CONFIG_DIR:-/root/.config/opencode}/opencode.json" <<'JSON'
{
  "$schema": "https://opencode.ai/config.json",
  "autoupdate": false,
  "plugin": ["@kunickiaj/codemem"],
  "mcp": {
    "filesystem": {
      "type": "local",
      "command": ["mcp-server-filesystem", "/workspace"],
      "enabled": true,
      "timeout": 20000
    },
    "git": {
      "type": "local",
      "command": ["git-mcp-server"],
      "environment": {
        "MCP_TRANSPORT_TYPE": "stdio",
        "MCP_LOG_LEVEL": "warn",
        "GIT_BASE_DIR": "/workspace"
      },
      "enabled": true,
      "timeout": 20000
    },
    "shell": {
      "type": "local",
      "command": ["mcp-shell-server"],
      "enabled": true,
      "timeout": 20000
    },
    "fetch": {
      "type": "local",
      "command": ["fetch-mcp"],
      "enabled": true,
      "timeout": 20000
    },
    "playwright": {
      "type": "local",
      "command": ["node", "/usr/local/lib/node_modules/@playwright/mcp/cli.js", "--headless", "--browser", "chromium"],
      "enabled": true,
      "timeout": 30000
    }
  },
  "lsp": {
    "typescript": {
      "command": ["typescript-language-server", "--stdio"],
      "extensions": [".ts", ".tsx", ".js", ".jsx", ".mjs", ".cjs", ".mts", ".cts"]
    },
    "yaml-ls": {
      "command": ["yaml-language-server", "--stdio"],
      "extensions": [".yaml", ".yml"]
    },
    "bash": {
      "command": ["bash-language-server", "start"],
      "extensions": [".sh", ".bash", ".zsh", ".ksh"]
    },
    "dockerfile": {
      "command": ["docker-langserver", "--stdio"],
      "extensions": ["Dockerfile", ".dockerfile"]
    },
    "python": {
      "command": ["pyright-langserver", "--stdio"],
      "extensions": [".py", ".pyi"]
    }
  }
}
JSON

exec "${opencode_bin}" web --hostname 0.0.0.0 --port "${OPENCODE_PORT}"
EOF

RUN chmod +x /usr/local/bin/start-opencode

WORKDIR /workspace

EXPOSE 4096

ENTRYPOINT ["tini", "--"]
CMD ["/usr/local/bin/start-opencode"]
