#!/bin/bash

VERSION="2.0.0"
SCRIPT_NAME=$(basename "$0")
SOURCE_DIR=""
BACKUP_DIR=""
LOG_FILE=""
DATE=$(date +"%Y%m%d")
DATETIME=$(date +"%Y-%m-%d %H:%M:%S")
MAX_RETRIES=2

SUCCESS_COUNT=0
FAIL_COUNT=0
TOTAL_COUNT=0
FAILED_FILES=()

show_usage() {
    cat << EOF
用法: $SCRIPT_NAME [选项] <源目录>

批量文件格式转换与备份脚本 v${VERSION}

支持格式:
    .txt -> .md    文本文件转Markdown
    .csv -> .md    CSV表格转Markdown表格

选项:
    -b <目录>    指定备份目录 (默认: ./backup/YYYYMMDD/)
    -h           显示帮助信息
    -v           显示版本信息

参数:
    源目录       必需，指定要扫描的文件目录

特性:
    - 失败自动重试 ${MAX_RETRIES} 次
    - 完整日志记录
    - 异常文件清单

示例:
    $SCRIPT_NAME ./data
    $SCRIPT_NAME -b /path/to/backup ./data

EOF
}

show_version() {
    echo "$SCRIPT_NAME 版本 $VERSION"
}

retry_operation() {
    local operation="$1"
    local file="$2"
    local filename=$(basename "$file")
    local attempt=0
    
    while [ ${attempt} -le ${MAX_RETRIES} ]; do
        if [ ${attempt} -gt 0 ]; then
            log_message "WARN" "重试第 ${attempt} 次: ${filename}"
            sleep 1
        fi
        
        if ${operation} "$file"; then
            return 0
        fi
        
        attempt=$((attempt + 1))
    done
    
    log_message "ERROR" "经过 ${MAX_RETRIES} 次重试后仍然失败: ${filename}"
    return 1
}

log_message() {
    local level="$1"
    local message="$2"
    local timestamp=$(date +"%Y-%m-%d %H:%M:%S")
    echo "[$timestamp] [$level] $message" | tee -a "$LOG_FILE"
}

initialize_log() {
    LOG_FILE="conversion_log_${DATE}_$(date +"%H%M%S").log"
    touch "$LOG_FILE"
    log_message "INFO" "脚本启动"
    log_message "INFO" "源目录: $SOURCE_DIR"
    log_message "INFO" "备份目录: $BACKUP_DIR"
}

create_backup_dir() {
    if [ ! -d "$BACKUP_DIR" ]; then
        mkdir -p "$BACKUP_DIR"
        log_message "INFO" "创建备份目录: $BACKUP_DIR"
    fi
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
    echo "$backup_path"
}

convert_txt_to_md() {
    local txt_file="$1"
    local md_file="${txt_file%.txt}.md"
    local filename=$(basename "$txt_file")
    local create_time=$(stat -f "%Sm" -t "%Y-%m-%d %H:%M:%S" "$txt_file" 2>/dev/null || stat -c "%y" "$txt_file" 2>/dev/null | cut -d'.' -f1)
    
    {
        echo "# ${filename%.txt}"
        echo ""
        echo "---"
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
    
    if [ -s "$md_file" ]; then
        echo "$md_file"
        return 0
    else
        rm -f "$md_file"
        return 1
    fi
}

convert_csv_to_md() {
    local csv_file="$1"
    local md_file="${csv_file%.csv}.md"
    local filename=$(basename "$csv_file")
    local create_time=$(stat -f "%Sm" -t "%Y-%m-%d %H:%M:%S" "$csv_file" 2>/dev/null || stat -c "%y" "$csv_file" 2>/dev/null | cut -d'.' -f1)
    
    if [ ! -s "$csv_file" ]; then
        log_message "ERROR" "CSV文件为空: ${filename}"
        return 1
    fi
    
    {
        echo "# ${filename%.csv} 数据表"
        echo ""
        echo "---"
        echo "**创建时间**: $create_time"
        echo ""
        echo "**文件来源**: $csv_file"
        echo ""
        echo "**转换时间**: $DATETIME"
        echo ""
        echo "---"
        echo ""
        
        local first_line=true
        local line_num=0
        
        while IFS= read -r line || [ -n "$line" ]; do
            line_num=$((line_num + 1))
            
            cleaned_line=$(echo "${line}" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
            
            if [ -z "${cleaned_line}" ]; then
                continue
            fi
            
            escaped_line=$(echo "${cleaned_line}" | sed 's/|/\\|/g')
            
            if ${first_line}; then
                echo "| ${escaped_line//,/ | } |"
                
                col_count=$(echo "${cleaned_line}" | tr ',' '\n' | wc -l)
                separator=""
                for i in $(seq 1 ${col_count}); do
                    if [ -n "${separator}" ]; then
                        separator="${separator}|"
                    fi
                    separator="${separator} --- "
                done
                echo "|${separator}|"
                
                first_line=false
            else
                echo "| ${escaped_line//,/ | } |"
            fi
        done < "${csv_file}"
        
        echo ""
        echo "---"
    } > "$md_file"
    
    if [ -s "$md_file" ]; then
        echo "$md_file"
        return 0
    else
        rm -f "$md_file"
        return 1
    fi
}

process_files() {
    local all_files=()
    
    while IFS= read -r -d '' file; do
        all_files+=("$file")
    done < <(find "$SOURCE_DIR" -maxdepth 1 -type f \( -name "*.txt" -o -name "*.csv" \) -print0 2>/dev/null)
    
    TOTAL_COUNT=${#all_files[@]}
    
    if [ $TOTAL_COUNT -eq 0 ]; then
        log_message "WARNING" "未找到任何 .txt 或 .csv 文件"
        return
    fi
    
    log_message "INFO" "找到 $TOTAL_COUNT 个文件 (.txt/.csv)"
    
    for src_file in "${all_files[@]}"; do
        local filename=$(basename "$src_file")
        local ext="${filename##*.}"
        ext=$(echo "${ext}" | tr '[:upper:]' '[:lower:]')
        local fail_reason=""
        
        log_message "INFO" "处理文件: $filename"
        
        if ! retry_operation backup_file "${src_file}"; then
            fail_reason="备份失败"
            log_message "ERROR" "${fail_reason}: $filename"
            ((FAIL_COUNT++))
            FAILED_FILES+=("$filename ($fail_reason)")
            continue
        fi
        log_message "INFO" "备份成功"
        
        case "${ext}" in
            txt)
                if ! retry_operation convert_txt_to_md "${src_file}"; then
                    fail_reason="TXT转MD失败"
                fi
                ;;
            csv)
                if ! retry_operation convert_csv_to_md "${src_file}"; then
                    fail_reason="CSV转MD失败"
                fi
                ;;
        esac
        
        if [ -z "$fail_reason" ]; then
            log_message "INFO" "转换成功: $filename -> ${filename%.*}.md"
            ((SUCCESS_COUNT++))
        else
            log_message "ERROR" "${fail_reason}: $filename"
            ((FAIL_COUNT++))
            FAILED_FILES+=("$filename ($fail_reason)")
        fi
    done
}

generate_report() {
    local report_time=$(date +"%Y-%m-%d %H:%M:%S")
    
    {
        echo ""
        echo "========================================="
        echo "         转换报告"
        echo "========================================="
        echo "报告生成时间: $report_time"
        echo ""
        echo "统计信息:"
        echo "  - 总文件数: $TOTAL_COUNT"
        echo "  - 成功转换: $SUCCESS_COUNT"
        echo "  - 转换失败: $FAIL_COUNT"
        local success_rate=0
        if [ $TOTAL_COUNT -gt 0 ]; then
            success_rate=$(awk "BEGIN {printf \"%.2f\", ($SUCCESS_COUNT * 100 / $TOTAL_COUNT)}")
        fi
        echo "  - 成功率: ${success_rate}%"
        echo ""
        
        if [ ${#FAILED_FILES[@]} -gt 0 ]; then
            echo "失败文件列表:"
            for file in "${FAILED_FILES[@]}"; do
                echo "  - $file"
            done
            echo ""
        fi
        
        echo "备份位置: $BACKUP_DIR"
        echo "日志文件: $LOG_FILE"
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
