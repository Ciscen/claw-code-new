# Rust 基础知识（Android 开发者视角）

> 本文档面向有 Android/Java/Kotlin 开发经验、但没有 Rust 背景的开发者。
> 会用 Android 开发中的概念进行类比，帮助你快速理解 Rust。

---

## 一、为什么是 Rust？

### Rust 相对于 Java/Kotlin 的优势

| 特性 | Java/Kotlin | Rust |
|------|-------------|------|
| **内存管理** | GC（垃圾回收器）自动管理 | 所有权系统，编译期保证，无 GC |
| **空指针** | 运行时 NPE（NullPointerException） | 编译期消除（Option 类型） |
| **线程安全** | 运行时检查（synchronized等） | 编译期保证（Send/Sync trait） |
| **性能** | JVM 字节码 + JIT | 直接编译为机器码，接近 C/C++ |
| **二进制大小** | 需要 JVM/ART 运行时 | 自包含二进制，无运行时依赖 |
| **错误处理** | try-catch 异常 | Result/Option 类型（显式处理） |

### 为什么 claw 选择 Rust

1. **高性能**: 作为 CLI 工具，启动速度和执行效率很重要
2. **单二进制分发**: 编译为一个可执行文件，不需要安装运行时
3. **内存安全**: 处理大量网络和文件 I/O 时，避免内存泄漏
4. **强类型系统**: 复杂的 Plugin/Hook/MCP 系统需要类型安全保障
5. **生态**: reqwest（HTTP）、tokio（异步）、serde（序列化）等成熟的库

---

## 二、开发环境搭建

### 推荐 IDE

| IDE | 推荐度 | Rust 插件 | 说明 |
|-----|--------|-----------|------|
| **VS Code + rust-analyzer** | 强烈推荐 | rust-analyzer 扩展 | 免费、轻量、Rust 社区首选 |
| **RustRover (JetBrains)** | 强烈推荐 | 内置 | JetBrains 出品，类似 Android Studio 的体验 |
| **Cursor** | 推荐 | rust-analyzer 扩展 | AI 增强的代码编辑器（你正在用的） |
| **IntelliJ IDEA + Rust Plugin** | 可用 | Rust 插件 | 如果你已经有 IntelliJ |
| **CLion** | 可用 | 内置 | JetBrains 的 C/C++ IDE，也支持 Rust |

> **对 Android 开发者的建议**: 如果你习惯 Android Studio（基于 IntelliJ），
> **RustRover** 会让你最有亲切感——快捷键、界面布局、调试器都与 Android Studio 类似。
> 如果你更喜欢轻量工具，**VS Code + rust-analyzer** 是 Rust 社区的标准选择。

### 安装 Rust 工具链

```bash
# 安装 rustup（Rust 官方安装器，类似 sdkman 之于 Java）
curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh

# 验证安装
rustc --version   # Rust 编译器（类似 javac）
cargo --version   # 包管理器 + 构建工具（类似 Gradle）
```

### IDE 配置

#### VS Code

```bash
# 安装 rust-analyzer 扩展
# 在 VS Code 扩展市场搜索 "rust-analyzer" 并安装

# 推荐额外安装的扩展：
# - "Even Better TOML"     — Cargo.toml 语法高亮
# - "CodeLLDB"             — 调试器支持
# - "Error Lens"           — 内联显示错误
```

settings.json 推荐配置：
```json
{
    "rust-analyzer.check.command": "clippy",
    "rust-analyzer.cargo.features": "all",
    "rust-analyzer.inlayHints.typeHints.enable": true,
    "rust-analyzer.inlayHints.parameterHints.enable": true
}
```

#### RustRover / IntelliJ

开箱即用，打开 `rust/` 目录即可。调试配置也是自动生成的。

---

## 三、Rust 核心概念（类比 Java/Kotlin）

### 3.1 项目结构

| Rust 概念 | Gradle/Android 对应 | 说明 |
|-----------|---------------------|------|
| **Cargo.toml** | build.gradle | 项目配置和依赖声明 |
| **Cargo.lock** | gradle.lock | 依赖版本锁 |
| **Workspace** | 多模块项目 | 多个 crate 组成的项目 |
| **crate** | module/library | 编译单元（类似一个 Android library module） |
| **src/main.rs** | App 模块的入口 | 二进制 crate 的入口 |
| **src/lib.rs** | library 模块的入口 | 库 crate 的入口 |
| **target/** | build/ | 编译产物目录 |

### 3.2 类型系统

```rust
// Rust struct ≈ Kotlin data class
struct User {
    name: String,
    age: u32,
}

// Kotlin 等价：
// data class User(val name: String, val age: Int)
```

```rust
// Rust enum ≈ Kotlin sealed class（但更强大）
enum Shape {
    Circle { radius: f64 },
    Rectangle { width: f64, height: f64 },
}

// Kotlin 等价：
// sealed class Shape {
//     data class Circle(val radius: Double) : Shape()
//     data class Rectangle(val width: Double, val height: Double) : Shape()
// }
```

```rust
// Rust trait ≈ Kotlin interface
trait Drawable {
    fn draw(&self);
}

impl Drawable for Shape {
    fn draw(&self) { /* ... */ }
}

// Kotlin 等价：
// interface Drawable {
//     fun draw()
// }
```

### 3.3 所有权系统（Rust 最独特的概念）

这是 Rust 与 Java/Kotlin 最大的区别。Java 中所有对象都在堆上，由 GC 管理。Rust 没有 GC，通过"所有权"规则在编译期管理内存。

```rust
fn main() {
    let s1 = String::from("hello"); // s1 拥有这个字符串
    let s2 = s1;                     // 所有权转移给 s2，s1 不再有效！
    // println!("{}", s1);           // 编译错误！s1 已经无效

    // 如果需要保留 s1，使用 clone（深拷贝）
    let s3 = String::from("hello");
    let s4 = s3.clone();            // 深拷贝，s3 仍然有效
    println!("{} {}", s3, s4);       // 正常
}
```

**Android 类比**: 想象 Android 中的 `Bitmap`——一个 Bitmap 对象很大，你不会随便复制它。Rust 的所有权系统就像是把这种"小心管理资源"的思维应用到了所有类型上，并由编译器强制执行。

### 3.4 借用（引用）

```rust
fn print_length(s: &String) {  // &String 是引用（借用），不转移所有权
    println!("长度: {}", s.len());
}

fn main() {
    let s = String::from("hello");
    print_length(&s);  // 借出 s 的引用
    println!("{}", s);  // s 仍然有效
}
```

**Android 类比**: 类似于 Java 中传递对象引用（默认行为），但 Rust 区分了"只读引用"（`&T`）和"可变引用"（`&mut T`），且编译器保证同一时刻只能有一个可变引用。

### 3.5 错误处理

```rust
// Rust 使用 Result 类型，而非 try-catch
fn read_file(path: &str) -> Result<String, std::io::Error> {
    std::fs::read_to_string(path)
}

fn main() {
    match read_file("config.txt") {
        Ok(content) => println!("内容: {}", content),
        Err(error) => println!("错误: {}", error),
    }

    // 简写：? 操作符（类似 Kotlin 的 ?.let{}，但用于 Result）
    // 如果是 Err，立即返回错误；如果是 Ok，取出值
    let content = read_file("config.txt")?;
}
```

**Android 类比**:
- `Result<T, E>` 类似于 Kotlin 的 `runCatching { }.getOrElse { }`
- `?` 操作符类似于 `if (result.isFailure) return result`
- `Option<T>` 类似于 Kotlin 的 `T?`（可空类型）

### 3.6 异步编程

```rust
// Rust 使用 async/await（类似 Kotlin 的协程）
async fn fetch_data(url: &str) -> Result<String, reqwest::Error> {
    let response = reqwest::get(url).await?;
    let body = response.text().await?;
    Ok(body)
}

// 需要 tokio 运行时来执行异步代码（类似 Kotlin 的 CoroutineScope）
#[tokio::main]
async fn main() {
    let data = fetch_data("https://api.example.com").await.unwrap();
}
```

**Android 类比**:
- `async fn` ≈ `suspend fun`
- `.await` ≈ 协程自动挂起
- `tokio::Runtime` ≈ `CoroutineScope(Dispatchers.IO)`

---

## 四、编译与运行

### 编译

```bash
# Debug 编译（快速编译，未优化，类似 Android 的 debug buildType）
cargo build

# Release 编译（慢速编译，已优化，类似 Android 的 release buildType）
cargo build --release

# 编译整个 workspace（类似 ./gradlew assembleDebug 编译所有模块）
cargo build --workspace
```

### 运行

```bash
# 直接运行（编译 + 执行，类似 ./gradlew run）
cargo run

# 运行特定的二进制 crate
cargo run -p rusty-claude-cli -- --help

# 运行编译好的二进制
./target/debug/claw --help
./target/release/claw --help
```

### 测试

```bash
# 运行所有测试（类似 ./gradlew test）
cargo test --workspace

# 运行特定 crate 的测试
cargo test -p runtime

# 运行名称匹配的测试
cargo test test_name_pattern

# 显示测试输出
cargo test -- --nocapture
```

### 代码质量工具

```bash
# 格式化（类似 ktlint/spotless）
cargo fmt           # 格式化代码
cargo fmt --check   # 只检查不修改

# 静态分析（类似 Android Lint / detekt）
cargo clippy --workspace --all-targets -- -D warnings

# 文档生成（类似 Javadoc / KDoc）
cargo doc --open
```

---

## 五、调试

### 命令行调试

```bash
# 使用 RUST_LOG 环境变量控制日志级别（类似 Android 的 Log.d/i/w/e）
RUST_LOG=debug cargo run -p rusty-claude-cli -- prompt "hello"

# 使用 RUST_BACKTRACE 查看错误堆栈（类似 Java 的 stacktrace）
RUST_BACKTRACE=1 cargo run -p rusty-claude-cli -- prompt "hello"

# 完整的堆栈跟踪
RUST_BACKTRACE=full cargo run -p rusty-claude-cli -- prompt "hello"
```

### IDE 调试

#### VS Code (CodeLLDB)

1. 安装 "CodeLLDB" 扩展
2. 创建 `.vscode/launch.json`：

```json
{
    "version": "0.2.0",
    "configurations": [
        {
            "type": "lldb",
            "request": "launch",
            "name": "Debug claw",
            "cargo": {
                "args": ["build", "-p", "rusty-claude-cli"],
                "filter": {
                    "name": "claw",
                    "kind": "bin"
                }
            },
            "args": ["prompt", "hello"],
            "env": {
                "ANTHROPIC_API_KEY": "sk-ant-...",
                "RUST_BACKTRACE": "1"
            },
            "cwd": "${workspaceFolder}/rust"
        }
    ]
}
```

3. 在代码中设置断点，按 F5 开始调试

#### RustRover

1. 打开 `rust/` 目录
2. 在代码中点击行号旁边设置断点
3. 右键 `main.rs` → "Debug 'claw'"
4. 在 "Run Configuration" 中设置命令行参数和环境变量

> **提示**: RustRover 的调试体验与 Android Studio 几乎一样——
> 变量查看、表达式求值、步进/步过/步出都在预期位置。

---

## 六、Cargo.toml 详解（对标 build.gradle）

```toml
# 这是 Cargo.toml，类似 Android 的 build.gradle

[package]
name = "rusty-claude-cli"      # 包名（类似 applicationId）
version = "0.1.0"               # 版本号（类似 versionName）
edition = "2021"                 # Rust 版本（类似 compileSdk）

[[bin]]
name = "claw"                   # 二进制产物名称
path = "src/main.rs"            # 入口文件

[dependencies]                   # 依赖（类似 dependencies { ... }）
serde = { version = "1", features = ["derive"] }
serde_json = "1"
tokio = { version = "1", features = ["full"] }
reqwest = { version = "0.12", features = ["json", "rustls-tls"] }

# 路径依赖（类似 implementation project(":runtime")）
runtime = { path = "../runtime" }
api = { path = "../api" }

[dev-dependencies]               # 测试依赖（类似 testImplementation）
mock-anthropic-service = { path = "../mock-anthropic-service" }

[workspace]                      # Workspace 配置（类似 settings.gradle）
members = ["crates/*"]           # 包含的子模块

[workspace.dependencies]         # 共享依赖版本（类似 Version Catalog）
serde_json = "1"
```

---

## 七、常见 Rust 语法速查

### 变量声明

```rust
let x = 5;           // 不可变（类似 Kotlin 的 val）
let mut y = 10;       // 可变（类似 Kotlin 的 var）
let z: i32 = 42;      // 显式类型标注
```

### 模式匹配

```rust
// match ≈ Kotlin 的 when
match value {
    1 => println!("one"),
    2 | 3 => println!("two or three"),
    4..=10 => println!("four to ten"),
    _ => println!("other"),  // _ = 通配符（类似 else）
}

// if let = 简化的 match（只处理一种情况）
if let Some(value) = optional_value {
    println!("有值: {}", value);
}
```

### 闭包

```rust
// Rust 闭包 ≈ Kotlin lambda
let add = |a, b| a + b;
let result = add(1, 2);

// 类似 Kotlin 的 list.map { it * 2 }
let doubled: Vec<i32> = vec![1, 2, 3].iter().map(|x| x * 2).collect();
```

### 常用宏

```rust
println!("Hello, {}!", name);    // 格式化输出（类似 Log.d）
format!("value = {}", x);        // 格式化字符串（类似 String.format）
vec![1, 2, 3];                   // 创建 Vec（类似 listOf()）
todo!();                         // 占位符（编译通过但运行时 panic）
unreachable!();                  // 标记不可达代码
assert_eq!(a, b);                // 断言相等（测试用）
```

### 常用类型映射

| Kotlin/Java | Rust | 说明 |
|-------------|------|------|
| `Int` | `i32` | 32 位有符号整数 |
| `Long` | `i64` | 64 位有符号整数 |
| `Float` | `f32` | 32 位浮点数 |
| `Double` | `f64` | 64 位浮点数 |
| `Boolean` | `bool` | 布尔值 |
| `String` | `String` | 拥有的字符串 |
| `String` (参数) | `&str` | 字符串引用 |
| `List<T>` | `Vec<T>` | 动态数组 |
| `Map<K, V>` | `HashMap<K, V>` / `BTreeMap<K, V>` | 哈希/有序映射 |
| `Set<T>` | `HashSet<T>` / `BTreeSet<T>` | 哈希/有序集合 |
| `T?` | `Option<T>` | 可空类型 |
| `Result<T>` (runCatching) | `Result<T, E>` | 可能失败的操作 |
| `Any` | `dyn Any` | 动态类型 |
| `Unit` | `()` | 空类型 |

---

## 八、学习资源

| 资源 | 链接 | 说明 |
|------|------|------|
| **The Rust Book** | https://doc.rust-lang.org/book/ | 官方教程（必读） |
| **Rust By Example** | https://doc.rust-lang.org/rust-by-example/ | 通过示例学习 |
| **Rustlings** | https://github.com/rust-lang/rustlings | 互动练习题 |
| **Crates.io** | https://crates.io/ | Rust 包注册表（类似 Maven Central） |
| **docs.rs** | https://docs.rs/ | 所有 crate 的文档（类似 Javadoc） |
| **Rust Playground** | https://play.rust-lang.org/ | 在线运行 Rust 代码 |

### 给 Android 开发者的学习路径建议

1. **第一周**: 读 The Rust Book 前 6 章（所有权是核心）
2. **第二周**: 做 Rustlings 练习巩固
3. **第三周**: 阅读 claw 的 `runtime/src/conversation.rs`（核心循环，代码不长）
4. **第四周**: 尝试修改一个小功能（如添加一个新的斜杠命令）
