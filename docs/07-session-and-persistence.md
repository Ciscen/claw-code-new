# 会话与持久化

## 概述

claw 将每次交互会话持久化到磁盘，支持会话恢复、历史查看和自动压缩。这使得用户可以关闭终端后继续之前的对话。

**关键文件**:
- `rust/crates/runtime/src/session.rs` — 会话数据模型
- `rust/crates/runtime/src/compact.rs` — 会话压缩
- `rust/crates/runtime/src/usage.rs` — Token 用量追踪

---

## 会话数据模型

### Session 结构

```rust
pub struct Session {
    pub messages: Vec<ConversationMessage>,  // 完整对话历史
    pub metadata: SessionMetadata,           // 会话元数据
}
```

### ConversationMessage

每条消息包含角色和内容块列表：

```rust
pub struct ConversationMessage {
    pub role: MessageRole,       // user / assistant / tool_result
    pub blocks: Vec<ContentBlock>, // 内容块列表
}
```

### ContentBlock

消息内容的不同类型：

```mermaid
flowchart LR
    subgraph blocks [内容块类型]
        text["Text<br/>纯文本"]
        toolUse["ToolUse<br/>工具调用请求<br/>id + name + input"]
        toolResult["ToolResult<br/>工具执行结果<br/>tool_use_id + output"]
    end
```

---

## 持久化机制

### 存储位置

会话文件存储在当前工作区的 `.claw/sessions/` 目录下：

```
.claw/
└── sessions/
    ├── 2026-04-10_143022_abc123.jsonl    # JSONL 格式
    ├── 2026-04-09_091530_def456.jsonl
    └── ...
```

### JSONL 格式

每个会话文件是一个 JSONL（JSON Lines）文件，每行是一条消息的 JSON 表示：

```jsonl
{"role":"user","blocks":[{"type":"text","text":"读取 main.rs"}]}
{"role":"assistant","blocks":[{"type":"text","text":"我来读取文件..."},{"type":"tool_use","id":"tu_1","name":"read_file","input":"{\"path\":\"main.rs\"}"}]}
{"role":"user","blocks":[{"type":"tool_result","tool_use_id":"tu_1","content":"fn main() {...}","is_error":false}]}
{"role":"assistant","blocks":[{"type":"text","text":"这是一个 Rust 程序的入口..."}]}
```

### 为什么选择 JSONL？

- 每条消息独立一行，追加写入不需要修改已有内容
- 读取时可以逐行解析，不需要一次加载整个文件
- 即使文件截断，已写入的消息不会丢失
- 便于流式写入（每条消息写入后立即 flush）

---

## 会话恢复

### 恢复最近的会话

```bash
# 恢复最近一次会话
claw --resume latest

# 恢复指定会话文件
claw --resume .claw/sessions/2026-04-10_143022_abc123.jsonl

# 恢复会话并执行命令
claw --resume latest /status /diff
```

### 恢复流程

```mermaid
flowchart TD
    input["--resume latest"]
    
    input --> find["查找最近的会话文件<br/>.claw/sessions/ 按修改时间排序"]
    find --> load["加载 JSONL 文件<br/>逐行解析消息"]
    load --> rebuild["重建 Session 对象<br/>恢复完整对话历史"]
    rebuild --> continue["继续对话<br/>模型看到完整历史上下文"]
```

### 会话引用

| 引用方式 | 说明 |
|----------|------|
| `latest` | 最近一次会话 |
| `last` | 同 latest |
| `recent` | 同 latest |
| 文件路径 | 指定具体的 .jsonl 文件 |

---

## 会话压缩 (Compaction)

当对话变得很长时，历史消息会占用大量 token，可能接近上下文窗口限制。压缩机制解决这个问题。

### 自动压缩

```mermaid
flowchart TD
    turn["每轮对话结束"]
    
    turn --> check{"输入 token > 阈值?<br/>默认 100,000"}
    check -->|"否"| skip["跳过压缩"]
    check -->|"是"| compact["执行压缩"]
    
    compact --> keep["保留最近的消息"]
    compact --> summarize["压缩早期消息为摘要"]
    compact --> result["压缩后的 Session<br/>token 数大幅减少"]
```

### 手动压缩

在 REPL 中使用 `/compact` 命令：

```
> /compact
Session compacted: removed 45 messages, estimated tokens reduced from 85,000 to 12,000
```

### 压缩配置

通过环境变量自定义阈值：

```bash
# 设置自动压缩阈值为 80,000 token
export CLAUDE_CODE_AUTO_COMPACT_INPUT_TOKENS=80000
```

---

## Token 用量追踪

### UsageTracker

每轮对话都会记录 token 用量：

```rust
pub struct TokenUsage {
    pub input_tokens: u32,                  // 输入 token 数
    pub output_tokens: u32,                 // 输出 token 数
    pub cache_creation_input_tokens: u32,   // 缓存创建 token 数
    pub cache_read_input_tokens: u32,       // 缓存读取 token 数
}
```

### 费用估算

claw 根据模型的定价信息估算每轮对话的费用：

```
> /cost
Session usage:
  Input tokens:  45,230  ($0.068)
  Output tokens: 12,800  ($0.192)
  Cache read:    30,000  ($0.009)
  Total:         88,030  ($0.269)
```

### 查看用量

| 命令 | 说明 |
|------|------|
| `/cost` | 显示当前会话的累计 token 用量和费用 |
| `/usage` | 同 /cost |
| `/stats` | 显示详细统计信息 |
| `/status` | 包含用量信息的状态概览 |
