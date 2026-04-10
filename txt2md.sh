#!/bin/bash

# =============================================================================
# 脚本名称: txt2md.sh
# 功能描述: 批量将 .txt 文件转换为 .md 格式，并备份原始文件
# 作者: Shell Script Exercise
# 版本: 1.0
# =============================================================================

# 严格模式设置
set -o pipefail
set -o nounset

# 默认配置
readonly SCRIPT_NAME="$(basename "$0")"
readonly SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly DEFAULT_BACKUP_DIR="./backup"
readonly LOG_DIR="./logs"
readonly DATE_FORMAT="%Y%m%d"
readonly DATETIME_FORMAT="%Y-%m-%d %H:%M:%S"

# 统计变量
declare -i SUCCESS_COUNT=0
declare -i FAILED_COUNT=0
declare -i TOTAL_COUNT=0

# 日志文件路径
LOG_FILE=""

# 显示帮助信息
show_help() {
    cat << EOF
用法: $SCRIPT_NAME [选项] <源目录>

功能:
  自动扫描指定目录下的所有 .txt 文件，批量转换为 .md 格式
  为每个转换后的文件添加标准 Markdown 标题、创建时间、文件来源信息
  自动备份原始 .txt 文件到指定备份目录，按日期分文件夹存储
  生成转换日志报告

参数:
  <源目录>                要扫描的目录路径 (必需)

选项:
  -b, --backup-dir <路径>  指定备份目录，默认为 ./backup/YYYYMMDD/
  -h, --help              显示此帮助信息
  -v, --version           显示版本信息

示例:
  $SCRIPT_NAME ./documents
  $SCRIPT_NAME -b /mnt/backup ./documents
  $SCRIPT_NAME --backup-dir ./my_backup ./documents

EOF
}

# 显示版本信息
show_version() {
    echo "$SCRIPT_NAME version 1.0"
}

# 日志函数
log_info() {
    local message="[$(date +"$DATETIME_FORMAT")] [INFO] $1"
    echo "$message"
    [[ -n "$LOG_FILE" ]] && echo "$message" >> "$LOG_FILE"
}

log_error() {
    local message="[$(date +"$DATETIME_FORMAT")] [ERROR] $1"
    echo "$message" >&2
    [[ -n "$LOG_FILE" ]] && echo "$message" >> "$LOG_FILE"
}

log_warn() {
    local message="[$(date +"$DATETIME_FORMAT")] [WARN] $1"
    echo "$message"
    [[ -n "$LOG_FILE" ]] && echo "$message" >> "$LOG_FILE"
}

# 错误处理函数
error_exit() {
    log_error "$1"
    exit 1
}

# 检查依赖
check_dependencies() {
    local deps=("date" "mkdir" "mv" "cp" "find" "stat")
    for dep in "${deps[@]}"; do
        if ! command -v "$dep" &> /dev/null; then
            error_exit "缺少必要依赖: $dep"
        fi
    done
}

# 获取文件创建时间（兼容 macOS 和 Linux）
get_file_ctime() {
    local file="$1"
    local ctime=""
    
    if [[ "$OSTYPE" == "darwin"* ]]; then
        # macOS
        ctime=$(stat -f "%Sm" -t "$DATETIME_FORMAT" "$file" 2>/dev/null || echo "未知")
    else
        # Linux
        ctime=$(stat -c "%y" "$file" 2>/dev/null | cut -d'.' -f1 || echo "未知")
    fi
    
    echo "$ctime"
}

# 获取文件大小（兼容 macOS 和 Linux）
get_file_size() {
    local file="$1"
    local size=""
    
    if [[ "$OSTYPE" == "darwin"* ]]; then
        # macOS
        size=$(stat -f "%z" "$file" 2>/dev/null || echo "0")
    else
        # Linux
        size=$(stat -c "%s" "$file" 2>/dev/null || echo "0")
    fi
    
    # 转换为可读格式
    if [[ $size -lt 1024 ]]; then
        echo "${size}B"
    elif [[ $size -lt 1048576 ]]; then
        echo "$(echo "scale=2; $size/1024" | bc 2>/dev/null || echo "$((size/1024))")KB"
    else
        echo "$(echo "scale=2; $size/1048576" | bc 2>/dev/null || echo "$((size/1048576))")MB"
    fi
}

# 初始化日志
init_log() {
    local timestamp
    timestamp=$(date +"%Y%m%d_%H%M%S")
    
    # 创建日志目录
    mkdir -p "$LOG_DIR" || error_exit "无法创建日志目录: $LOG_DIR"
    
    LOG_FILE="$LOG_DIR/txt2md_${timestamp}.log"
    
    # 创建日志文件
    touch "$LOG_FILE" || error_exit "无法创建日志文件: $LOG_FILE"
    
    log_info "=========================================="
    log_info "TXT 转 MD 批量转换工具启动"
    log_info "脚本版本: 1.0"
    log_info "开始时间: $(date +"$DATETIME_FORMAT")"
    log_info "日志文件: $LOG_FILE"
    log_info "=========================================="
}

# 转换单个文件
convert_file() {
    local src_file="$1"
    local backup_base_dir="$2"
    
    local filename
    filename=$(basename "$src_file")
    local basename_no_ext="${filename%.txt}"
    local md_filename="${basename_no_ext}.md"
    local src_dir
    src_dir=$(dirname "$src_file")
    local md_file="$src_dir/$md_filename"
    
    # 获取文件信息
    local ctime
    ctime=$(get_file_ctime "$src_file")
    local file_size
    file_size=$(get_file_size "$src_file")
    
    log_info "正在处理: $src_file"
    log_info "  - 文件大小: $file_size"
    log_info "  - 创建时间: $ctime"
    
    # 检查源文件是否可读
    if [[ ! -r "$src_file" ]]; then
        log_error "无法读取文件: $src_file"
        ((FAILED_COUNT++))
        return 1
    fi
    
    # 创建 Markdown 文件头
    local header
    header=$(cat << EOF
# $basename_no_ext

> **文件信息**
> - **原始文件**: $filename
> - **来源路径**: $(cd "$src_dir" && pwd)/$filename
> - **创建时间**: $ctime
> - **转换时间**: $(date +"$DATETIME_FORMAT")
> - **文件大小**: $file_size

---

EOF
)
    
    # 写入 Markdown 文件
    {
        echo "$header"
        cat "$src_file"
    } > "$md_file"
    
    if [[ $? -ne 0 ]]; then
        log_error "转换失败: $src_file -> $md_file"
        rm -f "$md_file"  # 清理失败的文件
        ((FAILED_COUNT++))
        return 1
    fi
    
    log_info "转换成功: $src_file -> $md_file"
    
    # 备份原始文件
    local date_folder
    date_folder=$(date +"$DATE_FORMAT")
    local backup_dir="$backup_base_dir/$date_folder"
    
    # 创建备份目录
    mkdir -p "$backup_dir" || {
        log_error "无法创建备份目录: $backup_dir"
        rm -f "$md_file"
        ((FAILED_COUNT++))
        return 1
    }
    
    # 移动原始文件到备份目录
    local backup_file="$backup_dir/$filename"
    
    # 处理文件名冲突
    local counter=1
    while [[ -e "$backup_file" ]]; do
        backup_file="$backup_dir/${basename_no_ext}_${counter}.txt"
        ((counter++))
    done
    
    if mv "$src_file" "$backup_file"; then
        log_info "备份成功: $src_file -> $backup_file"
    else
        log_error "备份失败: $src_file"
        rm -f "$md_file"  # 清理已转换的文件
        ((FAILED_COUNT++))
        return 1
    fi
    
    ((SUCCESS_COUNT++))
    return 0
}

# 扫描并转换目录
process_directory() {
    local src_dir="$1"
    local backup_dir="$2"
    
    log_info "开始扫描目录: $src_dir"
    
    # 检查源目录
    if [[ ! -d "$src_dir" ]]; then
        error_exit "源目录不存在: $src_dir"
    fi
    
    if [[ ! -r "$src_dir" ]]; then
        error_exit "无法读取源目录: $src_dir"
    fi
    
    # 查找所有 .txt 文件
    local txt_files=()
    while IFS= read -r -d '' file; do
        txt_files+=("$file")
    done < <(find "$src_dir" -type f -name "*.txt" -print0 2>/dev/null)
    
    TOTAL_COUNT=${#txt_files[@]}
    
    if [[ $TOTAL_COUNT -eq 0 ]]; then
        log_warn "未找到任何 .txt 文件"
        return 0
    fi
    
    log_info "找到 $TOTAL_COUNT 个 .txt 文件"
    log_info "备份目录: $backup_dir"
    log_info "=========================================="
    
    # 处理每个文件
    for txt_file in "${txt_files[@]}"; do
        convert_file "$txt_file" "$backup_dir"
    done
}

# 生成转换报告
generate_report() {
    local end_time
    end_time=$(date +"$DATETIME_FORMAT")
    
    log_info "=========================================="
    log_info "转换报告"
    log_info "=========================================="
    log_info "结束时间: $end_time"
    log_info "总文件数: $TOTAL_COUNT"
    log_info "转换成功: $SUCCESS_COUNT"
    log_info "转换失败: $FAILED_COUNT"
    
    if [[ $TOTAL_COUNT -gt 0 ]]; then
        local success_rate
        success_rate=$(echo "scale=2; $SUCCESS_COUNT * 100 / $TOTAL_COUNT" | bc 2>/dev/null || echo "N/A")
        log_info "成功率: ${success_rate}%"
    fi
    
    log_info "=========================================="
    
    # 控制台输出摘要
    echo ""
    echo "=========================================="
    echo "           转换完成报告"
    echo "=========================================="
    echo "总文件数:  $TOTAL_COUNT"
    echo "转换成功:  $SUCCESS_COUNT"
    echo "转换失败:  $FAILED_COUNT"
    [[ $TOTAL_COUNT -gt 0 ]] && echo "成功率:    ${success_rate}%"
    echo "日志文件:  $LOG_FILE"
    echo "=========================================="
}

# 主函数
main() {
    local src_dir=""
    local backup_dir=""
    
    # 解析参数
    while [[ $# -gt 0 ]]; do
        case "$1" in
            -h|--help)
                show_help
                exit 0
                ;;
            -v|--version)
                show_version
                exit 0
                ;;
            -b|--backup-dir)
                if [[ -z "${2:-}" ]]; then
                    error_exit "选项 $1 需要一个参数"
                fi
                backup_dir="$2"
                shift 2
                ;;
            -*)
                error_exit "未知选项: $1"
                ;;
            *)
                if [[ -z "$src_dir" ]]; then
                    src_dir="$1"
                else
                    error_exit "只能指定一个源目录"
                fi
                shift
                ;;
        esac
    done
    
    # 检查必需参数
    if [[ -z "$src_dir" ]]; then
        show_help
        error_exit "请指定源目录"
    fi
    
    # 设置默认备份目录
    if [[ -z "$backup_dir" ]]; then
        backup_dir="$DEFAULT_BACKUP_DIR"
    fi
    
    # 转换为绝对路径
    src_dir=$(cd "$src_dir" 2>/dev/null && pwd) || error_exit "无效的源目录: $src_dir"
    backup_dir=$(mkdir -p "$backup_dir" 2>/dev/null && cd "$backup_dir" && pwd) || error_exit "无效的备份目录: $backup_dir"
    
    # 检查依赖
    check_dependencies
    
    # 初始化日志
    init_log
    
    # 处理目录
    process_directory "$src_dir" "$backup_dir"
    
    # 生成报告
    generate_report
    
    # 根据结果返回退出码
    if [[ $FAILED_COUNT -gt 0 ]]; then
        exit 1
    else
        exit 0
    fi
}

# 执行主函数
main "$@"
