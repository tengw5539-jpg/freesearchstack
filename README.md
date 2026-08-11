# FreeSearchStack · 零成本联网搜索方案

> 一套面向 Claude Code（尤其是**非官方后端**用户）的免费联网搜索整合方案。
> 把多个零成本/免费额度的搜索与抓取工具，通过 MCP 一键集成，**不强制禁用任何内置工具**，让模型根据工具实际可用性与任务需求**自主选择**调用。

---

## 为什么需要它

Claude Code 内置的 `WebSearch` 是 **Anthropic 服务端工具**——它由 API 后端在服务端执行搜索，客户端不参与。因此：

| 后端 | 内置 WebSearch | 结果 |
|---|---|---|
| Anthropic 官方 / DeepSeek 官方 `/anthropic` | ✅ 原生支持 | 可用 |
| OpenAI 格式聚合网关（opencode go、各类中转站） | ❌ 转换时被丢弃 | 报参数错误 / "Did 0 searches" |

本方案把**多种搜索能力包装成 MCP**，MCP 是本地子进程、与后端协议无关——**在任意后端下都能用**。

---

## 架构总览

```
┌─ 中文日常（无限量）─ CC-Web-MCP（duckduckgo→bing→bing_cn 降级链，零 key）
├─ 中文质量（免费资源包）─ 博查 Bocha（中文语义搜索）
├─ 英文质量（免费额度）─ Serper（Google 结果，2500 次/月）
├─ AI 合成搜索 ─ deepseek-search（DeepSeek 官方原生搜索，复用 DeepSeek key）
├─ Grok 搜索（可选）─ grok-search（Grok AI 搜索 + Tavily/Firecrawl 抓取）
├─ 抓取层 ─ Firecrawl（免 key）+ Jina Reader + Crawl4AI + web-access
└─ 人机验证兜底 ─ web-access（真实 Chrome CDP）
```

**核心原则**：所有工具并行存在，**不 `permissions.deny`、不禁用内置 WebSearch**。模型根据任务类型和当前后端实际可用性，自主决定调用哪个。

---

## 包含的 MCP 与来源项目

### 1. CC-Web-MCP — 中文无限量搜索（零 key）
- **来源**: [JcDizzy/CC-Web-MCP](https://github.com/JcDizzy/CC-Web-MCP) (PyPI: `cc-web-mcp`)
- **工具**: `web_search` · `fetch_url` · `research_brief` · `health_check`
- **原理**: 本地搜索，默认后端链 `duckduckgo → bing → bing_cn` 自动降级；专为第三方模型后端设计
- **成本**: 零 key，无限量
- **本项目改动**: 修复了 `mcp 2.0` 导致的启动崩溃（`mcp.server.fastmcp` 模块缺失），用 `uv tool install --with "mcp<2.0"` 固定兼容版本

### 2. websearch-deepseek — DeepSeek 原生搜索（AI 合成答案）
- **来源**: [lyumeng/websearch-deepseek](https://github.com/lyumeng/websearch-deepseek) (npm: `websearch-deepseek`)
- **工具**: `web_search`（返回 AI 合成答案 + 来源链接）
- **原理**: MCP 子进程直连 `api.deepseek.com/anthropic`，调用 DeepSeek 官方 `web_search_20250305` 服务端工具，**绕过后端网关**——在任何后端下都可用
- **成本**: 走你已有的 DeepSeek key，约 $0.005/次，国内直连免代理
- **本项目改动**: 用 `node <mcp.js>` 直调替代 npm 命令包装，解决 Windows 下 MCP stdio 启动问题

### 3. GrokSearch — Grok AI 搜索 + 抓取（可选）
- **来源**: [GuDaStudio/GrokSearch](https://github.com/GuDaStudio/GrokSearch)（另见 Rust 版 [Episkey-G/GrokSearch-rs](https://github.com/Episkey-G/GrokSearch-rs)）
- **工具**: `web_search` · `web_fetch` · `web_map` · `get_sources` · `switch_model` · `toggle_builtin_tools`
- **原理**: 双引擎——Grok 负责 AI 搜索（OpenAI 兼容接口），Tavily → Firecrawl 负责抓取降级
- **成本**: Grok 需 xAI key（无免费层）或走代理；Tavily/Firecrawl 免费额度
- **本项目改动**: `uv tool install` 全局安装替代 `uvx` 冷启动（解决 MCP 连接超时）

### 4. 博查 Bocha — 中文语义搜索
- **来源**: [BochaAI/bocha-search-mcp](https://github.com/BochaAI/bocha-search-mcp)，端点 `api.bochaai.com/v1/web-search`
- **说明**: 国内 60%+ AI 应用的搜索供应方，DeepSeek/阿里/字节官方搜索后端；免费资源包（官方控制台领取）
- **注意**: 官方 MCP 仓库较旧（2025-04 后未更新），当前建议直接用 HTTP API 或社区新封装

### 5. 辅助工具
| 工具 | 来源 | 用途 |
|---|---|---|
| **Serper** | [serper.dev](https://serper.dev) | Google 搜索结果 API，2500 次/月免费 |
| **Firecrawl** | [firecrawl.dev](https://firecrawl.dev) | 抓取/搜索，托管 MCP 免 key，1000 credits/月 |
| **Jina Reader** | [jina.ai/reader](https://jina.ai/reader) | `r.jina.ai/<URL>` 前缀读页，需代理 |
| **Crawl4AI** | [unclecode/crawl4ai](https://github.com/unclecode/crawl4ai) | 本地抓取框架（77k★），MCP 需 Docker 自托管 |
| **web-access** | 本地 skill | 真实 Chrome CDP，过人机验证/登录墙 |

---

## 快速开始

### 0. 前置
```bash
# Node.js >= 18, uv, Claude Code CLI
node -v && uvx --version && claude --version
```

### 1. 配置 Key
```bash
cp .env.example .env
# 编辑 .env，至少填 DEEPSEEK_API_KEY（可零成本跑起 AI 搜索）
```

### 2. 一键安装
```bash
bash scripts/install.sh          # 自动安装并注册所有 MCP
```

### 3. 生成搜索引导
```bash
bash scripts/gen_claude_md.sh >> ~/.claude/CLAUDE.md   # 追加搜索规则到全局 CLAUDE.md
```

### 4. 验证
```bash
claude mcp list                  # 应看到 cc-web / deepseek-search / grok-search 等 ✔ Connected
```

---

## 使用方式

联网需求时，模型按以下逻辑自主选择（无需手动切换）：

1. **当前后端支持内置 WebSearch**（官方 Anthropic / DeepSeek 官方）→ 直接用内置
2. **当前后端是 OpenAI 格式网关** → 内置 WebSearch 不可用，改用 MCP：
   - 中文搜索 → `cc-web` / 博查
   - 要 AI 综合答案 → `deepseek-search`
   - 读特定 URL → `cc-web fetch_url` / `grok-search web_fetch`
   - 登录墙/验证码 → `web-access`（真实浏览器）

> 完整选择策略见 `scripts/gen_claude_md.sh` 生成的引导块。

---

## 常见问题

**Q: 内置 WebSearch 还是报错？**
如果后端是 OpenAI 格式网关，内置 WebSearch 必然失效——这是后端限制，改用 MCP 工具即可。

**Q: grok-search 连不上 api.x.ai？**
xAI 国内直连不通，需在 MCP env 里配 `HTTPS_PROXY`；且 xAI API 无免费层，需充值。

**Q: cc-web 搜索慢？**
duckduckgo 国内不稳会先超时，然后自动降级到 bing/bing_cn——这是正常降级，最终会返回结果。

**Q: 怎么加自己的搜索 key？**
填 `.env` 后重跑 `install.sh`，或直接 `claude mcp add` 单独注册。

---

## 删除 / 卸载

```bash
claude mcp remove cc-web -s user
claude mcp remove deepseek-search -s user
claude mcp remove grok-search -s user
```

---

## 许可与致谢

- 各 MCP 来源项目的许可证：CC-Web-MCP(MIT)、websearch-deepseek(MIT)、GrokSearch(MIT)、mcp-searxng(MIT)
- 本仓库为**整合脚本与配置模板**，不含任何 API Key
- 感谢以上开源项目及 Claude Code MCP 生态
