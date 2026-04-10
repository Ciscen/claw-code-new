# 插件与 Hook 系统

## 概述

claw 的插件系统允许通过外部模块扩展工具能力和行为控制。Hook 机制则在工具调用的关键节点提供拦截和修改的能力。

**关键文件**:
- `rust/crates/plugins/src/lib.rs` — 插件管理
- `rust/crates/runtime/src/hooks.rs` — 运行时 Hook 执行器
- `rust/crates/plugins/src/hooks.rs` — 插件 Hook 执行器

---

## 插件类型

```mermaid
flowchart LR
    subgraph types [三种插件类型]
        builtin["Builtin<br/>内置插件<br/>随 claw 发布"]
        bundled["Bundled<br/>捆绑插件<br/>存在于项目仓库中"]
        external["External<br/>外部插件<br/>用户从路径安装"]
    end
```

| 类型 | 说明 | 来源 |
|------|------|------|
| **Builtin** | 随 claw 一起编译发布的插件 | claw 源码 |
| **Bundled** | 项目仓库中 `.claude-plugin/` 目录下的插件 | 项目本地 |
| **External** | 用户通过路径手动安装的插件 | 任意路径 |

---

## 插件清单 (plugin.json)

每个插件必须包含一个 `plugin.json` 清单文件，位于 `.claude-plugin/plugin.json`：

```json
{
  "name": "my-plugin",
  "version": "1.0.0",
  "description": "这个插件做了什么",
  "permissions": ["read", "write", "execute"],
  "defaultEnabled": true,
  "hooks": {
    "PreToolUse": ["./scripts/pre-check.sh"],
    "PostToolUse": ["./scripts/post-log.sh"],
    "PostToolUseFailure": ["./scripts/on-failure.sh"]
  },
  "tools": [
    {
      "name": "my_custom_tool",
      "description": "自定义工具描述",
      "inputSchema": {
        "type": "object",
        "properties": {
          "input": { "type": "string" }
        }
      },
      "command": "./tools/run.sh",
      "args": ["--mode", "interactive"],
      "requiredPermission": "workspace-write"
    }
  ],
  "commands": [
    {
      "name": "my-command",
      "description": "自定义斜杠命令",
      "command": "./commands/handle.sh"
    }
  ]
}
```

### 核心字段

| 字段 | 类型 | 说明 |
|------|------|------|
| `name` | string | 插件名称 |
| `version` | string | 版本号 |
| `description` | string | 功能描述 |
| `permissions` | array | 需要的权限（read/write/execute） |
| `defaultEnabled` | bool | 是否默认启用 |
| `hooks` | object | 钩子脚本定义 |
| `tools` | array | 插件提供的工具列表 |
| `commands` | array | 插件提供的斜杠命令 |

---

## 插件生命周期

```mermaid
flowchart TD
    install["安装 Install<br/>/plugin install path"]
    enable["启用 Enable<br/>/plugin enable name"]
    disable["禁用 Disable<br/>/plugin disable name"]
    uninstall["卸载 Uninstall<br/>/plugin uninstall id"]
    list["列表 List<br/>/plugin list"]
    
    install --> enable
    enable --> disable
    disable --> enable
    disable --> uninstall
    install --> list
    enable --> list
```

### 管理命令

| 命令 | 说明 |
|------|------|
| `/plugin list` | 列出所有已安装的插件 |
| `/plugin install <path>` | 从路径安装插件 |
| `/plugin enable <name>` | 启用插件 |
| `/plugin disable <name>` | 禁用插件 |
| `/plugin uninstall <id>` | 卸载插件 |
| `/plugin update <id>` | 更新插件 |

---

## Hook 机制

Hook（钩子）是在工具调用前后执行的拦截点，可以来自两个来源：
1. **插件钩子**: 在 `plugin.json` 的 `hooks` 字段定义
2. **配置文件钩子**: 在 `.claw/settings.json` 的 `hooks` 字段定义

两者在 CLI 启动时合并为统一的 `RuntimeHookConfig`。

### Hook 类型

```mermaid
flowchart LR
    subgraph hookTypes [三种 Hook 类型]
        pre["PreToolUse<br/>工具执行前"]
        post["PostToolUse<br/>工具执行成功后"]
        fail["PostToolUseFailure<br/>工具执行失败后"]
    end
    
    pre -->|"工具执行"| post
    pre -->|"工具失败"| fail
```

| Hook 类型 | 触发时机 | 能做什么 |
|-----------|----------|----------|
| **PreToolUse** | 工具执行前 | 修改输入、取消执行、拒绝执行、覆盖权限 |
| **PostToolUse** | 工具成功执行后 | 记录日志、修改输出、追加信息 |
| **PostToolUseFailure** | 工具执行失败后 | 错误处理、告警、重试建议 |

### Hook 执行协议

Hook 脚本通过标准 I/O 通信：
- **输入**: 通过 stdin 接收 JSON 格式的上下文信息（工具名、输入参数、输出结果等）
- **环境变量**: `TOOL_NAME`、`TOOL_INPUT` 等
- **输出**: 通过 stdout 返回 JSON 格式的决策结果
- **退出码**: `0` = 通过，`2` = 拒绝

### Hook 在对话循环中的位置

```
模型请求调用工具
    │
    ▼
PreToolUse Hook ──→ 可以修改输入 / 取消 / 拒绝 / 覆盖权限
    │
    ▼ (如果通过)
权限检查
    │
    ▼ (如果允许)
工具执行
    │
    ├──成功──→ PostToolUse Hook ──→ 可以追加信息
    │
    └──失败──→ PostToolUseFailure Hook ──→ 可以提供恢复建议
    │
    ▼
结果返回给模型
```

---

## 插件工具执行

插件提供的工具通过子进程执行：

1. 模型请求调用插件工具
2. `PluginTool.execute()` 启动子进程运行指定的 `command`
3. 通过 stdin 传入 JSON 格式的输入参数
4. 读取 stdout 作为工具输出
5. 根据退出码判断成功/失败

```mermaid
sequenceDiagram
    participant Model as 模型
    participant RT as ConversationRuntime
    participant PT as PluginTool
    participant Script as 插件脚本

    Model->>RT: tool_use("my_tool", input)
    RT->>PT: execute(input)
    PT->>Script: 启动子进程<br/>stdin: JSON input
    Script-->>PT: stdout: result text
    PT-->>RT: Ok(result) / Err(error)
    RT-->>Model: tool_result
```
