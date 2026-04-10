#!/usr/bin/env bash
# =============================================================================
# Claw Code 一键安装与运行脚本
# =============================================================================
#
# 适用人群：没有 Rust 开发经验的开发者
# 功能概述：自动检测环境 → 安装 Rust 工具链 → 编译项目 → 验证 → 运行
#
# 用法:
#   chmod +x scripts/setup_and_run.sh   # 给脚本添加执行权限（只需执行一次）
#   ./scripts/setup_and_run.sh          # 运行脚本
#
# 可选环境变量:
#   ANTHROPIC_API_KEY="sk-ant-..."      # Anthropic API 密钥（用于实际对话）
#   SKIP_TESTS=1                        # 跳过测试步骤（加快首次体验）
#   RELEASE_BUILD=1                     # 使用 release 模式编译（更快的二进制，更慢的编译）
# =============================================================================

set -euo pipefail

# ---------------------------------------------------------------------------
# 颜色输出工具函数
# 在终端中用不同颜色区分信息类型，方便阅读
# ---------------------------------------------------------------------------
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
NC='\033[0m' # No Color — 重置颜色

info()    { echo -e "${BLUE}[信息]${NC} $*"; }
success() { echo -e "${GREEN}[成功]${NC} $*"; }
warn()    { echo -e "${YELLOW}[警告]${NC} $*"; }
error()   { echo -e "${RED}[错误]${NC} $*"; }
step()    { echo -e "\n${CYAN}==== $* ====${NC}"; }

# ---------------------------------------------------------------------------
# 第 0 步: 确定项目根目录
# ---------------------------------------------------------------------------
# 脚本可能从任意位置被调用，这里自动定位到项目根目录
# dirname + cd 的组合确保无论从哪里执行脚本，都能找到正确路径
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
RUST_DIR="$PROJECT_ROOT/rust"

info "项目根目录: $PROJECT_ROOT"
info "Rust 工作区: $RUST_DIR"

# ---------------------------------------------------------------------------
# 第 1 步: 检测操作系统
# ---------------------------------------------------------------------------
# Rust 的安装方式在不同操作系统上略有差异
# uname -s 返回内核名称：Darwin = macOS, Linux = Linux
step "第 1 步: 检测操作系统"

OS="$(uname -s)"
case "$OS" in
    Darwin)
        info "检测到 macOS 系统"
        ;;
    Linux)
        info "检测到 Linux 系统"
        ;;
    MINGW*|MSYS*|CYGWIN*)
        info "检测到 Windows (Git Bash / MSYS2)"
        warn "Windows 上推荐使用 PowerShell 或 WSL，Git Bash 也可以工作"
        ;;
    *)
        error "不支持的操作系统: $OS"
        exit 1
        ;;
esac

# ---------------------------------------------------------------------------
# 第 2 步: 检测并安装 Git
# ---------------------------------------------------------------------------
# Git 是版本控制工具，也是 Rust 构建过程中需要用到的（获取版本信息）
step "第 2 步: 检测 Git"

if command -v git &>/dev/null; then
    success "Git 已安装: $(git --version)"
else
    error "未找到 Git。请先安装 Git:"
    echo "  macOS:  brew install git  或  xcode-select --install"
    echo "  Ubuntu: sudo apt-get install git"
    echo "  Fedora: sudo dnf install git"
    exit 1
fi

# ---------------------------------------------------------------------------
# 第 3 步: 检测并安装 Rust 工具链
# ---------------------------------------------------------------------------
# Rust 工具链包含:
#   - rustc:  Rust 编译器，将 .rs 源码编译为可执行文件
#   - cargo:  Rust 的包管理器和构建工具（类似 npm/pip/gradle）
#   - rustup: Rust 工具链管理器，用于安装和更新 Rust
#
# rustup.rs 是 Rust 官方推荐的安装方式，会自动安装上述所有工具
step "第 3 步: 检测 Rust 工具链"

if command -v cargo &>/dev/null; then
    success "Rust 已安装: $(rustc --version)"
    info "Cargo 版本: $(cargo --version)"

    # rustup update 用于将 Rust 更新到最新稳定版（可选但推荐）
    if command -v rustup &>/dev/null; then
        info "正在检查 Rust 更新..."
        rustup update stable --no-self-update 2>/dev/null || true
    fi
else
    warn "未找到 Rust 工具链，开始自动安装..."
    echo ""
    info "即将通过 rustup.rs 安装 Rust（官方推荐方式）"
    info "安装过程会下载约 200MB 数据，耗时 1-5 分钟"
    echo ""

    # -y 表示非交互模式，自动接受默认选项
    # --default-toolchain stable 安装最新稳定版
    curl --proto '=https' --tlsv1.2 -sSf https://sh.rustup.rs | sh -s -- -y --default-toolchain stable

    # 安装完成后，需要将 cargo 的路径加入当前 shell 的 PATH
    # $HOME/.cargo/env 文件包含了 PATH 设置
    # shellcheck source=/dev/null
    source "$HOME/.cargo/env"

    if command -v cargo &>/dev/null; then
        success "Rust 安装成功: $(rustc --version)"
    else
        error "Rust 安装似乎未成功，请手动安装: https://rustup.rs"
        exit 1
    fi
fi

# ---------------------------------------------------------------------------
# 第 4 步: 验证项目结构
# ---------------------------------------------------------------------------
# 确保必要的文件和目录存在
step "第 4 步: 验证项目结构"

if [ ! -f "$RUST_DIR/Cargo.toml" ]; then
    error "未找到 $RUST_DIR/Cargo.toml"
    error "请确保已正确克隆项目: git clone https://github.com/ultraworkers/claw-code"
    exit 1
fi

success "项目结构验证通过"
info "Cargo.toml (Rust 项目配置文件，类似 package.json) 存在"

# ---------------------------------------------------------------------------
# 第 5 步: 编译项目
# ---------------------------------------------------------------------------
# cargo build 会:
#   1. 下载所有依赖库（首次构建时，约 100+ 个 crate）
#   2. 编译所有依赖库
#   3. 编译项目的 9 个 crate
#   4. 生成可执行文件 claw
#
# --workspace 表示编译工作区中的所有 crate（而不仅仅是当前目录的）
# 首次编译可能需要 3-10 分钟，后续增量编译通常只需几秒
step "第 5 步: 编译项目"

cd "$RUST_DIR"

if [ "${RELEASE_BUILD:-}" = "1" ]; then
    # Release 模式: 开启优化，生成的二进制运行更快，但编译时间更长
    info "使用 Release 模式编译（含优化，编译较慢）..."
    cargo build --workspace --release
    BINARY="$RUST_DIR/target/release/claw"
else
    # Debug 模式: 不做优化，编译快，但运行稍慢（开发阶段推荐）
    info "使用 Debug 模式编译（无优化，编译较快）..."
    cargo build --workspace
    BINARY="$RUST_DIR/target/debug/claw"
fi

if [ -f "$BINARY" ]; then
    success "编译成功！"
    info "二进制文件位置: $BINARY"
else
    error "编译似乎成功但未找到二进制文件"
    exit 1
fi

# ---------------------------------------------------------------------------
# 第 6 步: 代码格式检查 (cargo fmt)
# ---------------------------------------------------------------------------
# cargo fmt 是 Rust 的代码格式化工具（类似 Prettier / Black）
# --check 模式只检查不修改，如果格式不对会报错
# 这一步验证代码风格是否统一
step "第 6 步: 代码格式检查"

if cargo fmt --check 2>/dev/null; then
    success "代码格式检查通过"
else
    warn "代码格式存在差异（不影响运行，可通过 cargo fmt 自动修复）"
fi

# ---------------------------------------------------------------------------
# 第 7 步: 静态分析 (cargo clippy)
# ---------------------------------------------------------------------------
# Clippy 是 Rust 的 lint 工具（类似 ESLint / pylint）
# 它能在编译阶段发现潜在的 bug、性能问题和不良编码习惯
# -D warnings 表示将所有警告视为错误
step "第 7 步: 静态分析 (Clippy)"

if cargo clippy --workspace --all-targets -- -D warnings 2>/dev/null; then
    success "Clippy 静态分析通过，无警告"
else
    warn "Clippy 发现了一些警告（不影响运行）"
fi

# ---------------------------------------------------------------------------
# 第 8 步: 运行测试 (可选)
# ---------------------------------------------------------------------------
# cargo test 会运行项目中所有的单元测试和集成测试
# 设置 SKIP_TESTS=1 可以跳过此步骤
step "第 8 步: 运行测试"

if [ "${SKIP_TESTS:-}" = "1" ]; then
    info "已跳过测试（设置了 SKIP_TESTS=1）"
else
    info "运行所有测试（设置 SKIP_TESTS=1 可跳过）..."
    if cargo test --workspace 2>&1; then
        success "所有测试通过"
    else
        warn "部分测试未通过（可能是环境差异导致，不一定影响使用）"
    fi
fi

# ---------------------------------------------------------------------------
# 第 9 步: 检查 API 密钥
# ---------------------------------------------------------------------------
# claw 需要 API 密钥才能与大语言模型通信
# 没有密钥仍然可以运行基础命令（如 --help, doctor, status）
step "第 9 步: 检查 API 密钥配置"

if [ -n "${ANTHROPIC_API_KEY:-}" ]; then
    success "检测到 ANTHROPIC_API_KEY 环境变量"
elif [ -n "${OPENAI_API_KEY:-}" ]; then
    success "检测到 OPENAI_API_KEY 环境变量（将使用 OpenAI 兼容模式）"
elif [ -n "${XAI_API_KEY:-}" ]; then
    success "检测到 XAI_API_KEY 环境变量（将使用 xAI/Grok）"
elif [ -n "${DASHSCOPE_API_KEY:-}" ]; then
    success "检测到 DASHSCOPE_API_KEY 环境变量（将使用阿里云 DashScope/Qwen）"
else
    warn "未检测到任何 API 密钥"
    echo ""
    echo "  要使用 Anthropic Claude（推荐）:"
    echo "    export ANTHROPIC_API_KEY=\"sk-ant-...\""
    echo ""
    echo "  要使用 OpenAI 兼容服务（如 OpenRouter）:"
    echo "    export OPENAI_API_KEY=\"sk-...\""
    echo "    export OPENAI_BASE_URL=\"https://openrouter.ai/api/v1\"  # 可选"
    echo ""
    echo "  要使用本地模型（如 Ollama）:"
    echo "    export OPENAI_BASE_URL=\"http://127.0.0.1:11434/v1\""
    echo ""
    echo "  要使用阿里云 Qwen:"
    echo "    export DASHSCOPE_API_KEY=\"sk-...\""
    echo ""
    info "没有 API 密钥也可以运行基础命令（--help, status, doctor 等）"
fi

# ---------------------------------------------------------------------------
# 第 10 步: 运行 claw
# ---------------------------------------------------------------------------
step "第 10 步: 运行 claw"

echo ""
info "显示版本信息..."
"$BINARY" --version
echo ""

info "显示帮助信息..."
"$BINARY" --help 2>/dev/null || true
echo ""

# ---------------------------------------------------------------------------
# 完成！打印使用指南
# ---------------------------------------------------------------------------
step "安装完成"

echo ""
success "Claw Code 安装和验证全部完成！"
echo ""
echo -e "${CYAN}常用命令:${NC}"
echo ""
echo "  # 启动交互式 REPL（对话模式）"
echo "  cd $RUST_DIR && $BINARY"
echo ""
echo "  # 发送一次性 prompt"
echo "  $BINARY prompt \"你好，请介绍一下你自己\""
echo ""
echo "  # 查看状态和健康检查"
echo "  $BINARY status"
echo "  $BINARY doctor"
echo ""
echo "  # 使用不同模型"
echo "  $BINARY --model sonnet prompt \"简要总结这个项目\""
echo "  $BINARY --model haiku prompt \"写一个 hello world\""
echo ""
echo "  # JSON 输出（用于脚本集成）"
echo "  $BINARY --output-format json prompt \"你好\""
echo ""
echo "  # 恢复上次会话"
echo "  $BINARY --resume latest"
echo ""
echo -e "${CYAN}REPL 中的斜杠命令:${NC}"
echo ""
echo "  /help        — 查看所有可用命令"
echo "  /status      — 查看当前会话状态"
echo "  /cost        — 查看 token 用量和费用"
echo "  /model       — 查看或切换模型"
echo "  /doctor      — 运行健康检查"
echo "  /compact     — 压缩会话历史"
echo "  /clear       — 开始新的会话"
echo ""
echo -e "${CYAN}更多信息:${NC}"
echo "  文档: $PROJECT_ROOT/USAGE.md"
echo "  架构: $PROJECT_ROOT/rust/README.md"
echo ""
