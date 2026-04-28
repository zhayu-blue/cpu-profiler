#!/bin/bash
#############################################################################
# 一键部署脚本 - CPU Profiler
# 自动安装依赖、配置环境、测试功能
#############################################################################

set -e

echo "======================================"
echo "CPU Profiler 一键部署脚本"
echo "======================================"

# 检查是否为root用户
if [[ $EUID -ne 0 ]]; then
   echo "错误: 此脚本需要root权限运行"
   echo "请使用: sudo $0"
   exit 1
fi

# 1. 更新软件包列表
echo ""
echo "[1/6] 更新软件包列表..."
apt update

# 2. 安装perf工具
echo ""
echo "[2/6] 安装perf工具..."
apt install -y linux-tools-generic linux-tools-$(uname -r) || {
    echo "警告: 无法安装特定内核版本的perf工具，尝试通用版本..."
    apt install -y linux-tools-generic
}

# 3. 安装curl（用于下载Flamegraph脚本）
echo ""
echo "[3/6] 安装curl..."
apt install -y curl

# 4. 验证perf安装
echo ""
echo "[4/6] 验证perf安装..."
if perf --version; then
    echo "✓ perf安装成功"
else
    echo "✗ perf安装失败"
    exit 1
fi

# 5. 设置脚本执行权限
echo ""
echo "[5/6] 设置脚本执行权限..."
SCRIPT_DIR="/mnt/e/Intelligent project/cpu_profiler"
chmod +x "${SCRIPT_DIR}/cpu-profiler.sh"
chmod +x "${SCRIPT_DIR}/query-flamegraph.sh"
echo "✓ 脚本权限设置完成"

# 6. 测试perf权限
echo ""
echo "[6/6] 测试perf权限..."
TEST_FILE="/tmp/test-perf.data"
if perf record -F 99 -a -g -o "${TEST_FILE}" -- sleep 1; then
    echo "✓ perf权限测试通过"
    rm -f "${TEST_FILE}"
else
    echo "✗ perf权限测试失败"
    exit 1
fi

echo ""
echo "======================================"
echo "部署完成！"
echo "======================================"
echo ""
echo "下一步操作:"
echo "1. 测试单次采样: sudo ./cpu-profiler.sh run_once"
echo "2. 启动守护进程: sudo ./cpu-profiler.sh start"
echo "3. 部署systemd服务: sudo cp cpu-profiler.service /etc/systemd/system/ && sudo systemctl daemon-reload"
echo ""
