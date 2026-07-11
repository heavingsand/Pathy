#!/bin/bash
#
# pgyer.sh — 打包并上传到蒲公英
#
# 用法：
#   ./pgyer.sh                  # 默认 Debug 包
#   ./pgyer.sh --debug          # Debug 包
#   ./pgyer.sh --release        # Release 包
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

    info "正在上传到蒲公英..."

    local response
    response=$(curl -s \
        -F "file=@${ipa_path}" \
        -F "_api_key=${PGYER_API_KEY}" \
        -F "buildUpdateDescription=${description}" \
        "https://www.pgyer.com/apiv2/app/upload")

    local code
    code=$(echo "$response" | python3 -c "import sys,json; print(json.load(sys.stdin).get('code', -1))" 2>/dev/null || echo "-1")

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

for arg in "$@"; do
    case "$arg" in
        --debug)   CONFIGURATION="Debug" ;;
        --release) CONFIGURATION="Release" ;;
        [0-9]*)    SPECIFIED_BUILD="$arg" ;;
        -h|--help)
            echo "用法: ./pgyer.sh [--debug|--release] [build号]"
            echo ""
            echo "  --debug       Debug 包（默认）"
            echo "  --release     Release 包"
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

echo ""
echo -e "┌─────────────────────────────────────────┐"
echo -e "│  Build #${NEW_BUILD}  →  ${CYAN}${CONFIGURATION}${NC}"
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

# 5. 上传到蒲公英
DESCRIPTION="Build #${NEW_BUILD} ${CONFIGURATION}"
upload_to_pgyer "$IPA_FILE" "$DESCRIPTION"

info "完成！"
