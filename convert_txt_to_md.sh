#!/bin/bash

set -e

VERSION="2.0.0"
SCRIPT_NAME=$(basename "$0")
SOURCE_DIR=""
BACKUP_DIR=""
LOG_FILE=""
DATE=$(date +"%Y%m%d")
DATETIME=$(date +"%Y-%m-%d %H:%M:%S")

SUCCESS_COUNT=0
FAIL_COUNT=0
TOTAL_COUNT=0
FAILED_FILES=()

show_usage() {
    cat << EOF
用法: $SCRIPT_NAME [选项] <源目录>

批量文件格式转换与备份脚本

选项:
    -b <目录>    指定备份目录 (默认: ./backup/YYYYMMDD/)
    -h           显示帮助信息
    -v           显示版本信息

参数:
    源目录       必需，指定要扫描 .txt 和 .csv 文件的目录

功能:
    - 支持 .txt 文件转换为 .md 格式
    - 支持 .csv 文件转换为 .md 表格格式
    - 自动备份原始文件
    - 失败自动重试机制（最多重试2次）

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

convert_to_md() {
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
    
    echo "$md_file"
}

convert_csv_to_md() {
    local csv_file="$1"
    local md_file="${csv_file%.csv}.md"
    local filename=$(basename "$csv_file")
    local create_time=$(stat -f "%Sm" -t "%Y-%m-%d %H:%M:%S" "$csv_file" 2>/dev/null || stat -c "%y" "$csv_file" 2>/dev/null | cut -d'.' -f1)
    
    {
        echo "# ${filename%.csv}"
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
        echo "## 数据表格"
        echo ""
        
        local line_num=0
        local col_count=0
        
        while IFS= read -r line || [ -n "$line" ]; do
            line_num=$((line_num + 1))
            
            local formatted_line="|"
            IFS=',' read -ra cells <<< "$line"
            for cell in "${cells[@]}"; do
                formatted_line="$formatted_line $cell |"
            done
            
            echo "$formatted_line"
            
            if [ $line_num -eq 1 ]; then
                col_count=${#cells[@]}
                local separator="|"
                for ((i=0; i<col_count; i++)); do
                    separator="$separator --- |"
                done
                echo "$separator"
            fi
        done < "$csv_file"
        
    } > "$md_file"
    
    echo "$md_file"
}

retry_operation() {
    local operation="$1"
    local file_path="$2"
    local max_retries=2
    local retry_count=0
    local success=false
    local error_message=""
    
    while [ $retry_count -le $max_retries ]; do
        if [ $retry_count -gt 0 ]; then
            log_message "WARNING" "重试 $retry_count/$max_retries: $(basename "$file_path")"
        fi
        
        case "$operation" in
            "backup")
                if backup_file "$file_path" > /dev/null 2>&1; then
                    success=true
                    break
                else
                    error_message="备份失败"
                fi
                ;;
            "convert_txt")
                if convert_to_md "$file_path" > /dev/null 2>&1; then
                    if [ -f "${file_path%.txt}.md" ]; then
                        success=true
                        break
                    else
                        error_message="转换失败：未生成MD文件"
                    fi
                else
                    error_message="转换失败"
                fi
                ;;
            "convert_csv")
                if convert_csv_to_md "$file_path" > /dev/null 2>&1; then
                    if [ -f "${file_path%.csv}.md" ]; then
                        success=true
                        break
                    else
                        error_message="转换失败：未生成MD文件"
                    fi
                else
                    error_message="转换失败"
                fi
                ;;
        esac
        
        retry_count=$((retry_count + 1))
        
        if [ $retry_count -le $max_retries ]; then
            sleep 1
        fi
    done
    
    if [ "$success" = true ]; then
        echo "SUCCESS"
    else
        echo "FAILED:$error_message"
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
    
    log_message "INFO" "找到 $TOTAL_COUNT 个文件（.txt 和 .csv）"
    
    for file in "${all_files[@]}"; do
        local filename=$(basename "$file")
        local extension="${filename##*.}"
        log_message "INFO" "处理文件: $filename"
        
        local backup_result
        backup_result=$(retry_operation "backup" "$file")
        
        if [[ "$backup_result" == "SUCCESS" ]]; then
            log_message "INFO" "备份成功: $filename"
        else
            local error_msg="${backup_result#FAILED:}"
            log_message "ERROR" "备份失败: $filename - 原因: $error_msg"
            ((FAIL_COUNT++))
            FAILED_FILES+=("$filename (备份失败: $error_msg)")
            continue
        fi
        
        local convert_result
        if [ "$extension" = "txt" ]; then
            convert_result=$(retry_operation "convert_txt" "$file")
        elif [ "$extension" = "csv" ]; then
            convert_result=$(retry_operation "convert_csv" "$file")
        fi
        
        if [[ "$convert_result" == "SUCCESS" ]]; then
            local md_file
            if [ "$extension" = "txt" ]; then
                md_file="${file%.txt}.md"
            else
                md_file="${file%.csv}.md"
            fi
            log_message "INFO" "转换成功: $filename -> $(basename "$md_file")"
            ((SUCCESS_COUNT++))
        else
            local error_msg="${convert_result#FAILED:}"
            log_message "ERROR" "转换失败: $filename - 原因: $error_msg"
            ((FAIL_COUNT++))
            FAILED_FILES+=("$filename (转换失败: $error_msg)")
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
