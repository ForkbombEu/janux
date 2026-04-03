FROM node:22-bookworm

ENV DEBIAN_FRONTEND=noninteractive \
    MISE_INSTALL_PATH=/usr/local/bin/mise \
    MISE_CONFIG_DIR=/root/.config/mise \
    MISE_DATA_DIR=/root/.local/share/mise \
    MISE_CACHE_DIR=/root/.cache/mise \
    PATH="/root/.opencode/bin:/root/.local/share/mise/shims:/root/.local/bin:${PATH}" \
    PLAYWRIGHT_BROWSERS_PATH=/ms-playwright \
    OPENCODE_CONFIG_DIR=/root/.config/opencode \
    OPENCODE_DATA_DIR=/root/.local/share/opencode \
    BROWSER=none

RUN mkdir -p --mode=0755 /usr/share/keyrings \
    && curl -fsSL https://pkg.cloudflare.com/cloudflare-main.gpg -o /usr/share/keyrings/cloudflare-main.gpg \
    && echo "deb [signed-by=/usr/share/keyrings/cloudflare-main.gpg] https://pkg.cloudflare.com/cloudflared any main" > /etc/apt/sources.list.d/cloudflared.list

RUN apt-get update && apt-get install -y --no-install-recommends \
    bash \
    build-essential \
    ca-certificates \
    cloudflared \
    curl \
    direnv \
    fd-find \
    gh \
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

RUN curl https://mise.run | sh

COPY .config/mise/config.toml /root/.config/mise/config.toml

RUN mise install && mise reshim

RUN playwright install --with-deps chromium

RUN mkdir -p /workspace "${OPENCODE_CONFIG_DIR}" "${OPENCODE_DATA_DIR}" /root/.cloudflared

RUN cat <<'EOF' >/usr/local/bin/git-credential-github-token
#!/usr/bin/env bash
set -euo pipefail

action="${1:-get}"

case "${action}" in
  get)
    protocol=""
    host=""

    while IFS='=' read -r key value; do
      case "${key}" in
        protocol) protocol="${value}" ;;
        host) host="${value}" ;;
      esac
    done

    token="${GH_TOKEN:-${GITHUB_TOKEN:-}}"
    if [ "${protocol}" = "https" ] && [ "${host}" = "github.com" ] && [ -n "${token}" ]; then
      printf 'username=x-access-token\n'
      printf 'password=%s\n' "${token}"
    fi
    ;;
  store|erase)
    exit 0
    ;;
esac
EOF

RUN cat <<'EOF' >/usr/local/bin/configure-git-github
#!/usr/bin/env bash
set -euo pipefail

github_token="${GITHUB_TOKEN:-${GH_TOKEN:-}}"
if [ -n "${github_token}" ]; then
  export GITHUB_TOKEN="${github_token}"
  export GH_TOKEN="${GH_TOKEN:-${github_token}}"

  git config --global credential.https://github.com.helper '!/usr/local/bin/git-credential-github-token'
  git config --global url."https://github.com/".insteadOf git@github.com:
  git config --global --add url."https://github.com/".insteadOf ssh://git@github.com/
  git config --global push.autoSetupRemote true

  if command -v gh >/dev/null 2>&1; then
    gh config set git_protocol https --host github.com >/dev/null 2>&1 || true
  fi
fi

if [ -n "${GIT_AUTHOR_NAME:-}" ]; then
  git config --global user.name "${GIT_AUTHOR_NAME}"
fi

if [ -n "${GIT_AUTHOR_EMAIL:-}" ]; then
  git config --global user.email "${GIT_AUTHOR_EMAIL}"
fi

git config --global --replace-all safe.directory '*'
EOF

RUN cat <<'EOF' >/usr/local/bin/write-opencode-config
#!/usr/bin/env bash
set -euo pipefail

mkdir -p "${OPENCODE_CONFIG_DIR:-/root/.config/opencode}" \
  "${OPENCODE_CONFIG_DIR:-/root/.config/opencode}/devcontainers" \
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
export OCDC_PORT_RANGE_START="${OCDC_PORT_RANGE_START:-13000}"
export OCDC_PORT_RANGE_END="${OCDC_PORT_RANGE_END:-13099}"
/usr/local/bin/configure-git-github
opencode_bin="${OPENCODE_BIN:-$(command -v opencode || true)}"
if [ -z "${opencode_bin}" ] && [ -x /root/.opencode/bin/opencode ]; then
  opencode_bin=/root/.opencode/bin/opencode
fi
if [ -z "${opencode_bin}" ]; then
  echo "OpenCode binary not found. Expected opencode on PATH or /root/.opencode/bin/opencode." >&2
  exit 1
fi

cat >"${OPENCODE_CONFIG_DIR:-/root/.config/opencode}/devcontainers/config.json" <<JSON
{
  "portRangeStart": ${OCDC_PORT_RANGE_START},
  "portRangeEnd": ${OCDC_PORT_RANGE_END}
}
JSON

cat >"${OPENCODE_CONFIG_DIR:-/root/.config/opencode}/opencode.json" <<'JSON'
{
  "$schema": "https://opencode.ai/config.json",
  "autoupdate": false,
  "plugin": ["@kunickiaj/codemem", "opencode-devcontainers"],
  "permission": {
    "bash": {
      "*": "allow",
      "git *": "allow",
      "gh *": "allow"
    }
  },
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
      "command": ["/root/.local/share/mise/shims/mcp-fetch-server"],
      "enabled": true,
      "timeout": 20000
    },
    "sqlite": {
      "type": "local",
      "command": ["mcp-sqlite-server"],
      "enabled": true,
      "timeout": 20000
    },
    "memory": {
      "type": "local",
      "command": ["mcp-server-memory"],
      "environment": {
        "MEMORY_FILE_PATH": "/root/.local/share/opencode/mcp-memory.jsonl"
      },
      "enabled": true,
      "timeout": 20000
    },
    "docker": {
      "type": "local",
      "command": ["mcp-docker-server"],
      "enabled": true,
      "timeout": 20000
    },
    "playwright": {
      "type": "local",
      "command": ["/root/.local/share/mise/shims/playwright-mcp", "--headless", "--browser", "chromium"],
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

printf '%s\n' "${opencode_bin}"
EOF

RUN cat <<'EOF' >/usr/local/bin/start-opencode
#!/usr/bin/env bash
set -euo pipefail

auth_password="${OPENCODE_SERVER_PASSWORD:-${UI_PASSWORD:-}}"
if [ -z "${auth_password}" ]; then
  echo "Set OPENCODE_SERVER_PASSWORD or UI_PASSWORD in .env before starting the stack." >&2
  exit 1
fi

export OPENCODE_SERVER_PASSWORD="${auth_password}"
export OPENCODE_SERVER_USERNAME="${OPENCODE_SERVER_USERNAME:-${UI_USERNAME:-opencode}}"
export OPENCODE_PORT="${OPENCODE_PORT:-4096}"

opencode_bin="$(/usr/local/bin/write-opencode-config)"

exec "${opencode_bin}" web --hostname 0.0.0.0 --port "${OPENCODE_PORT}"
EOF

RUN cat <<'EOF' >/usr/local/bin/start-openchamber
#!/usr/bin/env bash
set -euo pipefail

ui_password="${OPENCHAMBER_UI_PASSWORD:-${UI_PASSWORD:-${OPENCODE_SERVER_PASSWORD:-}}}"
if [ -z "${ui_password}" ]; then
  echo "Set OPENCHAMBER_UI_PASSWORD, UI_PASSWORD, or OPENCODE_SERVER_PASSWORD in .env before starting OpenChamber." >&2
  exit 1
fi

export OPENCODE_SERVER_PASSWORD="${OPENCODE_SERVER_PASSWORD:-${UI_PASSWORD:-${ui_password}}}"
export OPENCODE_SERVER_USERNAME="${OPENCODE_SERVER_USERNAME:-${UI_USERNAME:-opencode}}"
export OPENCODE_PORT="${OPENCODE_PORT:-4096}"
export OPENCHAMBER_PORT="${OPENCHAMBER_PORT:-3000}"
export OPENCHAMBER_HOST="${OPENCHAMBER_HOST:-0.0.0.0}"
export OPENCHAMBER_OPENCODE_HOSTNAME="${OPENCHAMBER_OPENCODE_HOSTNAME:-0.0.0.0}"
unset OPENCODE_HOST
unset OPENCODE_SKIP_START

/usr/local/bin/write-opencode-config >/dev/null

openchamber_bin="$(command -v openchamber || true)"
if [ -z "${openchamber_bin}" ]; then
  echo "OpenChamber binary not found. Expected openchamber on PATH after installing @openchamber/web." >&2
  exit 1
fi

exec "${openchamber_bin}" serve \
  --foreground \
  --host "${OPENCHAMBER_HOST}" \
  --port "${OPENCHAMBER_PORT}" \
  --ui-password "${ui_password}"
EOF

RUN chmod +x \
  /usr/local/bin/git-credential-github-token \
  /usr/local/bin/configure-git-github \
  /usr/local/bin/write-opencode-config \
  /usr/local/bin/start-opencode \
  /usr/local/bin/start-openchamber

WORKDIR /workspace

EXPOSE 3000 4096

ENTRYPOINT ["tini", "--"]
CMD ["/usr/local/bin/start-opencode"]
