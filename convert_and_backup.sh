#!/bin/bash

set -e

VERSION="2.0.0"
SCRIPT_NAME=$(basename "$0")
SOURCE_DIR=""
BACKUP_DIR=""
LOG_FILE=""
ERROR_LOG=""
FAILED_FILES_LOG=""
DATE=$(date +"%Y%m%d")
DATETIME=$(date +"%Y-%m-%d %H:%M:%S")

SUCCESS_COUNT=0
FAIL_COUNT=0
TOTAL_COUNT=0
RETRY_COUNT=0
FAILED_FILES=()

MAX_RETRIES=2
RETRY_DELAY=2

show_usage() {
    cat << EOF
用法: $SCRIPT_NAME [选项] <源目录>

批量文件格式转换与备份脚本 v$VERSION
支持格式: .txt, .csv -> .md

选项:
    -b <目录>    指定备份目录 (默认: ./backup/YYYYMMDD/)
    -h           显示帮助信息
    -v           显示版本信息

参数:
    源目录       必需，指定要扫描文件的目录

示例:
    $SCRIPT_NAME ./data
    $SCRIPT_NAME -b /path/to/backup ./data

EOF
}

show_version() {
    echo "$SCRIPT_NAME 版本 $VERSION"
}

log_message() {
    local level="$1"
    local message="$2"
    local timestamp=$(date +"%Y-%m-%d %H:%M:%S")
    echo "[$timestamp] [$level] $message" | tee -a "$LOG_FILE"
}

log_error_detail() {
    local operation="$1"
    local filename="$2"
    local reason="$3"
    local attempt="$4"
    local timestamp=$(date +"%Y-%m-%d %H:%M:%S")
    
    echo "[$timestamp] [ERROR] 操作: $operation | 文件: $filename | 原因: $reason | 重试次数: $attempt" >> "$ERROR_LOG"
}

initialize_log() {
    LOG_FILE="conversion_log_${DATE}_$(date +"%H%M%S").log"
    ERROR_LOG="error_log_${DATE}_$(date +"%H%M%S").log"
    FAILED_FILES_LOG="failed_files_${DATE}_$(date +"%H%M%S").log"
    
    touch "$LOG_FILE" "$ERROR_LOG" "$FAILED_FILES_LOG"
    
    log_message "INFO" "========================================"
    log_message "INFO" "脚本启动 - 版本 $VERSION"
    log_message "INFO" "源目录: $SOURCE_DIR"
    log_message "INFO" "备份目录: $BACKUP_DIR"
    log_message "INFO" "日志文件: $LOG_FILE"
    log_message "INFO" "错误日志: $ERROR_LOG"
    log_message "INFO" "失败文件记录: $FAILED_FILES_LOG"
    log_message "INFO" "最大重试次数: $MAX_RETRIES"
    log_message "INFO" "========================================"
}

create_backup_dir() {
    if [ ! -d "$BACKUP_DIR" ]; then
        mkdir -p "$BACKUP_DIR"
        log_message "INFO" "创建备份目录: $BACKUP_DIR"
    fi
}

# 带重试机制的执行函数
execute_with_retry() {
    local cmd="$1"
    local description="$2"
    local filename="$3"
    local attempt=0
    local exit_code=0
    local last_error=""
    
    while [ $attempt -le $MAX_RETRIES ]; do
        if [ $attempt -gt 0 ]; then
            log_message "WARN" "第 $attempt 次重试: $description"
            ((RETRY_COUNT++))
            sleep $RETRY_DELAY
        fi
        
        # 执行命令
        last_error=$(eval "$cmd" 2>&1) && exit_code=0 || exit_code=$?
        
        if [ $exit_code -eq 0 ]; then
            return 0
        fi
        
        ((attempt++))
    done
    
    # 记录失败信息
    log_error_detail "$description" "$filename" "$last_error" "$attempt"
    return $exit_code
}

backup_file() {
    local source_file="$1"
    local filename=$(basename "$source_file")
    local backup_path="$BACKUP_DIR/$filename"
    
    if [ -f "$backup_path" ]; then
        local timestamp=$(date +"%H%M%S")
        local base_name="${filename%.*}"
        local extension="${filename##*.}"
        backup_path="$BACKUP_DIR/${base_name}_${timestamp}.${extension}"
    fi
    
    cp "$source_file" "$backup_path"
    log_message "INFO" "备份成功: $backup_path"
}

# 转换TXT文件为Markdown
convert_txt_to_md() {
    local txt_file="$1"
    local md_file="${txt_file%.txt}.md"
    local filename=$(basename "$txt_file")
    local create_time=$(stat -f "%Sm" -t "%Y-%m-%d %H:%M:%S" "$txt_file" 2>/dev/null || stat -c "%y" "$txt_file" 2>/dev/null | cut -d'.' -f1)
    
    {
        echo "# ${filename%.txt}"
        echo ""
        echo "---"
        echo "**文件类型**: TXT"
        echo ""
        echo "**创建时间**: $create_time"
        echo ""
        echo "**文件来源**: $txt_file"
        echo ""
        echo "**转换时间**: $DATETIME"
        echo ""
        echo "---"
        echo ""
        cat "$txt_file"
    } > "$md_file"
    
    log_message "INFO" "转换成功: $filename -> $(basename "$md_file")"
}

# 检测CSV分隔符
detect_csv_delimiter() {
    local file="$1"
    local first_line=$(head -1 "$file")
    
    # 检测制表符
    if [[ "$first_line" == *$'\t'* ]]; then
        echo $'\t'
    # 检测分号
    elif [[ "$first_line" == *";"* ]]; then
        echo ";"
    # 默认逗号
    else
        echo ","
    fi
}

# 转换CSV文件为Markdown表格
convert_csv_to_md() {
    local csv_file="$1"
    local md_file="${csv_file%.csv}.md"
    local filename=$(basename "$csv_file")
    local create_time=$(stat -f "%Sm" -t "%Y-%m-%d %H:%M:%S" "$csv_file" 2>/dev/null || stat -c "%y" "$csv_file" 2>/dev/null | cut -d'.' -f1)
    local delimiter=$(detect_csv_delimiter "$csv_file")
    
    local delimiter_name
    if [ "$delimiter" = $'\t' ]; then
        delimiter_name="Tab"
    elif [ "$delimiter" = ";" ]; then
        delimiter_name="分号"
    else
        delimiter_name="逗号"
    fi
    
    {
        echo "# ${filename%.csv}"
        echo ""
        echo "---"
        echo "**文件类型**: CSV"
        echo ""
        echo "**创建时间**: $create_time"
        echo ""
        echo "**文件来源**: $csv_file"
        echo ""
        echo "**转换时间**: $DATETIME"
        echo ""
        echo "**分隔符**: $delimiter_name"
        echo ""
        echo "---"
        echo ""
        
        local line_num=0
        local col_count=0
        
        while IFS= read -r line || [ -n "$line" ]; do
            # 跳过空行
            [ -z "$line" ] && continue
            
            # 解析CSV行
            local fields=()
            local field=""
            local in_quotes=false
            local i=0
            
            while [ $i -lt ${#line} ]; do
                local char="${line:$i:1}"
                
                if [ "$char" = '"' ]; then
                    if [ $in_quotes = true ] && [ "${line:$((i+1)):1}" = '"' ]; then
                        field+='"'
                        ((i++))
                    else
                        if [ "$in_quotes" = true ]; then
                            in_quotes=false
                        else
                            in_quotes=true
                        fi
                    fi
                elif [ "$char" = "$delimiter" ] && [ $in_quotes = false ]; then
                    fields+=("$field")
                    field=""
                else
                    field+="$char"
                fi
                ((i++))
            done
            fields+=("$field")
            
            # 生成Markdown表格行
            local md_line="|"
            for f in "${fields[@]}"; do
                # 去除首尾空格和引号
                f=$(echo "$f" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
                # 处理空单元格
                if [ -z "$f" ]; then
                    f=" "
                fi
                md_line+=" $f |"
            done
            echo "$md_line"
            
            # 第一行后添加分隔符
            if [ $line_num -eq 0 ]; then
                col_count=${#fields[@]}
                local separator="|"
                for ((j=0; j<col_count; j++)); do
                    separator+=" --- |"
                done
                echo "$separator"
            fi
            
            ((line_num++))
        done < "$csv_file"
        
        echo ""
        echo "---"
        echo ""
        echo "**数据行数**: $((line_num - 1))"
        echo ""
        echo "**列数**: $col_count"
        
    } > "$md_file"
    
    log_message "INFO" "转换成功: $filename -> $(basename "$md_file")"
}

# 标记异常文件
mark_failed_file() {
    local filename="$1"
    local reason="$2"
    local timestamp=$(date +"%Y-%m-%d %H:%M:%S")
    
    echo "[FAILED] $timestamp | $filename | $reason" >> "$FAILED_FILES_LOG"
    FAILED_FILES+=("$filename ($reason)")
}

process_file() {
    local source_file="$1"
    local filename=$(basename "$source_file")
    local extension="${filename##*.}"
    local md_file=""
    
    log_message "INFO" "处理文件: $filename"
    
    # 步骤1: 备份（带重试）
    if ! execute_with_retry "backup_file '$source_file'" "备份文件" "$filename"; then
        log_message "ERROR" "备份失败（已重试$MAX_RETRIES次）: $filename"
        mark_failed_file "$filename" "备份失败"
        ((FAIL_COUNT++))
        return 1
    fi
    
    # 步骤2: 转换（带重试）
    case "$extension" in
        txt)
            if ! execute_with_retry "convert_txt_to_md '$source_file'" "转换TXT文件" "$filename"; then
                log_message "ERROR" "转换失败（已重试$MAX_RETRIES次）: $filename"
                mark_failed_file "$filename" "TXT转换失败"
                ((FAIL_COUNT++))
                return 1
            fi
            ;;
        csv)
            if ! execute_with_retry "convert_csv_to_md '$source_file'" "转换CSV文件" "$filename"; then
                log_message "ERROR" "转换失败（已重试$MAX_RETRIES次）: $filename"
                mark_failed_file "$filename" "CSV转换失败"
                ((FAIL_COUNT++))
                return 1
            fi
            ;;
        *)
            log_message "WARN" "不支持的文件格式: $extension"
            mark_failed_file "$filename" "不支持的格式: $extension"
            ((FAIL_COUNT++))
            return 1
            ;;
    esac
    
    ((SUCCESS_COUNT++))
    return 0
}

process_files() {
    local all_files=()
    
    # 查找TXT和CSV文件
    while IFS= read -r -d '' file; do
        all_files+=("$file")
    done < <(find "$SOURCE_DIR" -maxdepth 1 -type f \( -name "*.txt" -o -name "*.csv" \) -print0 2>/dev/null)
    
    TOTAL_COUNT=${#all_files[@]}
    
    if [ $TOTAL_COUNT -eq 0 ]; then
        log_message "WARNING" "未找到任何 .txt 或 .csv 文件"
        return
    fi
    
    log_message "INFO" "找到 $TOTAL_COUNT 个待处理文件"
    log_message "INFO" "开始批量处理..."
    echo ""
    
    for source_file in "${all_files[@]}"; do
        process_file "$source_file"
    done
}

generate_report() {
    local report_time=$(date +"%Y-%m-%d %H:%M:%S")
    local success_rate=0
    if [ $TOTAL_COUNT -gt 0 ]; then
        success_rate=$(awk "BEGIN {printf \"%.2f\", ($SUCCESS_COUNT * 100 / $TOTAL_COUNT)}")
    fi
    
    {
        echo ""
        echo "========================================="
        echo "         转换报告 v$VERSION"
        echo "========================================="
        echo "报告生成时间: $report_time"
        echo ""
        echo "统计信息:"
        echo "  - 总文件数: $TOTAL_COUNT"
        echo "  - 成功转换: $SUCCESS_COUNT"
        echo "  - 转换失败: $FAIL_COUNT"
        echo "  - 重试次数: $RETRY_COUNT"
        echo "  - 成功率: ${success_rate}%"
        echo ""
        
        if [ ${#FAILED_FILES[@]} -gt 0 ]; then
            echo "失败文件列表:"
            for file in "${FAILED_FILES[@]}"; do
                echo "  - $file"
            done
            echo ""
            echo "异常文件详情: $FAILED_FILES_LOG"
        fi
        
        echo "备份位置: $BACKUP_DIR"
        echo "日志文件: $LOG_FILE"
        echo "错误日志: $ERROR_LOG"
        echo "========================================="
        echo ""
    } | tee -a "$LOG_FILE"
}

parse_arguments() {
    while getopts "b:hv" opt; do
        case $opt in
            b)
                BACKUP_DIR="$OPTARG"
                ;;
            h)
                show_usage
                exit 0
                ;;
            v)
                show_version
                exit 0
                ;;
            \?)
                echo "错误: 无效选项 -$OPTARG" >&2
                show_usage
                exit 1
                ;;
            :)
                echo "错误: 选项 -$OPTARG 需要参数" >&2
                show_usage
                exit 1
                ;;
        esac
    done
    
    shift $((OPTIND-1))
    
    if [ $# -eq 0 ]; then
        echo "错误: 未指定源目录" >&2
        show_usage
        exit 1
    fi
    
    SOURCE_DIR="$1"
    
    if [ ! -d "$SOURCE_DIR" ]; then
        echo "错误: 源目录不存在: $SOURCE_DIR" >&2
        exit 1
    fi
    
    if [ -z "$BACKUP_DIR" ]; then
        BACKUP_DIR="./backup/$DATE"
    fi
}

main() {
    parse_arguments "$@"
    
    initialize_log
    
    create_backup_dir
    
    process_files
    
    generate_report
    
    log_message "INFO" "脚本执行完成"
    
    if [ $FAIL_COUNT -gt 0 ]; then
        exit 1
    fi
    
    exit 0
}

main "$@"
