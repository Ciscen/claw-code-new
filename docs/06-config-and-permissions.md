# 配置与权限

## 概述

claw 的配置系统采用多层级加载策略，低优先级配置被高优先级覆盖。权限系统控制工具可以执行哪些操作。

**关键文件**:
- `rust/crates/runtime/src/config.rs` — 配置加载
- `rust/crates/runtime/src/permissions.rs` — 权限策略

---

## 配置文件加载顺序

配置按以下顺序加载，后者覆盖前者：

```mermaid
flowchart TD
    l1["1. ~/.claw.json<br/>用户全局配置"]
    l2["2. ~/.config/claw/settings.json<br/>XDG 标准路径"]
    l3["3. repo/.claw.json<br/>项目根目录"]
    l4["4. repo/.claw/settings.json<br/>项目配置目录"]
    l5["5. repo/.claw/settings.local.json<br/>本地配置（不提交到 git）"]
    
    l1 --> l2 --> l3 --> l4 --> l5
    
    l5 -->|"最终合并结果"| result["RuntimeConfig"]
```

### 配置示例

```json
{
  "model": "claude-sonnet-4-6",
  "permissions": {
    "defaultMode": "workspace-write"
  },
  "aliases": {
    "fast": "claude-haiku-4-5-20251213",
    "smart": "claude-opus-4-6"
  },
  "hooks": {
    "PreToolUse": ["./hooks/pre-check.sh"],
    "PostToolUse": ["./hooks/post-log.sh"]
  },
  "mcpServers": {
    "my-server": {
      "command": "node",
      "args": ["server.js"],
      "env": { "PORT": "3000" }
    }
  }
}
```

### 配置项说明

| 字段 | 类型 | 说明 |
|------|------|------|
| `model` | string | 默认模型名称 |
| `permissions.defaultMode` | string | 默认权限模式 |
| `aliases` | object | 自定义模型别名 |
| `hooks` | object | 钩子脚本配置 |
| `mcpServers` | object | MCP 服务器配置 |
| `allowedTools` | array | 工具白名单 |

---

## 权限系统

### 三种权限模式

```mermaid
flowchart LR
    subgraph modes [权限模式]
        ro["read-only<br/>只读<br/>只能读取文件和搜索"]
        ww["workspace-write<br/>工作区写入<br/>可读写项目文件"]
        dfa["danger-full-access<br/>完全访问<br/>可执行任意操作"]
    end
    
    ro -->|"升级"| ww -->|"升级"| dfa
```

| 模式 | 允许的操作 | 适用场景 |
|------|-----------|----------|
| **read-only** | 读取文件、搜索代码、查看状态 | 代码审查、问答 |
| **workspace-write** | 读取 + 写入/编辑项目文件 | 日常开发 |
| **danger-full-access** | 所有操作（含 Bash 命令执行） | 自动化、CI/CD |

### 权限检查流程

```mermaid
flowchart TD
    toolCall["工具调用请求"]
    
    toolCall --> hookOverride{"Pre-Hook 覆盖?"}
    hookOverride -->|"有覆盖"| useOverride["使用 Hook 的权限决策"]
    hookOverride -->|"无覆盖"| checkMode["检查当前权限模式"]
    
    checkMode --> compare{"工具要求 ≤ 当前模式?"}
    compare -->|"是"| allow["允许执行"]
    compare -->|"否"| promptUser{"交互模式?"}
    
    promptUser -->|"是"| askUser["询问用户<br/>是否允许?"]
    promptUser -->|"否"| deny["拒绝执行"]
    
    askUser -->|"允许"| allow
    askUser -->|"拒绝"| deny
    
    useOverride --> allow
```

### 工具与权限的对应关系

| 工具 | 所需权限 |
|------|----------|
| `read_file`, `glob_search`, `grep_search` | read-only |
| `web_search`, `web_fetch`, `todo_write` | read-only |
| `write_file`, `edit_file`, `notebook_edit` | workspace-write |
| `bash` | danger-full-access |
| `agent` | read-only |

### 通过 CLI 指定权限模式

```bash
# 只读模式
claw --permission-mode read-only prompt "审查这段代码"

# 工作区写入模式
claw --permission-mode workspace-write prompt "修复这个 bug"

# 完全访问（跳过所有权限确认）
claw --dangerously-skip-permissions prompt "重构整个项目"
```

---

## MCP 服务器配置

MCP（Model Context Protocol）服务器通过配置文件声明：

```json
{
  "mcpServers": {
    "filesystem": {
      "command": "npx",
      "args": ["-y", "@modelcontextprotocol/server-filesystem", "/path/to/dir"],
      "env": {}
    },
    "database": {
      "command": "python",
      "args": ["mcp_db_server.py"],
      "env": {
        "DATABASE_URL": "postgresql://..."
      }
    }
  }
}
```

### 支持的 MCP 传输方式

| 传输方式 | 说明 |
|----------|------|
| **stdio** | 通过子进程的 stdin/stdout 通信（最常用） |
| **WebSocket** | WebSocket 连接 |
| **Remote** | 远程 HTTP 连接 |

---

## 环境变量

| 变量 | 说明 |
|------|------|
| `ANTHROPIC_API_KEY` | Anthropic API 密钥 |
| `ANTHROPIC_AUTH_TOKEN` | Anthropic OAuth Token |
| `ANTHROPIC_BASE_URL` | Anthropic API 基础 URL |
| `OPENAI_API_KEY` | OpenAI 兼容 API 密钥 |
| `OPENAI_BASE_URL` | OpenAI 兼容 API 基础 URL |
| `XAI_API_KEY` | xAI API 密钥 |
| `DASHSCOPE_API_KEY` | DashScope API 密钥 |
| `HTTPS_PROXY` / `HTTP_PROXY` | HTTP 代理 |
| `NO_PROXY` | 代理排除列表 |
| `CLAUDE_CODE_AUTO_COMPACT_INPUT_TOKENS` | 自动压缩阈值 |
