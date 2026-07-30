#!/bin/bash
#
# pgyer.sh — 打包并上传到蒲公英
#
# 用法：
#   ./pgyer.sh                  # 默认 Debug 包
#   ./pgyer.sh --debug          # Debug 包
#   ./pgyer.sh --release        # Release 包
#   ./pgyer.sh --expert         # 达人包（isExpert=true，可与 --debug/--release 组合）
#

set -euo pipefail

# 切换到项目根目录（scripts/ 的上一级）
cd "$(dirname "$0")/.."

# ──────────────────────────── 配置 ────────────────────────────

WORKSPACE="Pathy.xcworkspace"
SCHEME="Pathy"
ARCHIVE_DIR="./build/archive"
EXPORT_DIR="./build/export"
IPA_DIR="./build/ipa"
PURCHASE_MANAGER="Pathy/Classes/Module/Paywall/Service/SubscriptionManager.swift"

# 蒲公英 API Key（必须配置）
PGYER_API_KEY="${PGYER_API_KEY:-}"

# 导出方式：ad-hoc 用于蒲公英分发
EXPORT_METHOD="ad-hoc"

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

# ──────────────────────────── Build 号管理 ────────────────────────────

get_current_build_number() {
    local current
    current=$(grep -m1 'CURRENT_PROJECT_VERSION' Pathy.xcodeproj/project.pbxproj \
        | sed 's/[^0-9]//g')
    echo "${current:-0}"
}

set_build_number() {
    local build=$1
    xcrun agvtool new-version -all "$build" &>/dev/null
}

# ──────────────────────────── 设置 isExpert ────────────────────────────

set_is_expert() {
    local value=$1  # true 或 false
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
    <string>${EXPORT_METHOD}</string>
    <key>signingStyle</key>
    <string>automatic</string>
    <key>stripSwiftSymbols</key>
    <true/>
    <key>thinning</key>
    <string>&lt;none&gt;</string>
</dict>
</plist>
EOF
}

# ──────────────────────────── 上传到蒲公英 ────────────────────────────

upload_to_pgyer() {
    local ipa_path=$1
    local description=$2

    if [[ -z "$PGYER_API_KEY" ]]; then
        error "未配置蒲公英 API Key，请设置环境变量: export PGYER_API_KEY=你的ApiKey"
    fi

    # 三步上传流程（老的 /apiv2/app/upload 已不再维护，经常 504）：
    # 1. getCOSToken 获取上传凭证  2. 直传腾讯云 COS  3. 轮询 buildInfo 等待解析完成

    info "正在获取蒲公英上传凭证..."

    local token_response
    token_response=$(curl -sS \
        -F "_api_key=${PGYER_API_KEY}" \
        -F "buildType=ipa" \
        -F "buildUpdateDescription=${description}" \
        "https://www.pgyer.com/apiv2/app/getCOSToken")

    local token_code
    token_code=$(echo "$token_response" | python3 -c "import sys,json; print(json.load(sys.stdin).get('code', -1))" 2>/dev/null || echo "-1")
    if [[ "$token_code" != "0" ]]; then
        local token_message
        token_message=$(echo "$token_response" | python3 -c "import sys,json; print(json.load(sys.stdin).get('message','未知错误'))" 2>/dev/null || echo "接口返回异常: $(echo "$token_response" | head -c 200)")
        error "获取上传凭证失败: ${token_message}"
    fi

    local cos_endpoint cos_key cos_signature cos_token
    cos_endpoint=$(echo "$token_response" | python3 -c "import sys,json; print(json.load(sys.stdin)['data']['endpoint'])")
    cos_key=$(echo "$token_response" | python3 -c "import sys,json; print(json.load(sys.stdin)['data']['params']['key'])")
    cos_signature=$(echo "$token_response" | python3 -c "import sys,json; print(json.load(sys.stdin)['data']['params']['signature'])")
    cos_token=$(echo "$token_response" | python3 -c "import sys,json; print(json.load(sys.stdin)['data']['params']['x-cos-security-token'])")

    info "正在上传到蒲公英..."

    local http_status
    http_status=$(curl -sS -o /dev/null -w "%{http_code}" \
        --form-string "key=${cos_key}" \
        --form-string "signature=${cos_signature}" \
        --form-string "x-cos-security-token=${cos_token}" \
        -F "file=@${ipa_path}" \
        "$cos_endpoint")

    if [[ "$http_status" != "204" ]]; then
        error "上传到 COS 失败 (HTTP ${http_status})"
    fi

    info "上传完成，等待蒲公英解析（最长 3 分钟）..."

    local response code
    for _ in $(seq 1 36); do
        sleep 5
        response=$(curl -sS \
            "https://www.pgyer.com/apiv2/app/buildInfo?_api_key=${PGYER_API_KEY}&buildKey=${cos_key}")
        code=$(echo "$response" | python3 -c "import sys,json; print(json.load(sys.stdin).get('code', -1))" 2>/dev/null || echo "-1")
        # 1246/1247: 应用正在解析/处理中，继续等待
        if [[ "$code" != "1246" && "$code" != "1247" ]]; then
            break
        fi
    done

    if [[ "$code" == "0" ]]; then
        local app_name app_version build_version download_url
        app_name=$(echo "$response" | python3 -c "import sys,json; d=json.load(sys.stdin)['data']; print(d.get('buildName',''))" 2>/dev/null)
        app_version=$(echo "$response" | python3 -c "import sys,json; d=json.load(sys.stdin)['data']; print(d.get('buildVersion',''))" 2>/dev/null)
        build_version=$(echo "$response" | python3 -c "import sys,json; d=json.load(sys.stdin)['data']; print(d.get('buildBuildVersion',''))" 2>/dev/null)
        download_url=$(echo "$response" | python3 -c "import sys,json; d=json.load(sys.stdin)['data']; print(d.get('buildShortcutUrl',''))" 2>/dev/null)

        echo ""
        echo -e "${GREEN}════════════════════════════════════════${NC}"
        echo -e "${GREEN}  蒲公英上传成功！${NC}"
        echo -e "${GREEN}  应用: ${app_name}${NC}"
        echo -e "${GREEN}  版本: ${app_version} (${build_version})${NC}"
        if [[ -n "$download_url" ]]; then
            echo -e "${GREEN}  下载: https://www.pgyer.com/${download_url}${NC}"
        fi
        echo -e "${GREEN}════════════════════════════════════════${NC}"
        echo ""
    else
        local message
        message=$(echo "$response" | python3 -c "import sys,json; print(json.load(sys.stdin).get('message','未知错误'))" 2>/dev/null || echo "未知错误")
        error "蒲公英上传失败: ${message}"
    fi
}

# ──────────────────────────── 解析参数 ────────────────────────────

CONFIGURATION="Debug"
SPECIFIED_BUILD=""
IS_EXPERT="false"

for arg in "$@"; do
    case "$arg" in
        --debug)   CONFIGURATION="Debug" ;;
        --release) CONFIGURATION="Release" ;;
        --expert)  IS_EXPERT="true" ;;
        [0-9]*)    SPECIFIED_BUILD="$arg" ;;
        -h|--help)
            echo "用法: ./pgyer.sh [--debug|--release] [--expert] [build号]"
            echo ""
            echo "  --debug       Debug 包（默认）"
            echo "  --release     Release 包"
            echo "  --expert      达人包（isExpert=true，打完自动恢复）"
            echo "  <数字>        指定 build 号（默认自动 +1）"
            echo ""
            echo "环境变量:"
            echo "  PGYER_API_KEY   蒲公英 API Key（必须）"
            exit 0
            ;;
        *)
            error "未知参数: $arg（使用 --help 查看帮助）"
            ;;
    esac
done

# ──────────────────────────── 计算 build 号 ────────────────────────────

CURRENT_BUILD=$(get_current_build_number)
info "当前 build 号: ${CURRENT_BUILD}"

if [[ -n "$SPECIFIED_BUILD" ]]; then
    NEW_BUILD="$SPECIFIED_BUILD"
else
    NEW_BUILD=$((CURRENT_BUILD + 1))
fi

if [[ "$IS_EXPERT" == "true" ]]; then
    BUILD_TYPE="达人包"
else
    BUILD_TYPE="普通包"
fi

echo ""
echo -e "┌─────────────────────────────────────────┐"
echo -e "│  Build #${NEW_BUILD}  →  ${CYAN}${CONFIGURATION}${NC}"
echo -e "│  包类型: ${CYAN}${BUILD_TYPE}${NC}  (isExpert=${IS_EXPERT})"
echo -e "│  上传目标: 蒲公英"
echo -e "└─────────────────────────────────────────┘"
echo ""

if [[ -z "$PGYER_API_KEY" ]]; then
    warn "未配置蒲公英 API Key"
    warn "请设置环境变量: export PGYER_API_KEY=你的ApiKey"
    echo ""
fi

# 确认
read -p "确认打包并上传？(y/N) " confirm
if [[ "$confirm" != "y" && "$confirm" != "Y" ]]; then
    info "已取消"
    exit 0
fi

# ──────────────────────────── 执行 ────────────────────────────

# 1. 更新 build 号
info "正在更新 build 号..."
set_build_number "$NEW_BUILD"

# 达人包：临时打开 isExpert，退出时自动恢复
if [[ "$IS_EXPERT" == "true" ]]; then
    info "正在更新 isExpert..."
    RESET_IS_EXPERT_ON_EXIT=true
    set_is_expert "true"
fi

# 2. 清理构建目录
info "正在清理..."
mkdir -p "$ARCHIVE_DIR" "$EXPORT_DIR" "$IPA_DIR"
rm -rf "${ARCHIVE_DIR}"/*.xcarchive
rm -rf "${EXPORT_DIR}"/*.ipa

# 3. Archive
info "正在 Archive [${CONFIGURATION}]（这需要几分钟）..."
xcrun xcodebuild archive \
    -workspace "$WORKSPACE" \
    -scheme "$SCHEME" \
    -configuration "$CONFIGURATION" \
    -archivePath "${ARCHIVE_DIR}/Pathy.xcarchive" \
    -allowProvisioningUpdates \
    CODE_SIGN_STYLE=Automatic \
    CURRENT_PROJECT_VERSION="$NEW_BUILD" \
    | $PRETTIFY || error "Archive 失败"

success "Archive 完成"

# 4. 导出 IPA
info "正在导出 IPA..."
create_export_options

xcrun xcodebuild -exportArchive \
    -archivePath "${ARCHIVE_DIR}/Pathy.xcarchive" \
    -exportOptionsPlist "${EXPORT_DIR}/ExportOptions.plist" \
    -exportPath "$IPA_DIR" \
    -allowProvisioningUpdates \
    | $PRETTIFY || error "导出 IPA 失败"

# 查找导出的 IPA 文件
IPA_FILE=$(find "$IPA_DIR" -name "*.ipa" -maxdepth 1 | head -1)
if [[ -z "$IPA_FILE" ]]; then
    error "未找到导出的 IPA 文件"
fi

success "IPA 导出完成: ${IPA_FILE}"

# 5. 恢复 isExpert（编译已完成，上传前尽早恢复）
restore_is_expert

# 6. 上传到蒲公英
DESCRIPTION="Build #${NEW_BUILD} ${CONFIGURATION} ${BUILD_TYPE}"
upload_to_pgyer "$IPA_FILE" "$DESCRIPTION"

info "完成！"
