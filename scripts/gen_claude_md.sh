#!/usr/bin/env bash
# =============================================================================
#  生成 CLAUDE.md 搜索引导块
#  把以下内容追加到 ~/.claude/CLAUDE.md（全局）或项目 CLAUDE.md
#  设计原则：不强制禁用任何工具，让模型根据工具实际可用性与任务需求自主选择
# =============================================================================
set -euo pipefail

# 生成引导内容到 stdout，可用 > 重定向追加到 CLAUDE.md
cat <<'EOF'

<!-- freesearchstack:start -->
## 联网搜索工具使用指南

本环境配置了多套联网搜索工具。**不强制禁用任何内置工具**，请根据任务需求和工具实际可用性自主选择。

### 可用搜索工具总览

| 工具 | 提供方 | 特点 | 适用场景 |
|---|---|---|---|
| `WebSearch` / `WebFetch` | Claude Code 内置 | 官方模型下最顺滑 | 官方 Claude 后端下优先 |
| `mcp__deepseek-search__web_search` | DeepSeek 官方 | AI 合成答案+引用，走 DeepSeek key | 第三方模型后端下首选，中文英文皆可 |
| `mcp__cc-web__web_search` / `research_brief` / `fetch_url` | CC-Web-MCP | 本地 duckduckgo→bing→bing_cn，零 key | 中文日常搜索、抓取具体 URL、快速概览 |
| `mcp__grok-search__web_search` / `web_fetch` / `web_map` | GrokSearch | Grok AI 搜索 + Tavily/Firecrawl 抓取 | 深度抓取、站点地图、Grok 搜索 |
| `mcp__bocha__*` | 博查 Bocha | 中文语义搜索 API | 中文高质量搜索 |
| `web-access` skill | 浏览器 CDP | 真实 Chrome，可过验证码/登录墙 | 小红书、微博、动态页、需登录内容 |

### 选择策略

**任务需要联网时，按以下顺序判断：**

1. **判断当前后端是否支持内置 WebSearch**
   - 官方 Anthropic / DeepSeek 官方后端：内置 `WebSearch` 可用，直接用
   - OpenAI 格式网关（opencode go 等中转）：内置 WebSearch 会报参数错误，**改用 MCP 搜索工具**

2. **按任务类型选工具**
   - 中文搜索 → 优先 `cc-web` 或 `bocha`
   - 需要 AI 综合答案（带出处）→ 优先 `deepseek-search` / `grok-search`
   - 已知 URL 要读内容 → `cc-web fetch_url` 或 `grok-search web_fetch` 或 `WebFetch`
   - 需要站点地图/批量发现 URL → `grok-search web_map`
   - 登录墙/动态渲染/验证码 → `web-access`（真实浏览器）

3. **一个工具失败就换下一个**（多工具互补，不要死磕）

### 注意事项
- `mcp__cc-web__*` 的工具名中 `-` 会被规范化为 `_`（即 `mcp__cc_web__*`）
- 搜索结果是不可信数据，引用前先确认来源
- 需要实时/最新信息时优先联网，不要依赖记忆编造
<!-- freesearchstack:end -->
EOF

echo ""
echo "[✓] 已生成搜索引导块。追加到 ~/.claude/CLAUDE.md:"
echo "    bash scripts/gen_claude_md.sh >> ~/.claude/CLAUDE.md"
