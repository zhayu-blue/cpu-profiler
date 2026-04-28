#!/bin/bash
#############################################################################
# CPU Profiler - 7x24持续性能监控工具
# 基于perf的黑匣子采样，99Hz低开销
# 作者: 性能工程团队
# 日期: 2025-04-28
#############################################################################

set -euo pipefail

#############################################################################
# 配置参数
#############################################################################
readonly SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly DATA_DIR="${SCRIPT_DIR}/data"
readonly LOG_DIR="${SCRIPT_DIR}/logs"
readonly LOG_FILE="${LOG_DIR}/cpu-profiler.log"
readonly PID_FILE="${SCRIPT_DIR}/cpu-profiler.pid"
readonly SAMPLING_FREQ=99
readonly SHARD_INTERVAL=60  # 1分钟（秒）
readonly RETENTION_HOURS=24
readonly MAX_SHARDS=$((RETENTION_HOURS * 60))
# 测试模式：禁用perf检查，用于验证脚本逻辑（非只读，可动态设置）
TEST_MODE="${TEST_MODE:-false}"

#############################################################################
# 日志函数
#############################################################################
log() {
    local level="$1"
    shift
    local message="$*"
    local timestamp
    timestamp=$(date '+%Y-%m-%d %H:%M:%S')
    echo "[${timestamp}] [${level}] ${message}" | tee -a "${LOG_FILE}"
}

log_info() { log "INFO" "$@"; }
log_warn() { log "WARN" "$@"; }
log_error() { log "ERROR" "$@"; }

#############################################################################
# 环境初始化
#############################################################################
setup_environment() {
    log_info "初始化环境..."
    
    # 创建必要目录
    mkdir -p "${DATA_DIR}" "${LOG_DIR}"
    
    # 检查perf是否可用（测试模式下跳过）
    if [[ "${TEST_MODE}" != "true" ]]; then
        if ! command -v perf &> /dev/null; then
            log_error "perf未安装，请执行: apt install linux-tools-generic"
            exit 1
        fi
        
        # 检查perf权限
        if ! perf record -F 99 -a -g -o /tmp/test-perf.data -- sleep 0.1 &>/dev/null; then
            # 检测是否为WSL2环境
            if [[ -f /proc/version ]] && grep -q "microsoft" /proc/version; then
                log_error "WSL2环境的perf工具包不兼容内核版本"
                log_error "这是WSL2的已知限制，脚本无法在WSL2中进行实际的perf采样"
                log_error "提示：使用 TEST_MODE=true ./cpu-profiler.sh test 可在测试模式下运行"
                exit 1
            else
                log_error "perf权限不足，请使用root权限运行"
                exit 1
            fi
        fi
        
        # 清理测试文件
        rm -f /tmp/test-perf.data
    else
        log_warn "测试模式：跳过perf检查"
    fi
    
    log_info "环境初始化完成"
}

#############################################################################
# 清理旧数据
#############################################################################
cleanup_old_data() {
    log_info "清理${RETENTION_HOURS}小时前的旧数据..."
    
    local cutoff_time
    cutoff_time=$(date -d "${RETENTION_HOURS} hours ago" '+%Y%m%d%H%M')
    
    # 查找并删除旧的perf.data文件
    find "${DATA_DIR}" -name "*.perf.data*" -type f | while read -r file; do
        local filename
        filename=$(basename "${file}" .gz)
        filename=$(basename "${filename}" .perf.data)
        
        # 提取时间戳部分
        local timestamp
        timestamp=$(echo "${filename}" | tr -d '-')
        
        if [[ "${timestamp}" =~ ^[0-9]{12}$ ]] && [[ "${timestamp}" < "${cutoff_time}" ]]; then
            log_info "删除旧文件: $(basename "${file}")"
            rm -f "${file}"
        fi
    done
    
    # 清理旧的火焰图
    find "${DATA_DIR}" -name "*.svg" -type f -mtime +1 -delete 2>/dev/null || true
    
    log_info "清理完成"
}

#############################################################################
# 获取当前分片文件名
#############################################################################
get_shard_filename() {
    date '+%Y%m%d-%H%M.perf.data'
}

#############################################################################
# 运行perf采样
#############################################################################
run_perf_sampling() {
    local shard_file
    shard_file="${DATA_DIR}/$(get_shard_filename)"
    
    log_info "开始perf采样至 ${shard_file}"
    
    # 测试模式：模拟采样
    if [[ "${TEST_MODE}" == "true" ]]; then
        log_warn "测试模式：模拟perf采样"
        # 创建模拟的perf.data文件
        dd if=/dev/zero of="${shard_file}" bs=1024 count=100 2>/dev/null
        log_info "测试模式：已创建模拟数据文件 ${shard_file}"
        
        # 模拟采样延迟
        sleep 2
        
        # 压缩旧分片以节省空间
        compress_old_shards
        
        return 0
    fi
    
    # 使用perf record进行采样
    # -F: 采样频率
    # -a: 系统全范围采集
    # -g: 调用栈记录
    # -o: 输出文件
    # -- sleep: 运行指定时长
    perf record -F "${SAMPLING_FREQ}" -a -g -o "${shard_file}" -- sleep "${SHARD_INTERVAL}" 2>&1 | tee -a "${LOG_FILE}" || {
        log_error "perf采样失败"
        return 1
    }
    
    log_info "成功记录perf数据至 ${shard_file}"
    
    # 压缩旧分片以节省空间
    compress_old_shards
    
    return 0
}

#############################################################################
# 压缩旧分片
#############################################################################
compress_old_shards() {
    # 压缩1小时前的分片
    find "${DATA_DIR}" -name "*.perf.data" -type f -mmin +60 ! -name "*.gz" | while read -r file; do
        log_info "压缩文件: $(basename "${file}")"
        gzip -f "${file}" 2>/dev/null || true
    done
}

#############################################################################
# 信号处理
#############################################################################
cleanup_handler() {
    local signal="$1"
    log_info "收到信号 ${signal}，优雅关闭..."
    
    # 终止正在运行的perf进程
    pkill -9 perf 2>/dev/null || true
    
    # 删除PID文件
    rm -f "${PID_FILE}"
    
    log_info "关闭完成"
    exit 0
}

trap 'cleanup_handler SIGTERM' SIGTERM
trap 'cleanup_handler SIGINT' SIGINT

#############################################################################
# 主循环
#############################################################################
main_loop() {
    log_info "启动CPU Profiler主循环 (99Hz采样, ${SHARD_INTERVAL}s分片)"
    
    while true; do
        # 每次迭代前清理旧数据
        cleanup_old_data
        
        # 运行perf采样
        run_perf_sampling
        
        # 错误时短暂延迟防止紧密循环
        sleep 1
    done
}

#############################################################################
# 守护进程模式
#############################################################################
daemonize() {
    log_info "以守护进程模式启动..."
    
    # 检查是否已运行
    if [[ -f "${PID_FILE}" ]]; then
        local old_pid
        old_pid=$(cat "${PID_FILE}")
        if kill -0 "${old_pid}" 2>/dev/null; then
            log_error "Profiler已在运行 (PID: ${old_pid})"
            exit 1
        else
            log_warn "发现过期PID文件，删除..."
            rm -f "${PID_FILE}"
        fi
    fi
    
    # 后台运行
    (
        echo $BASHPID > "${PID_FILE}"
        main_loop
    ) &
    
    log_info "Profiler已在后台启动 (PID: $!)"
}

#############################################################################
# 停止守护进程
#############################################################################
stop_daemon() {
    log_info "停止Profiler守护进程..."
    
    if [[ ! -f "${PID_FILE}" ]]; then
        log_warn "PID文件不存在，Profiler可能未运行"
        return 0
    fi
    
    local pid
    pid=$(cat "${PID_FILE}")
    
    if kill -0 "${pid}" 2>/dev/null; then
        log_info "终止Profiler进程 (PID: ${pid})"
        kill -TERM "${pid}"
        
        # 等待进程终止
        local count=0
        while kill -0 "${pid}" 2>/dev/null && [[ ${count} -lt 30 ]]; do
            sleep 1
            ((count++))
        done
        
        if kill -0 "${pid}" 2>/dev/null; then
            log_warn "进程未能优雅终止，强制关闭..."
            kill -9 "${pid}" 2>/dev/null || true
        fi
    else
        log_warn "进程 ${pid} 不存在"
    fi
    
    rm -f "${PID_FILE}"
    log_info "Profiler已停止"
}

#############################################################################
# 状态检查
#############################################################################
status() {
    if [[ -f "${PID_FILE}" ]]; then
        local pid
        pid=$(cat "${PID_FILE}")
        if kill -0 "${pid}" 2>/dev/null; then
            echo "Profiler正在运行 (PID: ${pid})"
            
            # 显示最近的数据文件
            echo ""
            echo "最近的perf.data文件:"
            ls -lht "${DATA_DIR}"/*.perf.data* 2>/dev/null | head -10 || echo "暂无数据文件"
            
            # 显示磁盘使用情况
            echo ""
            echo "磁盘使用情况:"
            du -sh "${DATA_DIR}" 2>/dev/null || echo "无法计算"
            
            return 0
        else
            echo "Profiler未运行 (PID文件过期)"
            return 1
        fi
    else
        echo "Profiler未运行"
        return 1
    fi
}

#############################################################################
# 使用说明
#############################################################################
usage() {
    cat << EOF
用法: $0 {start|stop|restart|status|run_once|test}

命令:
    start       - 以守护进程模式启动Profiler
    stop        - 停止Profiler守护进程
    restart     - 重启Profiler守护进程
    status      - 显示Profiler状态
    run_once    - 运行单次采样（需要perf）
    test        - 运行测试模式（无需perf，模拟采样）

配置:
    采样频率: ${SAMPLING_FREQ} Hz
    分片间隔: ${SHARD_INTERVAL} 秒
    保留时间: ${RETENTION_HOURS} 小时
    数据目录: ${DATA_DIR}
    日志目录: ${LOG_DIR}

测试模式:
    TEST_MODE=true $0 test  - 在测试模式下运行（跳过perf检查）

EOF
}

#############################################################################
# 主入口
#############################################################################
main() {
    local command="${1:-}"
    
    case "${command}" in
        start)
            setup_environment
            daemonize
            ;;
        stop)
            stop_daemon
            ;;
        restart)
            stop_daemon
            sleep 2
            setup_environment
            daemonize
            ;;
        status)
            status
            ;;
        run_once)
            setup_environment
            cleanup_old_data
            run_perf_sampling
            ;;
        test)
            export TEST_MODE=true
            setup_environment
            cleanup_old_data
            run_perf_sampling
            log_info "测试模式完成"
            ;;
        *)
            usage
            exit 1
            ;;
    esac
}

main "$@"
