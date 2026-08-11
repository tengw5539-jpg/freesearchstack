#!/usr/bin/env bash
# =============================================================================
#  FreeSearchStack — 零成本搜索方案一键部署脚本
# =============================================================================
#  基于 Claude Code MCP 生态，整合多个免费搜索/抓取工具。
#  脚本不含任何 API Key —— Key 通过环境变量或 .env 文件提供。
#
#  用法:
#     bash install.sh              # 交互式安装
#     DEEPSEEK_API_KEY=sk-xxx bash install.sh   # 带 key 静默安装
#
#  前置要求:
#     - node >= 18 (npm 全局搜索 MCP 需要)
#     - uv / uvx (Python MCP 需要)  https://astral.sh/uv/
#     - Claude Code CLI
# =============================================================================
set -euo pipefail

# ── 颜色输出 ────────────────────────────────────────────────────────────────
RED='\033[0;31m'; GREEN='\033[0;32m'; YELLOW='\033[1;33m'; NC='\033[0m'
info()  { echo -e "${GREEN}[✓]${NC} $1"; }
warn()  { echo -e "${YELLOW}[!]${NC} $1"; }
error() { echo -e "${RED}[✗]${NC} $1"; }

# ── 0. 前置检查 ─────────────────────────────────────────────────────────────
echo "==============================================="
echo "  FreeSearchStack 安装器"
echo "==============================================="

check_cmd() {
  if command -v "$1" >/dev/null 2>&1; then info "$1: $(command -v $1)"; return 0
  else warn "$1: 未安装"; return 1; fi
}

check_cmd node || { error "需要 Node.js >= 18"; exit 1; }
check_cmd uvx  || { error "需要 uv (安装: irm https://astral.sh/uv/install.ps1 | iex 或 curl -LsSf https://astral.sh/uv/install.sh | sh)"; exit 1; }
check_cmd claude || { error "需要 Claude Code CLI"; exit 1; }

# 加载 .env（如果存在）
if [ -f ".env" ]; then
  info "加载 .env"
  set -a; source .env; set +a
fi

# ── 1. 安装各搜索 MCP ──────────────────────────────────────────────────────
echo ""
echo "───── 1/4  安装 CC-Web-MCP（中文无限量搜索） ─────"
# CC-Web-MCP: 本地 duckduckgo→bing→bing_cn 降级链，专为第三方模型后端设计
# 来源: https://github.com/JcDizzy/CC-Web-MCP
if ! uv tool install --from "cc-web-mcp==0.1.10" --with "mcp<2.0" cc-web-mcp 2>/dev/null; then
  warn "cc-web-mcp 全局安装失败，尝试 uvx 方式"
  uvx cc-web-mcp init --runner uvx 2>&1 | tail -5 || warn "cc-web 初始化失败，可稍后手动执行"
fi
# 注册 MCP（若未注册）
if ! claude mcp list 2>/dev/null | grep -q "cc-web"; then
  claude mcp add cc-web --scope user --transport stdio -- "$(command -v cc-web-mcp)" serve 2>&1 | tail -2 || warn "cc-web MCP 注册失败"
fi
info "CC-Web-MCP 就绪（工具: web_search / fetch_url / research_brief / health_check）"

echo ""
echo "───── 2/4  安装 DeepSeek 搜索（AI 合成答案） ─────"
# websearch-deepseek: 直连 api.deepseek.com/anthropic 调用 web_search_20250305 服务端工具
# 复用 DeepSeek 官方 key，走 Anthropic 兼容端点，绕过后端网关
# 来源: https://github.com/lyumeng/websearch-deepseek  (npm: websearch-deepseek)
if [ -n "${DEEPSEEK_API_KEY:-}" ]; then
  npm install -g websearch-deepseek 2>&1 | tail -2
  NODE_BIN="$(command -v node)"
  MCP_JS="$(npm root -g 2>/dev/null)/websearch-deepseek/dist/src/mcp.js"
  if [ -f "$MCP_JS" ]; then
    if ! claude mcp list 2>/dev/null | grep -q "deepseek-search"; then
      claude mcp add deepseek-search --scope user --transport stdio -- "$NODE_BIN" "$MCP_JS" \
        --env DEEPSEEK_API_KEY="$DEEPSEEK_API_KEY" \
        --env WEBSEARCH_MODEL="${WEBSEARCH_MODEL:-deepseek-v4-flash}" \
        --env WEBSEARCH_THINKING="${WEBSEARCH_THINKING:-enabled}" 2>&1 | tail -2 || warn "deepseek-search 注册失败"
    fi
    info "DeepSeek 搜索就绪（工具: web_search → DeepSeek 原生搜索）"
  else
    warn "websearch-deepseek 入口未找到，跳过"
  fi
else
  warn "未设置 DEEPSEEK_API_KEY，跳过 DeepSeek 搜索（可用 .env 提供）"
fi

echo ""
echo "───── 3/4  安装 Grok 搜索（可选，需 xAI key 或走代理） ─────"
# GrokSearch: Grok AI 搜索 + Tavily/Firecrawl 抓取双引擎
# 来源: https://github.com/GuDaStudio/GrokSearch
if [ -n "${GROK_API_KEY:-}" ] || [ -n "${TAVILY_API_KEY:-}" ]; then
  uv tool install --from "git+https://github.com/GuDaStudio/GrokSearch@grok-with-tavily" grok-search 2>&1 | tail -2
  if ! claude mcp list 2>/dev/null | grep -q "grok-search"; then
    claude mcp add grok-search --scope user --transport stdio -- "$(command -v grok-search)" 2>&1 | tail -2 || warn "grok-search 注册失败"
  fi
  info "Grok 搜索就绪（工具: web_search / web_fetch / web_map / get_sources / switch_model）"
else
  warn "未设置 GROK_API_KEY / TAVILY_API_KEY，跳过 Grok 搜索"
fi

echo ""
echo "───── 4/4  安装博查搜索（中文质量，免费资源包） ─────"
# 博查 Bocha: 中文语义搜索 API，DeepSeek/阿里/字节等官方搜索供应方
# 来源: https://github.com/BochaAI/bocha-search-mcp
# 注意: 博查官方 MCP 仓库较旧，推荐用 HTTP API 方式或社区较新封装
if [ -n "${BOCHA_API_KEY:-}" ]; then
  # 直接注册为一个 HTTP 搜索工具的轻量 MCP（用 Python FastMCP）
  uv tool install --from "git+https://github.com/BochaAI/bocha-search-mcp" bocha-search-mcp 2>&1 | tail -2 || \
    warn "博查 MCP 安装失败（仓库较旧，可能需要 Python 3.12+）"
  info "博查 key 已检测到（BOCHA_API_KEY），可手动注册对应 MCP"
else
  warn "未设置 BOCHA_API_KEY，跳过博查搜索（可在 https://open.bochaai.com 领取免费资源包）"
fi

echo ""
echo "==============================================="
echo "  安装完成！验证:"
echo "    claude mcp list"
echo ""
echo "  生成搜索引导: 运行 scripts/gen_claude_md.sh 生成 CLAUDE.md 搜索规则"
echo "==============================================="
