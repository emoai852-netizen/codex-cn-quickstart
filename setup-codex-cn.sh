#!/usr/bin/env bash
# ==============================================================================
# setup-codex-cn.sh — Zero-dependency local configurator for OpenAI Codex CLI
# & optional Claude Code shell snippet (macOS / Linux / WSL)
#
# - Automatically backs up existing ~/.codex/config.toml & ~/.codex/auth.json
# - Writes verified Codex Responses API config (wire_api = "responses")
# - Warns about local HTTP_PROXY/HTTPS_PROXY routing conflicts on CN direct line
# - Never uploads credentials or prints full API keys in cleartext
#
# Maintained with care by EMOAI (https://emoai.xyz | https://emooo.cc)
# Issues & feedback welcome — 欢迎大家随时测评、监察与指教！
# ==============================================================================

set -euo pipefail

DEFAULT_CN_BASE="https://cn.emoai.xyz/v1"
DEFAULT_GLOBAL_BASE="https://api.emooo.cc/v1"
DEFAULT_MODEL="gpt-6.3-astra"
CODEX_DIR="${HOME}/.codex"

MODE=""
CUSTOM_BASE=""
MODEL="${DEFAULT_MODEL}"
API_KEY=""
DRY_RUN="false"
SHOW_CLAUDE="false"

usage() {
  cat <<'EOF'
Usage: ./setup-codex-cn.sh [options]

Options:
  --mode <cn|global|custom>  Endpoint mode:
                               cn     = https://cn.emoai.xyz/v1 (国内免代理 AS9929 直连)
                               global = https://api.emooo.cc/v1 (海外/常开全局代理推荐)
                               custom = use with --base-url
  --base-url <url>           Custom OpenAI-compatible Base URL (requires --mode custom)
  --model <model_id>         Default Codex model (default: gpt-6.3-astra)
  --claude-snippet           Also print matching Claude Code env export snippet
  --dry-run                  Preview generated config without modifying files
  -h, --help                 Show this help message

Examples:
  ./setup-codex-cn.sh
  ./setup-codex-cn.sh --mode cn --model gpt-6.3-astra --claude-snippet
  ./setup-codex-cn.sh --mode global --dry-run
EOF
}

mask_key() {
  local k="$1"
  local len="${#k}"
  if [ "$len" -le 10 ]; then
    printf '****'
  else
    printf '%s****%s' "${k:0:6}" "${k:len-4:4}"
  fi
}

normalize_openai_base() {
  local url="$1"
  url="${url%/}"
  case "$url" in
    */v1) printf '%s' "$url" ;;
    *)    printf '%s/v1' "$url" ;;
  esac
}

derive_claude_base() {
  local url="$1"
  url="${url%/}"
  printf '%s' "${url%/v1}"
}

while [ "$#" -gt 0 ]; do
  case "$1" in
    --mode)
      MODE="${2:-}"
      shift 2
      ;;
    --base-url)
      CUSTOM_BASE="${2:-}"
      shift 2
      ;;
    --model)
      MODEL="${2:-}"
      shift 2
      ;;
    --claude-snippet)
      SHOW_CLAUDE="true"
      shift
      ;;
    --dry-run)
      DRY_RUN="true"
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      printf 'Unknown option: %s\n\n' "$1" >&2
      usage >&2
      exit 1
      ;;
  esac
done

printf '\n============================================================\n'
printf '  Codex CLI 快速配置助手 (CN Direct / Global / Custom)\n'
printf '  新手图文与 48 秒视频教程: https://emoai.xyz/beginner-guide\n'
printf '============================================================\n\n'

# 1. Select endpoint mode
if [ -z "$MODE" ]; then
  printf '请选择接入线路:\n'
  printf '  [1] 国内免代理直连 (推荐未开代理): %s\n' "$DEFAULT_CN_BASE"
  printf '  [2] 全球节点 (海外或常开全局代理): %s\n' "$DEFAULT_GLOBAL_BASE"
  printf '  [3] 自定义 OpenAI 兼容 Base URL\n'
  printf '请输入选项 [1/2/3] (默认 1): '
  read -r choice
  case "${choice:-1}" in
    1) MODE="cn" ;;
    2) MODE="global" ;;
    3) MODE="custom" ;;
    *)
      printf '无效选项: %s\n' "$choice" >&2
      exit 1
      ;;
  esac
fi

case "$MODE" in
  cn)
    BASE_URL="$DEFAULT_CN_BASE"
    ;;
  global)
    BASE_URL="$DEFAULT_GLOBAL_BASE"
    ;;
  custom)
    if [ -z "$CUSTOM_BASE" ]; then
      printf '请输入自定义 Base URL (例如 https://api.example.com/v1): '
      read -r CUSTOM_BASE
    fi
    if [ -z "$CUSTOM_BASE" ]; then
      printf '错误: 自定义 Base URL 不能为空。\n' >&2
      exit 1
    fi
    BASE_URL="$(normalize_openai_base "$CUSTOM_BASE")"
    ;;
  *)
    printf '错误: 不支持的 --mode 值: %s (请选 cn / global / custom)\n' "$MODE" >&2
    exit 1
    ;;
esac

# 2. Proxy routing conflict gentle check
if [ "$MODE" = "cn" ]; then
  if [ -n "${HTTP_PROXY:-}" ] || [ -n "${HTTPS_PROXY:-}" ] || [ -n "${ALL_PROXY:-}" ] || [ -n "${http_proxy:-}" ] || [ -n "${https_proxy:-}" ]; then
    printf '\n[温馨提示] 检测到当前终端设置了系统代理环境变量 (HTTP_PROXY/HTTPS_PROXY/ALL_PROXY)。\n'
    printf '          如果代理处于开启状态，直连 %s 可能会绕路导致变慢。\n' "$DEFAULT_CN_BASE"
    printf '          建议：要么改选全球节点 (%s)，要么在代理规则中将 cn.emoai.xyz 设为 DIRECT。\n\n' "$DEFAULT_GLOBAL_BASE"
  fi
fi

# 3. Choose model if interactive and not specified
if [ -t 0 ] && [ "$DRY_RUN" = "false" ]; then
  printf '默认模型 [回车使用 %s，或输入 gpt-6.2-sol 等其他模型ID]: ' "$MODEL"
  read -r input_model
  if [ -n "$input_model" ]; then
    MODEL="$input_model"
  fi
fi

# 4. Read API key silently (unless dry-run)
if [ "$DRY_RUN" = "true" ]; then
  API_KEY="sk-your-api-key-placeholder"
else
  printf '请粘贴你的 API Key (输入时隐藏显示，不会明文打印): '
  stty -echo 2>/dev/null || true
  read -r API_KEY
  stty echo 2>/dev/null || true
  printf '\n'
  if [ -z "$API_KEY" ]; then
    printf '错误: API Key 不能为空。\n' >&2
    exit 1
  fi
fi

CONFIG_TOML="$(cat <<EOF
model_provider = "OpenAI"
model = "${MODEL}"
review_model = "${MODEL}"
web_search = "live"
disable_response_storage = true
network_access = "enabled"

[model_providers.OpenAI]
name = "OpenAI"
base_url = "${BASE_URL}"
wire_api = "responses"
requires_openai_auth = true
EOF
)"

if [ "$DRY_RUN" = "true" ]; then
  printf '\n--- [DRY-RUN] 预览将生成的 %s/config.toml ---\n' "$CODEX_DIR"
  printf '%s\n' "$CONFIG_TOML"
  printf '\n--- [DRY-RUN] 预览将生成的 %s/auth.json ---\n' "$CODEX_DIR"
  printf '{\n  "OPENAI_API_KEY": "%s"\n}\n' "$(mask_key "$API_KEY")"
else
  mkdir -p "$CODEX_DIR"
  TS="$(date +%Y%m%d-%H%M%S)"

  if [ -f "${CODEX_DIR}/config.toml" ]; then
    cp "${CODEX_DIR}/config.toml" "${CODEX_DIR}/config.toml.bak.${TS}"
    printf '已备份原配置: %s/config.toml.bak.%s\n' "$CODEX_DIR" "$TS"
  fi
  if [ -f "${CODEX_DIR}/auth.json" ]; then
    cp "${CODEX_DIR}/auth.json" "${CODEX_DIR}/auth.json.bak.${TS}"
    printf '已备份原密钥: %s/auth.json.bak.%s\n' "$CODEX_DIR" "$TS"
  fi

  printf '%s\n' "$CONFIG_TOML" > "${CODEX_DIR}/config.toml"

  # Safely escape JSON special chars in API key without external deps
  ESCAPED_KEY="${API_KEY//\\/\\\\}"
  ESCAPED_KEY="${ESCAPED_KEY//\"/\\\"}"
  umask 077
  printf '{\n  "OPENAI_API_KEY": "%s"\n}\n' "$ESCAPED_KEY" > "${CODEX_DIR}/auth.json"
  chmod 600 "${CODEX_DIR}/auth.json"

  printf '\n[完成] Codex CLI 配置已写入:\n'
  printf '  - 配置文件: %s/config.toml\n' "$CODEX_DIR"
  printf '  - 密钥文件: %s/auth.json (权限 600, Key: %s)\n' "$CODEX_DIR" "$(mask_key "$API_KEY")"
  printf '  - 接入端点: %s\n' "$BASE_URL"
  printf '  - 默认模型: %s\n' "$MODEL"
fi

# 5. Optional Claude Code snippet
if [ "$SHOW_CLAUDE" = "true" ]; then
  CLAUDE_BASE="$(derive_claude_base "$BASE_URL")"
  printf '\n--- 配套 Claude Code 环境变量参考 (注意末尾不带 /v1) ---\n'
  printf 'export ANTHROPIC_BASE_URL="%s"\n' "$CLAUDE_BASE"
  printf 'export ANTHROPIC_AUTH_TOKEN="%s"\n' "$(mask_key "$API_KEY")"
fi

printf '\n下一步:\n'
printf '  1. 直接运行 `codex` 开始对话；\n'
printf '  2. 若系统残留旧环境变量，可执行 `unset OPENAI_API_KEY OPENAI_BASE_URL` 后再试；\n'
printf '  3. 查看实时线路监控与状态: https://emoai.xyz/monitor\n'
printf '  感谢您的使用与支持，有任何建议欢迎随时提 Issue 指教！\n\n'
