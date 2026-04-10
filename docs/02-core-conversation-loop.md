# 核心对话循环

## 概述

对话循环是 claw 最核心的机制，由 `runtime` crate 中的 `ConversationRuntime::run_turn()` 方法实现。它编排了从用户输入到最终响应的完整流程，包括与模型的多轮交互和工具调用。

**关键文件**: `rust/crates/runtime/src/conversation.rs`

---

## 核心抽象

### ApiClient trait

```rust
pub trait ApiClient {
    fn stream(&mut self, request: ApiRequest) -> Result<Vec<AssistantEvent>, RuntimeError>;
}
```

这是与 LLM API 通信的抽象接口。`ConversationRuntime` 不关心底层是 Anthropic、OpenAI 还是本地模型——只要实现了这个 trait 就能工作。

**具体实现**: `AnthropicRuntimeClient`（在 `rusty-claude-cli/src/main.rs` 中）

### ToolExecutor trait

```rust
pub trait ToolExecutor {
    fn execute(&mut self, tool_name: &str, input: &str) -> Result<String, ToolError>;
}
```

工具执行的抽象接口。接收工具名称和 JSON 参数，返回执行结果文本。

**具体实现**: `CliToolExecutor`（在 `rusty-claude-cli/src/main.rs` 中）

### ConversationRuntime

```rust
pub struct ConversationRuntime<C: ApiClient, T: ToolExecutor> {
    session: Session,                // 会话数据（完整对话历史）
    api_client: C,                   // API 客户端
    tool_executor: T,                // 工具执行器
    permission_policy: PermissionPolicy, // 权限策略
    system_prompt: Vec<String>,      // 系统提示词
    max_iterations: usize,           // 最大循环次数（防止无限循环）
    usage_tracker: UsageTracker,     // Token 用量追踪
    hook_runner: HookRunner,         // 钩子执行器
    auto_compaction_input_tokens_threshold: u32, // 自动压缩阈值
    // ...
}
```

泛型设计使得核心循环可以在测试中使用 mock 实现，而在生产中使用真实的 HTTP 客户端。

---

## run_turn 完整流程

### 序列图

```mermaid
sequenceDiagram
    participant User as 用户
    participant CLI as LiveCli
    participant RT as ConversationRuntime
    participant API as ApiClient
    participant Hook as HookRunner
    participant Perm as PermissionPolicy
    participant Tool as ToolExecutor
    participant Session as Session

    User->>CLI: 输入文本
    CLI->>RT: run_turn(text)
    RT->>Session: push_user_text(text)

    loop 工具调用循环
        RT->>API: stream(ApiRequest)
        API-->>RT: Vec of AssistantEvent
        RT->>RT: build_assistant_message()
        RT->>Session: push_message(assistant_msg)

        alt 无工具调用
            RT-->>CLI: TurnSummary
        else 有工具调用
            loop 每个工具调用
                RT->>Hook: run_pre_tool_use_hook()
                Hook-->>RT: HookRunResult

                alt Hook 取消/拒绝
                    RT->>Session: push tool_result(denied)
                else Hook 通过
                    RT->>Perm: authorize(tool, input)
                    alt 权限拒绝
                        RT->>Session: push tool_result(denied)
                    else 权限通过
                        RT->>Tool: execute(tool_name, input)
                        Tool-->>RT: result text
                        RT->>Hook: run_post_tool_use_hook()
                        RT->>Session: push tool_result(result)
                    end
                end
            end
        end
    end

    RT->>RT: maybe_auto_compact()
    RT-->>CLI: TurnSummary
    CLI-->>User: 渲染输出
```

### 分步详解

#### 第 1 步：记录用户输入

```rust
self.session.push_user_text(user_input)?;
```

将用户输入追加到 Session 的消息列表中，角色为 `user`。

#### 第 2 步：进入循环

```rust
loop {
    iterations += 1;
    if iterations > self.max_iterations {
        return Err(RuntimeError::new("exceeded max iterations"));
    }
```

使用无限循环，每次迭代代表一轮 "请求模型 → 处理响应" 的过程。设有最大迭代次数保护。

#### 第 3 步：构建并发送 API 请求

```rust
let request = ApiRequest {
    system_prompt: self.system_prompt.clone(),
    messages: self.session.messages.clone(),
};
let events = self.api_client.stream(request)?;
```

将系统提示词和完整的对话历史打包为 `ApiRequest`，发送给模型。模型返回一系列流式事件。

#### 第 4 步：解析模型响应

```rust
let (assistant_message, usage, prompt_cache_events) = build_assistant_message(events)?;
```

将流式事件解析为结构化的 `ConversationMessage`，提取：
- 文本回复内容
- 工具调用请求（工具名 + JSON 参数）
- Token 用量统计

#### 第 5 步：检查是否有工具调用

```rust
let pending_tool_uses = assistant_message.blocks.iter()
    .filter_map(|block| match block {
        ContentBlock::ToolUse { id, name, input } => Some((id, name, input)),
        _ => None,
    })
    .collect::<Vec<_>>();

if pending_tool_uses.is_empty() {
    break; // 无工具调用，本轮结束
}
```

如果模型只返回了文本（没有请求调用工具），循环结束，返回结果。

#### 第 6 步：逐个执行工具调用

对每个工具调用，经过完整的管线处理：

**6a. Pre-Hook**
```rust
let pre_hook_result = self.run_pre_tool_use_hook(&tool_name, &input);
```
运行预处理钩子。钩子可以：
- 修改工具输入参数
- 取消本次工具调用
- 拒绝工具调用
- 覆盖权限判定

**6b. 权限检查**
```rust
let permission_outcome = self.permission_policy.authorize_with_context(
    &tool_name, &effective_input, &permission_context, prompter
);
```
根据权限策略判断是否允许执行。在交互模式下可能会弹出权限确认提示。

**6c. 执行工具**
```rust
let (output, is_error) = match self.tool_executor.execute(&tool_name, &effective_input) {
    Ok(output) => (output, false),
    Err(error) => (error.to_string(), true),
};
```

**6d. Post-Hook**
```rust
let post_hook_result = self.run_post_tool_use_hook(&tool_name, &input, &output, false);
```
工具执行完成后运行后处理钩子。

**6e. 记录结果**
```rust
let result_message = ConversationMessage::tool_result(tool_use_id, tool_name, output, is_error);
self.session.push_message(result_message)?;
```
将工具执行结果追加到 Session，然后回到循环开头，模型会看到工具结果并继续思考。

#### 第 7 步：自动压缩和返回

```rust
let auto_compaction = self.maybe_auto_compact();
Ok(TurnSummary { assistant_messages, tool_results, iterations, usage, ... })
```

如果 Session 的 token 数超过阈值（默认 100,000），自动执行会话压缩。最后返回 `TurnSummary`。

---

## 关键数据类型

### ApiRequest

```rust
pub struct ApiRequest {
    pub system_prompt: Vec<String>,        // 系统提示词
    pub messages: Vec<ConversationMessage>, // 完整对话历史
}
```

### AssistantEvent

```rust
pub enum AssistantEvent {
    TextDelta(String),       // 文本增量（流式输出的一个片段）
    ToolUse { id, name, input }, // 模型请求调用工具
    Usage(TokenUsage),       // Token 用量统计
    PromptCache(PromptCacheEvent), // Prompt 缓存事件
    MessageStop,             // 消息结束标记
}
```

### TurnSummary

```rust
pub struct TurnSummary {
    pub assistant_messages: Vec<ConversationMessage>, // 本轮所有 assistant 消息
    pub tool_results: Vec<ConversationMessage>,       // 本轮所有工具结果
    pub prompt_cache_events: Vec<PromptCacheEvent>,   // Prompt 缓存事件
    pub iterations: usize,                             // 循环次数
    pub usage: TokenUsage,                             // 累计 Token 用量
    pub auto_compaction: Option<AutoCompactionEvent>,  // 自动压缩信息
}
```

---

## 设计亮点

1. **泛型解耦**: `ConversationRuntime<C, T>` 通过泛型参数将核心循环与具体实现解耦，测试时可以注入 mock
2. **钩子管线**: 每个工具调用都经过 pre-hook → permission → execute → post-hook 的完整管线，提供了灵活的扩展点
3. **自动压缩**: 当对话变得很长时，自动压缩历史消息，避免超出上下文窗口
4. **迭代保护**: `max_iterations` 防止模型陷入无限工具调用循环
5. **权限隔离**: 权限策略在 runtime 层统一执行，工具实现不需要关心权限
