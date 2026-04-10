# 术语表

## 项目术语

| 术语 | 英文 | 说明 |
|------|------|------|
| **Claw** | Claw | 项目名称，也是编译产物的二进制名称 |
| **Crate** | Crate | Rust 中的包/库单元，类似于 npm 的 package |
| **Workspace** | Workspace | Cargo Workspace，多个 crate 组成的项目集合 |
| **REPL** | Read-Eval-Print Loop | 交互式命令行循环，逐行读取、执行、输出 |
| **Agent** | Agent | 智能体，能够自主调用工具完成任务的 AI 系统 |
| **子 Agent** | Sub-Agent | 由主 Agent 启动的辅助 Agent，处理子任务 |

## 架构术语

| 术语 | 英文 | 说明 |
|------|------|------|
| **ConversationRuntime** | — | 核心对话循环引擎，编排模型调用和工具执行 |
| **ProviderClient** | — | 多后端 API 客户端，根据模型名路由到不同 Provider |
| **GlobalToolRegistry** | — | 全局工具注册表，合并内置、插件和 MCP 工具 |
| **CliAction** | — | CLI 动作枚举，命令行参数解析的中间表示 |
| **LiveCli** | — | CLI 运行上下文，持有一次 CLI 会话的全部状态 |
| **BuiltRuntime** | — | 已组装的运行时，包含对话引擎、插件和 MCP 状态 |
| **AnthropicRuntimeClient** | — | 实现 ApiClient trait 的具体客户端 |
| **CliToolExecutor** | — | 实现 ToolExecutor trait 的工具执行器 |

## API 术语

| 术语 | 英文 | 说明 |
|------|------|------|
| **SSE** | Server-Sent Events | 服务器推送事件协议，用于流式传输模型响应 |
| **Token** | Token | 文本的最小处理单元，模型按 token 计费 |
| **Context Window** | Context Window | 上下文窗口，模型一次能处理的最大 token 数 |
| **Prompt Cache** | Prompt Cache | 提示词缓存，Anthropic 特有的优化机制 |
| **API Key** | API Key | API 密钥，用于认证 API 请求 |
| **OAuth** | OAuth | 开放授权协议，用于 Anthropic 的浏览器登录认证 |
| **Bearer Token** | Bearer Token | OAuth 认证产生的访问令牌 |
| **PKCE** | Proof Key for Code Exchange | OAuth 安全扩展，防止授权码拦截攻击 |

## 工具术语

| 术语 | 英文 | 说明 |
|------|------|------|
| **Tool Use** | Tool Use | 模型请求调用工具的行为 |
| **Tool Result** | Tool Result | 工具执行完成后返回给模型的结果 |
| **Tool Definition** | Tool Definition | 工具的 JSON Schema 定义，发送给模型参考 |
| **ToolSpec** | Tool Specification | 内置工具的静态规格（名称、描述、Schema、权限） |
| **Slash Command** | Slash Command | 斜杠命令，REPL 中以 / 开头的命令 |

## 插件术语

| 术语 | 英文 | 说明 |
|------|------|------|
| **Plugin Manifest** | Plugin Manifest | 插件清单文件（plugin.json），声明插件的元数据 |
| **Hook** | Hook | 钩子，在工具调用前后执行的拦截脚本 |
| **PreToolUse** | — | 工具执行前钩子 |
| **PostToolUse** | — | 工具执行成功后钩子 |
| **PostToolUseFailure** | — | 工具执行失败后钩子 |
| **Builtin Plugin** | Built-in Plugin | 内置插件，随 claw 一起编译发布 |
| **Bundled Plugin** | Bundled Plugin | 捆绑插件，存在于项目仓库中 |
| **External Plugin** | External Plugin | 外部插件，用户从路径安装 |

## MCP 术语

| 术语 | 英文 | 说明 |
|------|------|------|
| **MCP** | Model Context Protocol | 模型上下文协议，标准化的 AI 工具扩展协议 |
| **MCP Server** | MCP Server | MCP 服务器，提供工具和资源的外部进程 |
| **MCP Tool** | MCP Tool | 通过 MCP 协议暴露的工具 |
| **stdio Transport** | — | 通过子进程的标准输入/输出进行 MCP 通信 |
| **MCP Tool Bridge** | — | MCP 工具桥，将 MCP 工具包装为 claw 内部工具 |

## 运行时术语

| 术语 | 英文 | 说明 |
|------|------|------|
| **Session** | Session | 会话，包含完整的对话历史 |
| **Compaction** | Compaction | 会话压缩，减少历史消息的 token 占用 |
| **Permission Mode** | Permission Mode | 权限模式（read-only/workspace-write/danger-full-access） |
| **Permission Policy** | Permission Policy | 权限策略，决定是否允许工具执行 |
| **Config Loader** | Config Loader | 配置加载器，按层级合并多个配置文件 |
| **System Prompt** | System Prompt | 系统提示词，由 CLAUDE.md 等文件组装而成 |
| **CLAUDE.md** | — | 项目级指令文件，为模型提供项目上下文 |
| **Usage Tracker** | Usage Tracker | 用量追踪器，记录 token 消耗和费用 |

## Rust 术语（给 Rust 新手）

| 术语 | 说明 |
|------|------|
| **Cargo** | Rust 的包管理器和构建工具（类似 npm / pip / gradle） |
| **Cargo.toml** | 项目配置文件（类似 package.json） |
| **Cargo.lock** | 依赖版本锁文件（类似 package-lock.json） |
| **trait** | Rust 的接口/协议（类似 Java 的 interface 或 Go 的 interface） |
| **enum** | 枚举类型（Rust 的 enum 比其他语言更强大，每个变体可携带数据） |
| **struct** | 结构体（类似其他语言的 class，但没有继承） |
| **impl** | 为 struct 或 trait 提供方法实现 |
| **mod** | 模块，Rust 的代码组织单元 |
| **pub** | 公开可见性标记，允许外部访问 |
| **Result\<T, E\>** | 结果类型，Ok(T) 表示成功，Err(E) 表示失败 |
| **Option\<T\>** | 可选类型，Some(T) 表示有值，None 表示无值 |
| **Arc\<Mutex\<T\>\>** | 线程安全的共享可变引用（Arc = 原子引用计数，Mutex = 互斥锁） |
| **Vec\<T\>** | 动态数组（类似 Java 的 ArrayList） |
| **String / &str** | 拥有的字符串 / 字符串引用（借用） |
| **clone()** | 深拷贝一个值 |
| **#[derive(...)]** | 自动生成 trait 实现（如 Debug、Clone、Serialize） |
| **#[cfg(test)]** | 条件编译标记，仅在测试模式下编译 |
| **cargo build** | 编译项目 |
| **cargo test** | 运行测试 |
| **cargo fmt** | 格式化代码 |
| **cargo clippy** | 静态分析（lint） |
