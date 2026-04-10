# CLI 与 REPL 交互

## 概述

claw 提供两种交互方式：一次性 prompt 模式和交互式 REPL 模式。本文档介绍 CLI 的参数解析、REPL 的交互机制和输出渲染。

**关键文件**:
- `rust/crates/rusty-claude-cli/src/main.rs` — CLI 入口和 REPL 循环
- `rust/crates/rusty-claude-cli/src/input.rs` — REPL 输入处理
- `rust/crates/rusty-claude-cli/src/render.rs` — 终端渲染

---

## CLI 命令结构

### 参数解析流程

```mermaid
flowchart TD
    argv["命令行参数 argv"]
    
    argv --> parseArgs["parse_args()<br/>手动参数解析"]
    parseArgs --> action["CliAction 枚举"]
    
    action --> prompt["Prompt<br/>一次性执行"]
    action --> repl["Repl<br/>交互式循环"]
    action --> login["Login/Logout<br/>OAuth 认证"]
    action --> doctor["Doctor<br/>健康检查"]
    action --> status["Status<br/>状态查看"]
    action --> agents["Agents/Mcp/Skills<br/>发现命令"]
    action --> resume["ResumeSession<br/>恢复会话"]
    action --> other["其他子命令..."]
```

### 常用 CLI 参数

| 参数 | 说明 | 示例 |
|------|------|------|
| `--model MODEL` | 指定模型 | `--model sonnet` |
| `--output-format` | 输出格式（text/json） | `--output-format json` |
| `--permission-mode` | 权限模式 | `--permission-mode read-only` |
| `--dangerously-skip-permissions` | 跳过权限确认 | |
| `--allowedTools` | 工具白名单 | `--allowedTools read,glob` |
| `--resume` | 恢复会话 | `--resume latest` |
| `--compact` | 紧凑输出模式 | |
| `--version` / `-V` | 显示版本 | |

### 子命令

```bash
claw prompt "text"      # 一次性 prompt（无 REPL）
claw help               # 显示帮助
claw version            # 显示版本
claw status             # 显示状态
claw sandbox            # 显示沙盒信息
claw doctor             # 健康检查
claw login              # OAuth 登录
claw logout             # 清除凭证
claw agents             # 列出可用 Agent
claw mcp                # 列出 MCP 服务器
claw skills             # 列出可用技能
claw init               # 初始化项目（创建 CLAUDE.md）
claw system-prompt      # 显示系统提示词
```

---

## REPL 交互模式

### 启动 REPL

```bash
cd rust
./target/debug/claw              # 默认进入 REPL
./target/debug/claw --model opus  # 指定模型
```

### REPL 循环

```mermaid
flowchart TD
    start["REPL 启动"]
    
    start --> prompt["显示提示符 >"]
    prompt --> input["等待用户输入<br/>rustyline 行编辑"]
    
    input --> check{"输入类型?"}
    
    check -->|"以 / 开头"| slash["斜杠命令处理<br/>parse_slash_command()"]
    check -->|"普通文本"| turn["执行对话轮次<br/>LiveCli.run_turn()"]
    check -->|"Ctrl+C"| interrupt["中断当前操作"]
    check -->|"Ctrl+D / /quit"| exit["退出 REPL"]
    
    slash --> prompt
    turn --> render["流式渲染输出<br/>Markdown → ANSI"]
    render --> prompt
    interrupt --> prompt
```

### 行编辑功能（rustyline）

REPL 基于 rustyline 库，提供：
- **历史记录**: 上/下方向键浏览历史输入
- **行编辑**: Emacs 风格的快捷键（Ctrl+A/E/K/U 等）
- **Tab 补全**: 自动补全斜杠命令、模型名、权限模式

### Tab 补全

```
> /he<TAB>    → /help
> /mo<TAB>    → /model
> /sk<TAB>    → /skills
> --mo<TAB>   → --model
```

---

## 斜杠命令体系

REPL 中以 `/` 开头的输入被解析为斜杠命令：

### 会话管理

| 命令 | 说明 |
|------|------|
| `/help` | 显示所有可用命令 |
| `/status` | 当前会话状态 |
| `/cost` | Token 用量和费用 |
| `/compact` | 压缩会话历史 |
| `/clear` | 开始新会话 |
| `/resume <path>` | 恢复已保存的会话 |
| `/session` | 显示会话信息 |
| `/export` | 导出会话 |

### 模型和权限

| 命令 | 说明 |
|------|------|
| `/model [name]` | 查看或切换模型 |
| `/permissions [mode]` | 查看或切换权限模式 |
| `/version` | 显示版本信息 |

### 工作区操作

| 命令 | 说明 |
|------|------|
| `/diff` | 显示 git diff |
| `/commit` | 生成提交信息并提交 |
| `/pr` | 创建 Pull Request |
| `/issue` | 创建 GitHub Issue |
| `/init` | 初始化 CLAUDE.md |
| `/config` | 查看配置 |
| `/memory` | 查看已加载的指令文件 |

### 发现和调试

| 命令 | 说明 |
|------|------|
| `/doctor` | 健康检查 |
| `/mcp` | MCP 服务器信息 |
| `/agents` | Agent 列表 |
| `/skills` | 技能列表 |
| `/tasks` | 任务列表 |

### 插件管理

| 命令 | 说明 |
|------|------|
| `/plugin list` | 列出插件 |
| `/plugin install <path>` | 安装插件 |
| `/plugin enable <name>` | 启用插件 |
| `/plugin disable <name>` | 禁用插件 |

---

## 输出渲染

### Markdown 终端渲染

claw 将模型返回的 Markdown 文本渲染为终端 ANSI 转义码，实现：

```mermaid
flowchart LR
    md["Markdown 文本"]
    md --> parse["pulldown-cmark<br/>Markdown 解析"]
    parse --> highlight["syntect<br/>代码语法高亮"]
    highlight --> ansi["crossterm<br/>ANSI 颜色输出"]
    ansi --> terminal["终端显示"]
```

- **标题**: 粗体 + 颜色
- **代码块**: 语法高亮（支持多种语言）
- **链接**: 带颜色和下划线
- **列表**: 带缩进和项目符号
- **粗体/斜体**: ANSI 加粗/斜体

### 流式输出

模型的回复通过 SSE 流式到达，claw 实时渲染每个文本增量：

```
模型 SSE 事件:  "你" → "好" → "，" → "我" → "来" → "帮" → ...
终端输出:        你好，我来帮...（打字机效果）
```

### Spinner 加载动画

在等待模型响应或工具执行时，显示旋转动画提示用户：

```
⠋ Thinking...
⠙ Running bash command...
⠹ Reading file...
```

---

## JSON 输出模式

通过 `--output-format json` 启用，所有输出以 JSON 格式呈现，方便自动化工具解析：

```bash
claw --output-format json prompt "hello"
```

输出：
```json
{
  "type": "assistant",
  "content": "Hello! How can I help you today?",
  "usage": {
    "input_tokens": 150,
    "output_tokens": 12
  }
}
```

错误输出：
```json
{
  "type": "error",
  "error": "missing ANTHROPIC_API_KEY"
}
```
