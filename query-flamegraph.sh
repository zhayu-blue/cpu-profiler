#!/bin/bash
#############################################################################
# Flamegraph查询脚本 - 从perf.data生成火焰图
# 支持按时间点查询和自动生成火焰图
# 作者: 性能工程团队
# 日期: 2025-04-28
#############################################################################

set -euo pipefail

#############################################################################
# 配置参数
#############################################################################
readonly SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly DATA_DIR="${SCRIPT_DIR}/data"
readonly OUTPUT_DIR="${SCRIPT_DIR}/flamegraphs"
readonly SCRIPTS_DIR="${SCRIPT_DIR}/scripts"

#############################################################################
# 颜色输出
#############################################################################
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

info() { echo -e "${GREEN}[INFO]${NC} $*"; }
warn() { echo -e "${YELLOW}[WARN]${NC} $*"; }
error() { echo -e "${RED}[ERROR]${NC} $*"; }

#############################################################################
# 初始化Flamegraph脚本
#############################################################################
init_flamegraph_scripts() {
    mkdir -p "${SCRIPTS_DIR}" "${OUTPUT_DIR}"
    
    # 下载Flamegraph脚本（如果不存在）
    if [[ ! -f "${SCRIPTS_DIR}/flamegraph.pl" ]]; then
        info "下载Flamegraph脚本..."
        curl -s -L https://raw.githubusercontent.com/brendangregg/FlameGraph/master/flamegraph.pl -o "${SCRIPTS_DIR}/flamegraph.pl"
        chmod +x "${SCRIPTS_DIR}/flamegraph.pl"
    fi
    
    if [[ ! -f "${SCRIPTS_DIR}/stackcollapse-perf.pl" ]]; then
        info "下载stackcollapse-perf脚本..."
        curl -s -L https://raw.githubusercontent.com/brendangregg/FlameGraph/master/stackcollapse-perf.pl -o "${SCRIPTS_DIR}/stackcollapse-perf.pl"
        chmod +x "${SCRIPTS_DIR}/stackcollapse-perf.pl"
    fi
}

#############################################################################
# 验证时间格式
#############################################################################
validate_timestamp() {
    local timestamp="$1"
    # 格式: YYYYMMDD-HHMM
    if [[ ! "${timestamp}" =~ ^[0-9]{8}-[0-9]{4}$ ]]; then
        error "时间格式错误，应为: YYYYMMDD-HHMM (例如: 20251229-1430)"
        return 1
    fi
    return 0
}

#############################################################################
# 查找对应的perf.data文件
#############################################################################
find_perf_data() {
    local timestamp="$1"
    local perf_file="${DATA_DIR}/${timestamp}.perf.data"
    
    # 如果不存在，尝试查找压缩文件
    if [[ ! -f "${perf_file}" ]]; then
        perf_file="${DATA_DIR}/${timestamp}.perf.data.gz"
        if [[ ! -f "${perf_file}" ]]; then
            error "未找到对应时间点的perf数据文件: ${timestamp}"
            return 1
        fi
    fi
    
    echo "${perf_file}"
}

#############################################################################
# 生成火焰图
#############################################################################
generate_flamegraph() {
    local perf_file="$1"
    local output_file="$2"
    
    info "生成火焰图: ${output_file}"
    
    local temp_perf="${perf_file}"
    local need_cleanup=false
    
    # 如果是压缩文件，先解压
    if [[ "${perf_file}" == *.gz ]]; then
        temp_perf=$(mktemp)
        info "解压perf数据文件..."
        gunzip -c "${perf_file}" > "${temp_perf}"
        need_cleanup=true
    fi
    
    # 使用perf script生成调用栈
    local collapsed_file
    collapsed_file=$(mktemp)
    
    info "解析perf数据..."
    perf script -i "${temp_perf}" | "${SCRIPTS_DIR}/stackcollapse-perf.pl" > "${collapsed_file}"
    
    # 生成火焰图
    info "生成SVG火焰图..."
    "${SCRIPTS_DIR}/flamegraph.pl" "${collapsed_file}" > "${output_file}"
    
    # 清理临时文件
    rm -f "${collapsed_file}"
    if [[ "${need_cleanup}" == true ]]; then
        rm -f "${temp_perf}"
    fi
    
    info "火焰图生成成功: ${output_file}"
}

#############################################################################
# 列出可用的数据文件
#############################################################################
list_available_data() {
    info "可用的perf.data文件:"
    echo ""
    printf "%-20s %-15s %s\n" "时间戳" "大小" "文件名"
    printf "%-20s %-15s %s\n" "--------------------" "---------------" "--------------------"
    
    find "${DATA_DIR}" -name "*.perf.data*" -type f | sort -r | head -20 | while read -r file; do
        local filename
        filename=$(basename "${file}")
        local size
        size=$(du -h "${file}" | cut -f1)
        local timestamp
        timestamp=$(echo "${filename}" | sed 's/\.perf\.data\(\.gz\)\{0,1\}$//')
        printf "%-20s %-15s %s\n" "${timestamp}" "${size}" "${filename}"
    done
}

#############################################################################
# 查询指定时间点
#############################################################################
query_timestamp() {
    local timestamp="$1"
    
    if ! validate_timestamp "${timestamp}"; then
        return 1
    fi
    
    local perf_file
    perf_file=$(find_perf_data "${timestamp}")
    
    if [[ $? -ne 0 ]]; then
        return 1
    fi
    
    local output_file="${OUTPUT_DIR}/${timestamp}.svg"
    
    init_flamegraph_scripts
    generate_flamegraph "${perf_file}" "${output_file}"
    
    info "火焰图已保存至: ${output_file}"
    
    # 尝试在浏览器中打开（如果在WSL中）
    if command -v explorer.exe &> /dev/null; then
        info "尝试在浏览器中打开..."
        explorer.exe "$(wslpath -w "${output_file}")" 2>/dev/null || true
    fi
}

#############################################################################
# 查询时间范围
#############################################################################
query_range() {
    local start_time="$1"
    local end_time="$2"
    
    if ! validate_timestamp "${start_time}" || ! validate_timestamp "${end_time}"; then
        return 1
    fi
    
    info "查询时间范围: ${start_time} 到 ${end_time}"
    
    # 查找范围内的所有文件
    local files=()
    while IFS= read -r -d '' file; do
        files+=("${file}")
    done < <(find "${DATA_DIR}" -name "*.perf.data*" -type f -print0 | sort -z)
    
    if [[ ${#files[@]} -eq 0 ]]; then
        error "未找到任何perf数据文件"
        return 1
    fi
    
    # 合并多个文件
    local merged_perf="${DATA_DIR}/merged-${start_time}-${end_time}.perf.data"
    info "合并${#files[@]}个perf数据文件..."
    
    local first=true
    for file in "${files[@]}"; do
        local filename
        filename=$(basename "${file}")
        local timestamp
        timestamp=$(echo "${filename}" | sed 's/\.perf\.data\(\.gz\)\{0,1\}$//' | tr -d '-')
        
        # 检查是否在时间范围内
        if [[ "${timestamp}" < "${start_time//-/}" ]] || [[ "${timestamp}" > "${end_time//-/}" ]]; then
            continue
        fi
        
        if [[ "${first}" == true ]]; then
            if [[ "${file}" == *.gz ]]; then
                gunzip -c "${file}" > "${merged_perf}"
            else
                cp "${file}" "${merged_perf}"
            fi
            first=false
        else
            if [[ "${file}" == *.gz ]]; then
                gunzip -c "${file}" >> "${merged_perf}"
            else
                cat "${file}" >> "${merged_perf}"
            fi
        fi
    done
    
    if [[ "${first}" == true ]]; then
        error "未找到指定时间范围内的数据"
        rm -f "${merged_perf}"
        return 1
    fi
    
    local output_file="${OUTPUT_DIR}/range-${start_time}-${end_time}.svg"
    
    init_flamegraph_scripts
    generate_flamegraph "${merged_perf}" "${output_file}"
    
    # 清理合并文件
    rm -f "${merged_perf}"
    
    info "火焰图已保存至: ${output_file}"
}

#############################################################################
# 显示使用说明
#############################################################################
usage() {
    cat << EOF
用法: $0 {list|query|range} [参数]

命令:
    list                    - 列出所有可用的perf.data文件
    query <timestamp>       - 查询指定时间点并生成火焰图
                            时间格式: YYYYMMDD-HHMM (例如: 20251229-1430)
    range <start> <end>     - 查询时间范围并生成合并火焰图
                            时间格式: YYYYMMDD-HHMM

示例:
    $0 list
    $0 query 20251229-1430
    $0 range 20251229-1400 20251229-1500

配置:
    数据目录: ${DATA_DIR}
    输出目录: ${OUTPUT_DIR}
    脚本目录: ${SCRIPTS_DIR}

EOF
}

#############################################################################
# 主入口
#############################################################################
main() {
    local command="${1:-}"
    
    case "${command}" in
        list)
            list_available_data
            ;;
        query)
            if [[ $# -ne 2 ]]; then
                error "缺少时间参数"
                usage
                exit 1
            fi
            query_timestamp "$2"
            ;;
        range)
            if [[ $# -ne 3 ]]; then
                error "缺少时间范围参数"
                usage
                exit 1
            fi
            query_range "$2" "$3"
            ;;
        *)
            usage
            exit 1
            ;;
    esac
}

main "$@"
