# Claw Code 架构总览

## 项目定位

Claw Code 是一个用 Rust 编写的 **CLI Agent 工具**（类似 Claude Code），核心能力是通过大语言模型（LLM）驱动的智能编程助手。用户可以通过命令行与模型对话，模型能够调用内置工具（如读写文件、执行 Bash 命令、搜索代码等）来完成复杂的编程任务。

### 核心特性

- 支持 Anthropic Claude、xAI Grok、OpenAI 兼容模型（OpenRouter、Ollama、DashScope 等）
- 内置丰富的工具系统（文件操作、代码搜索、Bash 执行、Web 搜索等）
- 插件系统和 MCP（Model Context Protocol）协议支持
- 交互式 REPL 和一次性 prompt 两种模式
- 会话持久化、自动压缩、恢复能力
- 细粒度权限控制
- 流式输出、Markdown 终端渲染

---

## 技术栈

| 技术 | 用途 |
|------|------|
| **Rust** | 核心语言，提供内存安全和高性能 |
| **tokio** | 异步运行时，处理并发 HTTP 请求 |
| **reqwest** (rustls) | HTTP 客户端，与 LLM API 通信 |
| **serde / serde_json** | JSON 序列化/反序列化 |
| **rustyline** | REPL 交互（行编辑、Tab 补全、历史） |
| **crossterm** | 终端控制（颜色、光标） |
| **syntect** | 语法高亮渲染 |
| **pulldown-cmark** | Markdown 解析 |
| **flate2** | 压缩（PDF 文本提取） |
| **sha2** | 文件哈希（缓存和去重） |
| **regex / glob / walkdir** | 文件搜索和遍历 |

---

## 工作区结构

项目的 Rust 代码位于 `rust/` 目录下，是一个 Cargo Workspace，包含 9 个 crate：

```
rust/
├── Cargo.toml              # Workspace 根配置
├── Cargo.lock              # 依赖版本锁
└── crates/
    ├── telemetry/          # 遥测与追踪（最底层，无内部依赖）
    ├── plugins/            # 插件系统（无内部依赖）
    ├── runtime/            # 核心运行时（依赖 telemetry, plugins）
    ├── api/                # API 客户端层（依赖 runtime, telemetry）
    ├── commands/           # 斜杠命令（依赖 runtime, plugins）
    ├── tools/              # 工具系统（依赖 api, commands, runtime, plugins）
    ├── compat-harness/     # 兼容性测试工具（依赖 commands, tools, runtime）
    ├── mock-anthropic-service/ # Mock 服务（依赖 api）
    └── rusty-claude-cli/   # CLI 主入口（依赖所有 crate）
```

---

## Crate 依赖关系图

```mermaid
flowchart TB
    subgraph foundation [基础层]
        telemetry["telemetry<br/>遥测与追踪"]
        plugins["plugins<br/>插件系统"]
    end

    subgraph core [核心层]
        runtime["runtime<br/>核心运行时"]
        api["api<br/>API 客户端"]
    end

    subgraph feature [功能层]
        commands["commands<br/>斜杠命令"]
        tools["tools<br/>工具系统"]
    end

    subgraph app [应用层]
        cli["rusty-claude-cli<br/>CLI 主入口 - 二进制: claw"]
    end

    subgraph testing [测试层]
        compat["compat-harness<br/>兼容性测试"]
        mock["mock-anthropic-service<br/>Mock 服务"]
    end

    telemetry --> runtime
    plugins --> runtime
    telemetry --> api
    runtime --> api

    plugins --> commands
    runtime --> commands

    api --> tools
    commands --> tools
    plugins --> tools
    runtime --> tools

    api --> cli
    commands --> cli
    tools --> cli
    runtime --> cli
    plugins --> cli
    compat --> cli

    api --> mock
    commands --> compat
    tools --> compat
    runtime --> compat
```

---

## 各 Crate 职责详解

### 1. `telemetry` — 遥测与追踪

最底层的 crate，无内部依赖。提供：
- `ClientIdentity`: 客户端身份标识
- `AnthropicRequestProfile`: Anthropic API 请求头配置
- `TelemetrySink` trait: 遥测事件接收器接口
- `SessionTracer`: 会话级追踪器

### 2. `plugins` — 插件系统

管理插件的完整生命周期。提供：
- `PluginManifest`: 插件清单（从 `plugin.json` 加载）
- `PluginManager`: 插件安装/启用/禁用/卸载
- `PluginHooks`: 工具调用钩子（PreToolUse / PostToolUse）
- `PluginTool`: 插件提供的工具定义

### 3. `runtime` — 核心运行时（最重要）

整个系统的心脏，拥有最多的模块。提供：
- **`ConversationRuntime`**: 核心对话循环引擎
- **`Session`**: 会话数据模型和持久化
- **`ConfigLoader`**: 多层级配置加载
- **`PermissionPolicy`**: 权限策略评估
- **`HookRunner`**: 生命周期钩子执行
- 文件操作工具（read/write/edit/glob/grep）
- Bash 命令执行
- MCP 客户端和服务器管理
- OAuth 认证流程
- 会话压缩和 Token 用量追踪

### 4. `api` — API 客户端层

HTTP 通信层，负责与 LLM API 交互。提供：
- `ProviderClient`: 多后端路由（Anthropic / xAI / OpenAI 兼容）
- `MessageRequest` / `MessageResponse`: 请求和响应类型
- `MessageStream`: SSE 流式事件处理
- `ApiError`: 结构化错误（含重试和分类逻辑）
- `PromptCache`: Prompt 缓存管理（Anthropic 专有）

### 5. `commands` — 斜杠命令

REPL 中的斜杠命令系统。提供：
- `SlashCommandSpec`: 命令规格定义
- 40+ 个斜杠命令的处理函数
- Skill 发现和调用
- Agent 和 MCP 信息展示

### 6. `tools` — 工具系统

所有内置工具的实现和管理。提供：
- `GlobalToolRegistry`: 全局工具注册表
- `execute_tool()`: 工具执行入口
- 内置工具：Bash、ReadFile、WriteFile、EditFile、GlobSearch、GrepSearch、WebSearch、WebFetch、Agent、TodoWrite、NotebookEdit 等

### 7. `rusty-claude-cli` — CLI 主入口

最顶层的 crate，编译为 `claw` 二进制文件。提供：
- 命令行参数解析（`parse_args` → `CliAction`）
- `LiveCli`: 运行时上下文管理
- `AnthropicRuntimeClient`: 实现 `ApiClient` trait
- `CliToolExecutor`: 实现 `ToolExecutor` trait
- REPL 交互循环
- 流式输出渲染

### 8. `compat-harness` — 兼容性测试

解析上游 TypeScript 源码，提取命令/工具清单，用于对比验证 Rust 端口的完整性。

### 9. `mock-anthropic-service` — Mock 服务

本地 TCP HTTP mock 服务，模拟 Anthropic API，用于集成测试和确定性验证。

---

## 数据流概览

一次完整的用户交互的数据流向：

```
用户输入 "读取 main.rs 并总结"
    │
    ▼
┌─────────────────┐
│  rusty-claude-cli│  CLI 层：解析输入、管理 REPL
│  (LiveCli)       │
└────────┬────────┘
         │
         ▼
┌─────────────────┐
│    runtime       │  核心层：ConversationRuntime.run_turn()
│ (ConversationRT) │  管理对话循环、权限、钩子
└────────┬────────┘
         │ 构建 ApiRequest
         ▼
┌─────────────────┐
│      api         │  HTTP 层：ProviderClient.stream_message()
│ (ProviderClient) │  发起 SSE 流式请求
└────────┬────────┘
         │ 返回 AssistantEvent 列表
         ▼
┌─────────────────┐
│    runtime       │  核心层：解析工具调用请求
│ (ConversationRT) │  权限检查 → 钩子 → 执行
└────────┬────────┘
         │
         ▼
┌─────────────────┐
│     tools        │  工具层：execute_tool("read_file", ...)
│ (GlobalToolReg)  │  分发到具体工具实现
└────────┬────────┘
         │ 返回文件内容
         ▼
    模型继续处理 → 生成总结文本
         │
         ▼
    终端输出给用户
```
