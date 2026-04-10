# 多 Provider API 层

## 概述

claw 支持多个 LLM Provider（模型服务提供商），通过统一的 API 层抽象差异。用户可以在不改变使用方式的情况下，切换不同的模型后端。

**关键文件**:
- `rust/crates/api/src/client.rs` — Provider 路由
- `rust/crates/api/src/types.rs` — 请求/响应类型
- `rust/crates/api/src/error.rs` — 错误处理

---

## 支持的 Provider

```mermaid
flowchart LR
    subgraph claw [claw CLI]
        pc["ProviderClient<br/>多后端路由"]
    end
    
    subgraph providers [Provider 后端]
        anthropic["Anthropic<br/>claude-* 模型<br/>Messages API"]
        xai["xAI<br/>grok-* 模型<br/>OpenAI 兼容"]
        openai["OpenAI 兼容<br/>GPT/Qwen/Ollama 等<br/>Chat Completions API"]
    end
    
    pc --> anthropic
    pc --> xai
    pc --> openai
```

| Provider | 协议 | 认证方式 | 模型前缀 |
|----------|------|----------|----------|
| **Anthropic** | Anthropic Messages API | `ANTHROPIC_API_KEY` 或 OAuth | `claude-*` |
| **xAI** | OpenAI 兼容 | `XAI_API_KEY` | `grok-*` |
| **OpenAI 兼容** | Chat Completions | `OPENAI_API_KEY` | `openai/*`, `gpt-*` |
| **DashScope** | OpenAI 兼容 | `DASHSCOPE_API_KEY` | `qwen-*`, `qwen/*` |

---

## Provider 路由逻辑

```mermaid
flowchart TD
    input["输入模型名称"]
    
    input --> resolve["resolve_model_alias()<br/>别名解析"]
    resolve --> detect["detect_provider_kind()<br/>检测 Provider 类型"]
    
    detect --> check1{"以 claude 开头?"}
    check1 -->|是| anthropic["Anthropic"]
    check1 -->|否| check2{"以 grok 开头?"}
    check2 -->|是| xai["xAI"]
    check2 -->|否| check3{"以 qwen 开头?"}
    check3 -->|是| dashscope["DashScope"]
    check3 -->|否| checkEnv{"检查环境变量"}
    
    checkEnv -->|"ANTHROPIC_API_KEY"| anthropic
    checkEnv -->|"OPENAI_API_KEY"| openai["OpenAI 兼容"]
    checkEnv -->|"XAI_API_KEY"| xai
    checkEnv -->|"无凭证"| anthropic
```

### 模型别名

| 别名 | 解析后的模型名 | Provider |
|------|---------------|----------|
| `opus` | `claude-opus-4-6` | Anthropic |
| `sonnet` | `claude-sonnet-4-6` | Anthropic |
| `haiku` | `claude-haiku-4-5-20251213` | Anthropic |
| `grok` | `grok-3` | xAI |
| `grok-mini` | `grok-3-mini` | xAI |

---

## 认证机制

### API Key 认证

最简单的方式，设置环境变量即可：

```bash
export ANTHROPIC_API_KEY="sk-ant-..."  # Anthropic
export OPENAI_API_KEY="sk-..."         # OpenAI 兼容
export XAI_API_KEY="xai-..."           # xAI
export DASHSCOPE_API_KEY="sk-..."      # DashScope
```

### OAuth 认证（仅 Anthropic）

```bash
claw login   # 启动 OAuth 流程，通过浏览器认证
claw logout  # 清除保存的凭证
```

OAuth 流程：
1. 生成 PKCE 挑战码和随机 state
2. 启动本地 HTTP 服务器监听回调（端口 4545）
3. 打开浏览器跳转到 Anthropic 认证页面
4. 用户认证后，浏览器重定向到本地回调
5. 用 code 换取 access_token 和 refresh_token
6. 凭证保存到本地文件

### 凭证优先级

```
1. ANTHROPIC_API_KEY (x-api-key 头)
2. ANTHROPIC_AUTH_TOKEN (Authorization: Bearer 头)
3. OAuth 保存的凭证
4. 回退到报错
```

---

## 请求/响应类型

### MessageRequest

```rust
pub struct MessageRequest {
    pub model: String,                    // 模型名称
    pub max_tokens: u32,                  // 最大输出 token 数
    pub messages: Vec<InputMessage>,      // 消息列表
    pub system: Option<String>,           // 系统提示词
    pub tools: Option<Vec<ToolDefinition>>, // 工具定义列表
    pub tool_choice: Option<ToolChoice>,  // 工具选择策略
    pub stream: bool,                     // 是否流式输出
    pub temperature: Option<f64>,         // 温度参数
    pub reasoning_effort: Option<String>, // 推理力度
    // ...
}
```

### 消息内容块

```mermaid
flowchart LR
    subgraph input [输入内容块]
        text["Text<br/>纯文本"]
        toolUse["ToolUse<br/>工具调用请求"]
        toolResult["ToolResult<br/>工具执行结果"]
    end
    
    subgraph output [输出内容块]
        oText["Text<br/>文本回复"]
        oToolUse["ToolUse<br/>工具调用请求"]
        oThinking["Thinking<br/>思考过程"]
    end
```

---

## SSE 流式传输

claw 使用 Server-Sent Events (SSE) 进行流式传输，实现打字机效果：

```
POST /v1/messages (stream: true)
    ↓
SSE 事件流:
  event: message_start    → 开始
  event: content_block_delta → TextDelta("你")
  event: content_block_delta → TextDelta("好")
  event: content_block_delta → TextDelta("！")
  event: message_stop     → 结束
```

对于 Anthropic 和 OpenAI 兼容协议，SSE 的具体格式不同，但 `ProviderClient` 将它们统一为 `StreamEvent` 枚举。

---

## 错误处理与重试

### ApiError 分类

```mermaid
flowchart TD
    error["ApiError"]
    
    error --> auth["认证错误<br/>MissingCredentials<br/>ExpiredOAuthToken<br/>Auth"]
    error --> context["上下文溢出<br/>ContextWindowExceeded"]
    error --> network["网络错误<br/>Http<br/>InvalidSseFrame"]
    error --> api["API 错误<br/>Api: status, message"]
    error --> retry["重试耗尽<br/>RetriesExhausted"]
    error --> parse["解析错误<br/>Json"]
    
    network -->|"可重试"| retryable["is_retryable() = true"]
    api -->|"429/5xx"| retryable
    auth -->|"不可重试"| notRetryable["is_retryable() = false"]
    context -->|"不可重试"| notRetryable
```

### 重试策略

- 网络错误（连接超时、断开）: 自动重试
- 429 (Rate Limit): 自动重试（含退避）
- 5xx (Server Error): 自动重试
- 401/403 (Auth Error): 不重试
- 上下文溢出: 不重试

### 安全失败分类

`safe_failure_class()` 返回可用于遥测的错误分类标签：

| 分类 | 含义 |
|------|------|
| `provider_auth` | 认证问题 |
| `context_window` | 上下文窗口溢出 |
| `provider_rate_limit` | 速率限制 |
| `provider_error` | API 返回错误 |
| `provider_transport` | 网络传输错误 |
| `runtime_io` | 本地 I/O 错误 |
