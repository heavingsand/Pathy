#!/bin/bash
#
# upload.sh — 打包并上传到 App Store Connect TestFlight
#
# 规则：
#   每次执行连续打两个包：
#     1. 商店审核包（奇数 build 号，isExpert = false）
#     2. 达人包    （偶数 build 号，isExpert = true）
#
# 用法：
#   ./upload.sh              # 自动递增 build 号
#   ./upload.sh 41           # 指定商店包 build 号（必须为奇数，达人包自动 +1）
#   ./upload.sh --single --store 41   # 只打商店包
#   ./upload.sh --single --expert 42  # 只打达人包
#

set -euo pipefail

# 切换到项目根目录（scripts/ 的上一级）
cd "$(dirname "$0")/.."

# ──────────────────────────── 配置 ────────────────────────────

WORKSPACE="Pathy.xcworkspace"
SCHEME="Pathy"
BUNDLE_ID="com.pointone.bud.pathy"
ARCHIVE_DIR="./build/archive"
EXPORT_DIR="./build/export"
PURCHASE_MANAGER="Pathy/Classes/Module/Paywall/Service/SubscriptionManager.swift"

# App Store Connect API Key（按需修改路径）
API_KEY_ID="${ASC_API_KEY_ID:-}"
API_ISSUER_ID="${ASC_API_ISSUER_ID:-}"
API_KEY_PATH="${ASC_API_KEY_PATH:-$(pwd)/AuthKey_ZBLBJCWJGX.p8}"

# ──────────────────────────── 颜色输出 ────────────────────────────

RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
CYAN='\033[0;36m'
NC='\033[0m'

# 检测 xcpretty 是否可用，不可用则用 cat 替代
if command -v xcpretty &>/dev/null; then
    PRETTIFY="xcpretty"
else
    PRETTIFY="cat"
fi

info()    { echo -e "${CYAN}[INFO]${NC} $1"; }
success() { echo -e "${GREEN}[OK]${NC} $1"; }
warn()    { echo -e "${YELLOW}[WARN]${NC} $1"; }
error()   { echo -e "${RED}[ERROR]${NC} $1"; exit 1; }

# ──────────────────────────── 获取当前 build 号 ────────────────────────────

get_current_build_number() {
    local current
    current=$(grep -m1 'CURRENT_PROJECT_VERSION' Pathy.xcodeproj/project.pbxproj \
        | sed 's/[^0-9]//g')
    echo "${current:-0}"
}

# ──────────────────────────── 设置 build 号到 pbxproj ────────────────────────────

set_build_number() {
    local new_build=$1
    # 替换所有 CURRENT_PROJECT_VERSION
    sed -i '' "s/CURRENT_PROJECT_VERSION = [0-9]*;/CURRENT_PROJECT_VERSION = ${new_build};/g" \
        Pathy.xcodeproj/project.pbxproj
    success "Build 号已更新为 ${new_build}"
}

# ──────────────────────────── 设置 isExpert ────────────────────────────

set_is_expert() {
    local value=$1  # true 或 false
    sed -i '' "s/var isExpert: Bool {/var isExpert: Bool {/" "$PURCHASE_MANAGER"
    # 替换 isExpert 计算属性的返回值
    sed -i '' '/var isExpert: Bool {/{n;s/.*true.*/\t\t'"$value"'/;s/.*false.*/\t\t'"$value"'/;}' \
        "$PURCHASE_MANAGER"
    success "isExpert 已设置为 ${value}"
}

# 达人包打包失败或被中断时，也要恢复源码开关
RESET_IS_EXPERT_ON_EXIT=false

restore_is_expert() {
    if [[ "$RESET_IS_EXPERT_ON_EXIT" == "true" ]]; then
        RESET_IS_EXPERT_ON_EXIT=false
        warn "正在恢复 isExpert 为 false（避免误提交到 git）..."
        set_is_expert "false"
    fi
}

trap restore_is_expert EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

# ──────────────────────────── 创建 ExportOptions.plist ────────────────────────────

create_export_options() {
    cat > "${EXPORT_DIR}/ExportOptions.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>method</key>
    <string>app-store-connect</string>
    <key>destination</key>
    <string>upload</string>
    <key>signingStyle</key>
    <string>automatic</string>
    <key>uploadSymbols</key>
    <true/>
</dict>
</plist>
EOF
}

# ──────────────────────────── Archive + 上传 ────────────────────────────

archive_and_upload() {
    local build_number=$1
    local build_type=$2
    local is_expert=$3

    echo ""
    echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo -e "${CYAN}  开始打包: Build #${build_number} — ${build_type}${NC}"
    echo -e "${CYAN}  isExpert = ${is_expert}${NC}"
    echo -e "${CYAN}━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━${NC}"
    echo ""

    # 更新 build 号
    info "正在更新 build 号..."
    set_build_number "$build_number"

    # 更新 isExpert
    info "正在更新 isExpert..."
    if [[ "$is_expert" == "true" ]]; then
        RESET_IS_EXPERT_ON_EXIT=true
    fi
    set_is_expert "$is_expert"

    # 清理构建目录
    info "正在清理..."
    mkdir -p "$ARCHIVE_DIR" "$EXPORT_DIR"
    rm -rf "${ARCHIVE_DIR}"/*.xcarchive

    # Archive
    info "正在 Archive（这需要几分钟）..."
    xcrun xcodebuild archive \
        -workspace "$WORKSPACE" \
        -scheme "$SCHEME" \
        -configuration Release \
        -archivePath "${ARCHIVE_DIR}/Pathy.xcarchive" \
        -allowProvisioningUpdates \
        CODE_SIGN_STYLE=Automatic \
        CURRENT_PROJECT_VERSION="$build_number" \
        | $PRETTIFY || error "Archive 失败 (Build #${build_number})"

    success "Archive 完成 (Build #${build_number})"

    # 导出 & 上传
    info "正在上传到 App Store Connect..."
    create_export_options

    local -a UPLOAD_ARGS=(
        -exportArchive
        -archivePath "${ARCHIVE_DIR}/Pathy.xcarchive"
        -exportOptionsPlist "${EXPORT_DIR}/ExportOptions.plist"
        -exportPath "$EXPORT_DIR"
        -allowProvisioningUpdates
    )

    # 如果配置了 API Key，使用 API Key 认证
    if [[ -n "$API_KEY_ID" && -n "$API_ISSUER_ID" && -f "$API_KEY_PATH" ]]; then
        UPLOAD_ARGS+=(
            -authenticationKeyID "$API_KEY_ID"
            -authenticationKeyIssuerID "$API_ISSUER_ID"
            -authenticationKeyPath "$API_KEY_PATH"
        )
        info "使用 API Key 认证"
    else
        warn "未配置 ASC API Key，将使用 Xcode 已登录的 Apple ID"
    fi

    xcrun xcodebuild "${UPLOAD_ARGS[@]}" \
        | $PRETTIFY || error "上传失败 (Build #${build_number})"

    success "上传完成 (Build #${build_number} — ${build_type})"
}

# ──────────────────────────── 解析参数 ────────────────────────────

SPECIFIED_BUILD=""
SINGLE_MODE=false
SINGLE_TYPE=""

for arg in "$@"; do
    case "$arg" in
        --single)
            SINGLE_MODE=true
            ;;
        --store)
            [[ -z "$SINGLE_TYPE" || "$SINGLE_TYPE" == "store" ]] \
                || error "--store 与 --expert 不能同时使用"
            SINGLE_TYPE="store"
            ;;
        --expert)
            [[ -z "$SINGLE_TYPE" || "$SINGLE_TYPE" == "expert" ]] \
                || error "--store 与 --expert 不能同时使用"
            SINGLE_TYPE="expert"
            ;;
        -h|--help)
            echo "用法:"
            echo "  ./upload.sh [商店包build号]"
            echo "  ./upload.sh --single --store [build号]"
            echo "  ./upload.sh --single --expert [build号]"
            echo ""
            echo "  默认模式              连续打商店包和达人包"
            echo "  --single --store      只打商店包（isExpert=false，build 号为奇数）"
            echo "  --single --expert     只打达人包（isExpert=true，build 号为偶数）"
            echo ""
            echo "build 号可省略，脚本会按包类型自动取下一个奇数或偶数。"
            exit 0
            ;;
        *)
            if [[ "$arg" =~ ^[0-9]+$ ]]; then
                [[ -z "$SPECIFIED_BUILD" ]] || error "只能指定一个 build 号"
                SPECIFIED_BUILD="$arg"
            else
                error "未知参数: $arg（使用 --help 查看帮助）"
            fi
            ;;
    esac
done

if [[ "$SINGLE_MODE" == "true" && -z "$SINGLE_TYPE" ]]; then
    error "--single 必须同时指定 --store 或 --expert"
fi

if [[ "$SINGLE_MODE" == "false" && -n "$SINGLE_TYPE" ]]; then
    error "--store/--expert 必须与 --single 一起使用"
fi

# ──────────────────────────── 计算 build 号 ────────────────────────────

CURRENT_BUILD=$(get_current_build_number)
info "当前 build 号: ${CURRENT_BUILD}"

if [[ "$SINGLE_MODE" == "true" ]]; then
    if [[ "$SINGLE_TYPE" == "expert" ]]; then
        SINGLE_BUILD_TYPE="达人包"
        SINGLE_IS_EXPERT="true"
        REQUIRED_PARITY=0
    else
        SINGLE_BUILD_TYPE="商店审核包"
        SINGLE_IS_EXPERT="false"
        REQUIRED_PARITY=1
    fi

    if [[ -n "$SPECIFIED_BUILD" ]]; then
        SINGLE_BUILD="$SPECIFIED_BUILD"
        if (( SINGLE_BUILD % 2 != REQUIRED_PARITY )); then
            error "${SINGLE_BUILD_TYPE} build 号奇偶性错误，你输入了 ${SINGLE_BUILD}"
        fi
    else
        SINGLE_BUILD=$((CURRENT_BUILD + 1))
        if (( SINGLE_BUILD % 2 != REQUIRED_PARITY )); then
            SINGLE_BUILD=$((SINGLE_BUILD + 1))
        fi
    fi
else
    if [[ -n "$SPECIFIED_BUILD" ]]; then
        STORE_BUILD="$SPECIFIED_BUILD"
        if (( STORE_BUILD % 2 == 0 )); then
            error "指定的 build 号必须为奇数（商店包），你输入了 ${STORE_BUILD}"
        fi
    else
        # 计算下一个奇数
        STORE_BUILD=$((CURRENT_BUILD + 1))
        if (( STORE_BUILD % 2 == 0 )); then
            STORE_BUILD=$((STORE_BUILD + 1))
        fi
    fi

    EXPERT_BUILD=$((STORE_BUILD + 1))
fi

echo ""
if [[ "$SINGLE_MODE" == "true" ]]; then
    echo -e "┌─────────────────────────────────────────┐"
    echo -e "│  Build #${SINGLE_BUILD}  →  ${CYAN}${SINGLE_BUILD_TYPE}${NC}  (isExpert=${SINGLE_IS_EXPERT})"
    echo -e "└─────────────────────────────────────────┘"
else
    echo -e "┌─────────────────────────────────────────┐"
    echo -e "│  第 1 步: Build #${STORE_BUILD}  →  ${CYAN}商店审核包${NC}  (isExpert=false)"
    echo -e "│  第 2 步: Build #${EXPERT_BUILD}  →  ${CYAN}达人包${NC}      (isExpert=true)"
    echo -e "└─────────────────────────────────────────┘"
fi
echo ""

# 提示 API Key 配置
if [[ -z "$API_KEY_ID" || -z "$API_ISSUER_ID" || ! -f "$API_KEY_PATH" ]]; then
    warn "未配置 ASC API Key，将使用 Xcode 已登录的 Apple ID"
    warn "如需 API Key 认证，请设置环境变量:"
    warn "  export ASC_API_KEY_ID=你的KeyID"
    warn "  export ASC_API_ISSUER_ID=你的IssuerID"
    warn "  export ASC_API_KEY_PATH=/path/to/AuthKey.p8"
    echo ""
fi

# 确认
if [[ "$SINGLE_MODE" == "true" ]]; then
    CONFIRM_PROMPT="确认只打 ${SINGLE_BUILD_TYPE}（Build #${SINGLE_BUILD}, isExpert=${SINGLE_IS_EXPERT}）？(y/N) "
else
    CONFIRM_PROMPT="确认连续打两个包？(y/N) "
fi
read -p "$CONFIRM_PROMPT" confirm
if [[ "$confirm" != "y" && "$confirm" != "Y" ]]; then
    info "已取消"
    exit 0
fi

# ──────────────────────────── 执行 ────────────────────────────

if [[ "$SINGLE_MODE" == "true" ]]; then
    archive_and_upload "$SINGLE_BUILD" "$SINGLE_BUILD_TYPE" "$SINGLE_IS_EXPERT"
else
    # 第 1 步：商店审核包（奇数）
    archive_and_upload "$STORE_BUILD" "商店审核包" "false"

    # 第 2 步：达人包（偶数）
    archive_and_upload "$EXPERT_BUILD" "达人包" "true"
fi

restore_is_expert

# 完成
echo ""
echo -e "${GREEN}════════════════════════════════════════════${NC}"
if [[ "$SINGLE_MODE" == "true" ]]; then
    echo -e "${GREEN}  单包上传成功！${NC}"
    echo -e "${GREEN}  Build #${SINGLE_BUILD} — ${SINGLE_BUILD_TYPE} (isExpert=${SINGLE_IS_EXPERT})${NC}"
else
    echo -e "${GREEN}  两个包全部上传成功！${NC}"
    echo -e "${GREEN}  Build #${STORE_BUILD} — 商店审核包${NC}"
    echo -e "${GREEN}  Build #${EXPERT_BUILD} — 达人包${NC}"
fi
echo -e "${GREEN}════════════════════════════════════════════${NC}"
echo ""
info "请前往 App Store Connect 查看 TestFlight 构建状态"
