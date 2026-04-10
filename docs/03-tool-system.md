# 工具系统

## 概述

工具系统是 claw 的执行引擎——当模型决定需要读取文件、执行命令或搜索代码时，都通过工具系统来完成。

**关键文件**: `rust/crates/tools/src/lib.rs`

---

## 内置工具清单

| 工具名 | 功能 | 权限要求 | 说明 |
|--------|------|----------|------|
| `bash` | 执行 Bash 命令 | danger-full-access | 在 shell 中执行任意命令 |
| `read_file` | 读取文件 | read-only | 读取指定文件的内容，支持行范围 |
| `write_file` | 写入文件 | workspace-write | 创建或覆盖文件 |
| `edit_file` | 编辑文件 | workspace-write | 基于文本匹配替换来编辑文件 |
| `glob_search` | 文件搜索 | read-only | 按 glob 模式搜索文件路径 |
| `grep_search` | 内容搜索 | read-only | 在文件内容中搜索正则表达式 |
| `web_search` | 网络搜索 | read-only | 搜索网络获取信息 |
| `web_fetch` | 获取网页 | read-only | 获取指定 URL 的内容 |
| `todo_write` | 待办管理 | read-only | 创建和管理待办事项列表 |
| `notebook_edit` | 笔记本编辑 | workspace-write | 编辑 Jupyter Notebook |
| `agent` | 子 Agent | read-only | 启动子 Agent 处理子任务 |

---

## 工具注册架构

```mermaid
flowchart TB
    subgraph builtIn [内置工具]
        mvp["mvp_tool_specs()<br/>返回所有内置工具规格"]
    end

    subgraph pluginTools [插件工具]
        pt["PluginTool<br/>来自 plugin.json 的工具定义"]
    end

    subgraph mcpTools [MCP 运行时工具]
        mcp["RuntimeToolDefinition<br/>来自 MCP 服务器的动态工具"]
    end

    subgraph registry [GlobalToolRegistry]
        gtr["合并所有工具源<br/>冲突检测 + 名称归一化"]
    end

    subgraph output [输出]
        defs["definitions()<br/>→ Vec of ToolDefinition<br/>发送给模型 API"]
        exec["execute_tool()<br/>→ 具体工具执行"]
    end

    mvp --> gtr
    pt --> gtr
    mcp --> gtr

    gtr --> defs
    gtr --> exec
```

### 三层工具来源

1. **内置工具**（`mvp_tool_specs()`）: claw 自带的工具，编译时固定
2. **插件工具**（`PluginTool`）: 通过插件系统注入，运行时从 `plugin.json` 加载
3. **MCP 运行时工具**（`RuntimeToolDefinition`）: 由 MCP 服务器动态提供

### 冲突检测

`GlobalToolRegistry` 在构建时会检测命名冲突：
- 插件工具不能与内置工具同名
- 不同插件之间的工具不能同名
- MCP 工具不能与已有工具同名

---

## 工具执行流程

```mermaid
flowchart TD
    start["模型请求调用工具<br/>ToolUse: name, input_json"]
    
    start --> preHook["Pre-Hook 执行"]
    preHook --> hookCheck{Hook 结果?}
    
    hookCheck -->|取消/拒绝| denied["返回拒绝消息"]
    hookCheck -->|通过| permCheck["权限检查"]
    
    permCheck --> permResult{权限结果?}
    permResult -->|拒绝| denied
    permResult -->|允许| parseInput["解析 JSON 输入"]
    
    parseInput --> dispatch{"工具分发"}
    
    dispatch -->|"内置工具"| builtin["execute_tool()<br/>匹配工具名 → 调用具体实现"]
    dispatch -->|"插件工具"| plugin["PluginTool.execute()<br/>启动子进程执行"]
    dispatch -->|"MCP 工具"| mcpExec["MCP 工具桥<br/>通过 MCP 协议调用"]
    
    builtin --> postHook["Post-Hook 执行"]
    plugin --> postHook
    mcpExec --> postHook
    
    postHook --> result["返回工具结果<br/>追加到 Session"]
    denied --> result
```

### ToolSpec 结构

每个内置工具都有一个 `ToolSpec`：

```rust
pub struct ToolSpec {
    pub name: &'static str,        // 工具名称
    pub description: &'static str, // 功能描述（发送给模型参考）
    pub input_schema: Value,       // JSON Schema 参数定义
    pub required_permission: PermissionMode, // 所需权限级别
}
```

### execute_tool 分发

`execute_tool()` 函数根据工具名称匹配到具体实现：

```rust
match tool_name {
    "bash"        => execute_bash(input),
    "read_file"   => read_file(input),
    "write_file"  => write_file(input),
    "edit_file"   => edit_file(input),
    "glob_search" => glob_search(input),
    "grep_search" => grep_search(input),
    // ...
}
```

---

## 工具别名

为方便使用，支持工具名简写：

| 简写 | 完整名称 |
|------|----------|
| `read` | `read_file` |
| `write` | `write_file` |
| `edit` | `edit_file` |
| `glob` | `glob_search` |
| `grep` | `grep_search` |

通过 `--allowedTools` 参数使用时，简写和全名都可以。

---

## MCP 工具桥接

MCP（Model Context Protocol）允许外部服务器动态注册工具：

1. 配置文件中声明 MCP 服务器连接信息
2. claw 启动时连接 MCP 服务器，获取工具列表
3. 将 MCP 工具包装为 `RuntimeToolDefinition` 注入 `GlobalToolRegistry`
4. 模型调用 MCP 工具时，通过 `McpToolBridge` 转发到 MCP 服务器执行

这使得 claw 可以扩展几乎无限的工具能力，而不需要修改源码。
