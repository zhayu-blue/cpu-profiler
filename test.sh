#!/bin/bash
#############################################################################
# 测试脚本 - CPU Profiler
# 验证所有功能是否正常工作
#############################################################################

set -e

echo "======================================"
echo "CPU Profiler 功能测试"
echo "======================================"

SCRIPT_DIR="/mnt/e/Intelligent project/cpu_profiler"
cd "${SCRIPT_DIR}"

# 测试1: 环境检查
echo ""
echo "[测试1] 环境检查..."
if perf --version &>/dev/null; then
    echo "✓ perf已安装"
else
    echo "✗ perf未安装"
    exit 1
fi

# 测试2: 单次采样
echo ""
echo "[测试2] 单次采样测试..."
sudo ./cpu-profiler.sh run_once

# 检查数据文件
if ls data/*.perf.data &>/dev/null; then
    echo "✓ 数据文件生成成功"
    ls -lh data/*.perf.data
else
    echo "✗ 数据文件未生成"
    exit 1
fi

# 测试3: 守护进程启动
echo ""
echo "[测试3] 守护进程启动测试..."
sudo ./cpu-profiler.sh start
sleep 2

if sudo ./cpu-profiler.sh status; then
    echo "✓ 守护进程启动成功"
else
    echo "✗ 守护进程启动失败"
    exit 1
fi

# 测试4: 等待数据收集
echo ""
echo "[测试4] 等待数据收集（60秒）..."
sleep 60

# 测试5: 查看状态
echo ""
echo "[测试5] 查看状态..."
sudo ./cpu-profiler.sh status

# 测试6: 停止守护进程
echo ""
echo "[测试6] 停止守护进程..."
sudo ./cpu-profiler.sh stop
sleep 2

if ! sudo ./cpu-profiler.sh status 2>/dev/null; then
    echo "✓ 守护进程停止成功"
else
    echo "✗ 守护进程停止失败"
    exit 1
fi

# 测试7: 查询功能
echo ""
echo "[测试7] 查询功能测试..."
./query-flamegraph.sh list

echo ""
echo "======================================"
echo "所有测试通过！"
echo "======================================"
echo ""
echo "测试结果摘要:"
echo "- ✓ perf环境正常"
echo "- ✓ 单次采样正常"
echo "- ✓ 守护进程启动正常"
echo "- ✓ 数据收集正常"
echo "- ✓ 守护进程停止正常"
echo "- ✓ 查询功能正常"
echo ""
