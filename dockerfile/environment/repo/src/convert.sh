#!/bin/bash

set -e

VERSION="1.0.0"
SCRIPT_NAME=$(basename "$0")
DATE=$(date +%Y%m%d)
TIME=$(date +"%Y-%m-%d %H:%M:%S")
BACKUP_DIR="./backup/${DATE}"
TARGET_DIR="."
SUCCESS_COUNT=0
FAILURE_COUNT=0
LOG_FILE="./convert_${DATE}.log"

log() {
    local level="$1"
    local message="$2"
    echo "[$(date +"%Y-%m-%d %H:%M:%S")] [$level] $message" | tee -a "$LOG_FILE"
}

print_usage() {
    cat << EOF
$SCRIPT_NAME v$VERSION - 批量文件格式转换与备份脚本

用法: $SCRIPT_NAME [选项] [目录]

选项:
    -b <目录>    指定备份目录 (默认: ./backup/YYYYMMDD/)
    -h           显示帮助信息
    -v           显示版本信息

示例:
    $SCRIPT_NAME                    # 转换当前目录下的txt文件
    $SCRIPT_NAME ./docs             # 转换指定目录下的txt文件
    $SCRIPT_NAME -b /tmp/backup     # 指定备份目录

功能:
    1. 自动扫描目录下所有 .txt 文件并转换为 .md 格式
    2. 为每个文件添加标准 Markdown 头部信息
    3. 自动备份原始 .txt 文件，按日期分文件夹存储
    4. 统计转换成功/失败数量，生成转换日志报告
EOF
}

while getopts "b:hv" opt; do
    case $opt in
        b)
            BACKUP_DIR="$OPTARG"
            ;;
        h)
            print_usage
            exit 0
            ;;
        v)
            echo "$SCRIPT_NAME v$VERSION"
            exit 0
            ;;
        \?)
            echo "错误: 无效的选项 -$OPTARG" >&2
            print_usage
            exit 1
            ;;
        :)
            echo "错误: 选项 -$OPTARG 需要参数" >&2
            print_usage
            exit 1
            ;;
    esac
done

shift $((OPTIND - 1))

if [ $# -gt 0 ]; then
    TARGET_DIR="$1"
fi

if [ ! -d "$TARGET_DIR" ]; then
    echo "错误: 目标目录不存在: $TARGET_DIR" >&2
    exit 1
fi

mkdir -p "$BACKUP_DIR"

echo "============================================================"
echo "  批量文件格式转换与备份脚本 v$VERSION"
echo "============================================================"
echo "  开始时间: $TIME"
echo "  目标目录: $TARGET_DIR"
echo "  备份目录: $BACKUP_DIR"
echo "  日志文件: $LOG_FILE"
echo "============================================================"
echo ""

log "INFO" "脚本启动 - 目标目录: $TARGET_DIR, 备份目录: $BACKUP_DIR"

TXT_FILES=$(find "$TARGET_DIR" -maxdepth 1 -type f -name "*.txt" | sort)

if [ -z "$TXT_FILES" ]; then
    log "WARN" "未找到任何 .txt 文件"
    echo "警告: 未找到任何 .txt 文件"
    exit 0
fi

FILE_COUNT=$(echo "$TXT_FILES" | wc -l | tr -d ' ')
log "INFO" "找到 $FILE_COUNT 个 .txt 文件待处理"
echo "找到 $FILE_COUNT 个 .txt 文件"
echo ""

for txt_file in $TXT_FILES; do
    filename=$(basename "$txt_file")
    base_name="${filename%.txt}"
    md_file="${txt_file%.txt}.md"
    backup_file="${BACKUP_DIR}/${filename}"
    file_create_time=$(stat -f "%Sm" -t "%Y-%m-%d %H:%M:%S" "$txt_file" 2>/dev/null || date -r "$txt_file" +"%Y-%m-%d %H:%M:%S" 2>/dev/null || echo "$TIME")
    
    echo -n "处理: $filename ... "
    
    if [ -f "$md_file" ]; then
        log "WARN" "文件已存在，跳过: $md_file"
        echo "跳过 (已存在)"
        continue
    fi
    
    {
        echo "# ${base_name}"
        echo ""
        echo "> 转换时间: $TIME"
        echo "> 创建时间: $file_create_time"
        echo "> 文件来源: $txt_file"
        echo ""
        echo "---"
        echo ""
        cat "$txt_file"
    } > "$md_file"
    
    if [ $? -eq 0 ] && [ -f "$md_file" ]; then
        cp "$txt_file" "$backup_file"
        if [ $? -eq 0 ]; then
            SUCCESS_COUNT=$((SUCCESS_COUNT + 1))
            log "INFO" "转换成功: $txt_file -> $md_file, 备份: $backup_file"
            echo "成功"
        else
            rm -f "$md_file"
            FAILURE_COUNT=$((FAILURE_COUNT + 1))
            log "ERROR" "备份失败: $txt_file"
            echo "失败 (备份错误)"
        fi
    else
        rm -f "$md_file" 2>/dev/null
        FAILURE_COUNT=$((FAILURE_COUNT + 1))
        log "ERROR" "转换失败: $txt_file"
        echo "失败"
    fi
done

echo ""
echo "============================================================"
echo "  转换完成！"
echo "============================================================"
echo "  总文件数: $FILE_COUNT"
echo "  成功: $SUCCESS_COUNT"
echo "  失败: $FAILURE_COUNT"
echo "============================================================"
echo ""

log "INFO" "转换完成 - 总文件数: $FILE_COUNT, 成功: $SUCCESS_COUNT, 失败: $FAILURE_COUNT"

{
    echo "============================================================"
    echo "                转换报告 - $TIME"
    echo "============================================================"
    echo ""
    echo "统计信息:"
    echo "  总文件数: $FILE_COUNT"
    echo "  转换成功: $SUCCESS_COUNT"
    echo "  转换失败: $FAILURE_COUNT"
    echo "  成功率: $(awk "BEGIN {printf \"%.1f%%\", ($SUCCESS_COUNT/$FILE_COUNT)*100}" 2>/dev/null || echo "N/A")"
    echo ""
    echo "目录信息:"
    echo "  目标目录: $TARGET_DIR"
    echo "  备份目录: $BACKUP_DIR"
    echo "  日志文件: $LOG_FILE"
    echo ""
    echo "备份文件列表:"
    ls -1 "$BACKUP_DIR" 2>/dev/null | sed 's/^/  - /' || echo "  (无)"
    echo ""
    echo "============================================================"
} >> "$LOG_FILE"

cat "$LOG_FILE" | tail -20

exit 0
