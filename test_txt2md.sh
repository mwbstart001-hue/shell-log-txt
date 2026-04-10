#!/bin/bash

# =============================================================================
# 测试脚本: txt2md.sh 功能测试
# =============================================================================

set -o pipefail
set -o nounset

# 颜色定义
readonly RED='\033[0;31m'
readonly GREEN='\033[0;32m'
readonly YELLOW='\033[1;33m'
readonly NC='\033[0m' # No Color

# 测试计数器
declare -i TEST_PASSED=0
declare -i TEST_FAILED=0
declare -i TEST_TOTAL=0

# 测试目录
readonly TEST_DIR="./test_files"
readonly CUSTOM_BACKUP="./custom_backup"

# 打印函数
print_header() {
    echo ""
    echo "=========================================="
    echo "  $1"
    echo "=========================================="
}

print_success() {
    echo -e "${GREEN}[PASS]${NC} $1"
}

print_failure() {
    echo -e "${RED}[FAIL]${NC} $1"
}

print_info() {
    echo -e "${YELLOW}[INFO]${NC} $1"
}

# 清理函数
cleanup() {
    print_info "清理测试环境..."
    rm -rf ./backup ./logs ./custom_backup
    
    # 恢复测试文件
    if [[ -d "$TEST_DIR" ]]; then
        find "$TEST_DIR" -name "*.md" -delete 2>/dev/null
        
        # 从备份恢复 .txt 文件
        local backup_dir
        backup_dir=$(find ./backup -type d -name "20*" 2>/dev/null | head -1)
        if [[ -n "$backup_dir" ]]; then
            find "$backup_dir" -name "*.txt" -exec mv {} "$TEST_DIR/" \; 2>/dev/null
        fi
    fi
    
    rm -rf ./backup ./logs
}

# 运行测试
run_test() {
    local test_name="$1"
    local test_cmd="$2"
    local expected_result="${3:-0}"  # 0=成功, 1=失败
    
    ((TEST_TOTAL++))
    
    print_info "运行测试: $test_name"
    
    if eval "$test_cmd"; then
        if [[ "$expected_result" == "0" ]]; then
            print_success "$test_name"
            ((TEST_PASSED++))
            return 0
        else
            print_failure "$test_name (期望失败但成功了)"
            ((TEST_FAILED++))
            return 1
        fi
    else
        if [[ "$expected_result" == "1" ]]; then
            print_success "$test_name (期望失败且失败了)"
            ((TEST_PASSED++))
            return 0
        else
            print_failure "$test_name"
            ((TEST_FAILED++))
            return 1
        fi
    fi
}

# 测试用例 1: 帮助信息
test_help() {
    ./txt2md.sh --help | grep -q "用法:"
}

# 测试用例 2: 版本信息
test_version() {
    ./txt2md.sh --version | grep -q "version"
}

# 测试用例 3: 缺少参数
test_missing_args() {
    ./txt2md.sh 2>&1 | grep -q "请指定源目录"
}

# 测试用例 4: 无效目录
test_invalid_dir() {
    ./txt2md.sh /nonexistent/path 2>&1 | grep -q "源目录不存在"
}

# 测试用例 5: 基本转换功能
test_basic_conversion() {
    # 清理之前的结果
    rm -rf ./backup ./logs
    
    # 确保测试文件存在
    if [[ ! -f "$TEST_DIR/readme.txt" ]]; then
        echo "测试文件不存在，重新创建..."
        echo "这是一个测试文件" > "$TEST_DIR/readme.txt"
    fi
    
    # 运行转换
    ./txt2md.sh "$TEST_DIR"
    
    # 检查结果
    local result=0
    
    # 检查是否生成了 .md 文件
    if [[ ! -f "$TEST_DIR/readme.md" ]]; then
        echo "错误: readme.md 未生成"
        result=1
    fi
    
    # 检查是否备份了 .txt 文件
    local backup_file
    backup_file=$(find ./backup -name "readme.txt" 2>/dev/null | head -1)
    if [[ -z "$backup_file" ]]; then
        echo "错误: readme.txt 未备份"
        result=1
    fi
    
    # 检查是否生成了日志
    if [[ ! -d "./logs" ]]; then
        echo "错误: 日志目录未创建"
        result=1
    fi
    
    return $result
}

# 测试用例 6: 自定义备份目录
test_custom_backup() {
    # 恢复测试文件
    if [[ ! -f "$TEST_DIR/notes.txt" ]]; then
        echo "测试文件不存在，重新创建..."
        echo "这是另一个测试文件" > "$TEST_DIR/notes.txt"
    fi
    
    rm -rf ./logs
    
    # 运行转换，使用自定义备份目录
    ./txt2md.sh -b "$CUSTOM_BACKUP" "$TEST_DIR"
    
    # 检查自定义备份目录
    local backup_file
    backup_file=$(find "$CUSTOM_BACKUP" -name "notes.txt" 2>/dev/null | head -1)
    if [[ -z "$backup_file" ]]; then
        echo "错误: 未在自定义备份目录中找到 notes.txt"
        return 1
    fi
    
    return 0
}

# 测试用例 7: 递归目录扫描
test_recursive_scan() {
    # 检查深层目录的文件是否被处理
    local deep_md="$TEST_DIR/subdir1/subdir2/deep_file.md"
    
    if [[ -f "$deep_md" ]]; then
        return 0
    else
        echo "错误: 深层目录文件未转换: $deep_md"
        return 1
    fi
}

# 测试用例 8: Markdown 内容验证
test_markdown_content() {
    local md_file="$TEST_DIR/readme.md"
    
    if [[ ! -f "$md_file" ]]; then
        echo "错误: Markdown 文件不存在"
        return 1
    fi
    
    # 检查是否包含标题
    if ! grep -q "^# " "$md_file"; then
        echo "错误: Markdown 文件缺少标题"
        return 1
    fi
    
    # 检查是否包含元信息
    if ! grep -q "原始文件" "$md_file"; then
        echo "错误: Markdown 文件缺少原始文件信息"
        return 1
    fi
    
    # 检查是否包含创建时间
    if ! grep -q "创建时间" "$md_file"; then
        echo "错误: Markdown 文件缺少创建时间"
        return 1
    fi
    
    # 检查是否包含转换时间
    if ! grep -q "转换时间" "$md_file"; then
        echo "错误: Markdown 文件缺少转换时间"
        return 1
    fi
    
    return 0
}

# 测试用例 9: 日志文件验证
test_log_file() {
    local log_file
    log_file=$(find ./logs -name "*.log" 2>/dev/null | head -1)
    
    if [[ -z "$log_file" ]]; then
        echo "错误: 未找到日志文件"
        return 1
    fi
    
    # 检查日志内容
    if ! grep -q "转换报告" "$log_file"; then
        echo "错误: 日志文件缺少转换报告"
        return 1
    fi
    
    return 0
}

# 测试用例 10: 备份目录日期格式
test_backup_date_format() {
    local date_folder
    date_folder=$(find ./backup -type d -name "20[0-9][0-9][0-1][0-9][0-3][0-9]" 2>/dev/null | head -1)
    
    if [[ -z "$date_folder" ]]; then
        echo "错误: 备份目录日期格式不正确"
        return 1
    fi
    
    return 0
}

# 主测试流程
main() {
    print_header "txt2md.sh 功能测试套件"
    
    # 检查脚本是否存在
    if [[ ! -f "./txt2md.sh" ]]; then
        echo "错误: txt2md.sh 脚本不存在"
        exit 1
    fi
    
    # 清理环境
    cleanup
    
    # 运行所有测试
    print_header "开始测试"
    
    run_test "帮助信息测试" "test_help"
    run_test "版本信息测试" "test_version"
    run_test "缺少参数测试" "test_missing_args"
    run_test "无效目录测试" "test_invalid_dir" "1"
    run_test "基本转换功能测试" "test_basic_conversion"
    run_test "自定义备份目录测试" "test_custom_backup"
    run_test "递归目录扫描测试" "test_recursive_scan"
    run_test "Markdown 内容验证测试" "test_markdown_content"
    run_test "日志文件验证测试" "test_log_file"
    run_test "备份日期格式测试" "test_backup_date_format"
    
    # 测试报告
    print_header "测试报告"
    echo "总测试数: $TEST_TOTAL"
    echo -e "通过测试: ${GREEN}$TEST_PASSED${NC}"
    echo -e "失败测试: ${RED}$TEST_FAILED${NC}"
    
    if [[ $TEST_FAILED -eq 0 ]]; then
        echo -e "${GREEN}所有测试通过！${NC}"
    else
        echo -e "${RED}存在失败的测试！${NC}"
    fi
    
    # 清理
    print_info "测试完成，正在清理..."
    # cleanup
    
    # 返回退出码
    if [[ $TEST_FAILED -eq 0 ]]; then
        exit 0
    else
        exit 1
    fi
}

# 执行主函数
main "$@"
