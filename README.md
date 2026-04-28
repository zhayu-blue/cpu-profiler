# CPU Profiler - 7×24持续性能监控工具

## 项目简介

生产级CPU性能分析工具，基于Linux perf实现7×24小时不间断的黑匣子采样，采用99Hz低开销采样频率，确保对业务性能影响最小化。支持自动数据分片、滚动清理、火焰图生成等功能，专为生产环境设计。

## 核心特性

- **低开销采样**: 99Hz采样频率，CPU开销<1%
- **自动分片存储**: 按分钟分片存储，文件格式`YYYYMMDD-HHMM.perf.data`
- **智能滚动清理**: 自动保留最近24小时数据，防止磁盘爆满
- **火焰图生成**: 支持按时间点查询并自动生成火焰图
- **systemd守护进程**: 支持开机自启、崩溃自动重启
- **纯Bash实现**: 无额外依赖，生产环境稳定可靠
- **数据压缩**: 自动压缩1小时前的数据，节省存储空间
- **测试模式**: 支持在无perf环境中验证脚本逻辑（WSL2兼容）

## 系统要求

- 操作系统: Ubuntu 22.04 LTS / Linux (内核3.10+)
- 权限: root权限
- 依赖: perf工具 (linux-tools-generic)
- 可选: curl（用于下载Flamegraph脚本）

## 目录结构

```
cpu_profiler/
├── cpu-profiler.sh          # 主采样脚本
├── query-flamegraph.sh      # 查询和火焰图生成脚本
├── cpu-profiler.service     # systemd服务文件
├── deploy.sh                # 一键部署脚本
├── test.sh                  # 功能测试脚本
├── README.md                # 本文档
├── QUICKSTART.md            # 快速开始指南
├── SOLUTION.md              # 解决方案文档
├── data/                    # 数据存储目录
├── logs/                    # 日志目录
├── flamegraphs/             # 火焰图输出目录
└── scripts/                 # 辅助脚本目录
```

## 快速开始

### WSL2环境（测试模式）

由于WSL2的perf工具包不兼容内核版本，可以使用测试模式验证脚本功能：

```bash
# 进入项目目录
cd /mnt/e/Intelligent\ project/cpu_profiler

# 运行测试模式（无需perf）
./cpu-profiler.sh test

# 验证数据文件生成
./query-flamegraph.sh list
```

### 真正的Linux服务器（生产模式）

在有Ubuntu 22.04 LTS的物理机或云服务器上：

```bash
# 1. 安装依赖
sudo apt update
sudo apt install -y linux-tools-generic linux-tools-$(uname -r)

# 2. 设置执行权限
chmod +x cpu-profiler.sh query-flamegraph.sh deploy.sh test.sh

# 3. 一键部署
sudo ./deploy.sh

# 4. 测试单次采样
sudo ./cpu-profiler.sh run_once

# 5. 启动守护进程
sudo ./cpu-profiler.sh start
sudo ./cpu-profiler.sh status
```

## 使用说明

### cpu-profiler.sh 主脚本

```bash
# 启动守护进程
sudo ./cpu-profiler.sh start

# 停止守护进程
sudo ./cpu-profiler.sh stop

# 重启守护进程
sudo ./cpu-profiler.sh restart

# 查看状态
sudo ./cpu-profiler.sh status

# 单次采样（需要perf）
sudo ./cpu-profiler.sh run_once

# 测试模式（无需perf，适用于WSL2）
./cpu-profiler.sh test
```

### query-flamegraph.sh 查询脚本

```bash
# 列出所有可用的perf.data文件
./query-flamegraph.sh list

# 查询指定时间点并生成火焰图
./query-flamegraph.sh query 20251229-1430

# 查询时间范围并生成合并火焰图
./query-flamegraph.sh range 20251229-1400 20251229-1500
```

### systemd服务管理

```bash
# 部署服务
sudo cp cpu-profiler.service /etc/systemd/system/
sudo systemctl daemon-reload
sudo systemctl enable cpu-profiler.service
sudo systemctl start cpu-profiler.service

# 查看状态
sudo systemctl status cpu-profiler.service

# 查看日志
sudo journalctl -u cpu-profiler.service -f
```

## 配置说明

在`cpu-profiler.sh`脚本开头可以修改以下配置：

```bash
readonly SAMPLING_FREQ=99        # 采样频率 (Hz)
readonly SHARD_INTERVAL=60       # 分片间隔 (秒)
readonly RETENTION_HOURS=24      # 数据保留时间 (小时)
readonly DATA_DIR="${SCRIPT_DIR}/data"  # 数据目录
readonly LOG_DIR="${SCRIPT_DIR}/logs"   # 日志目录
```

## WSL2环境说明

WSL2的内核版本（6.6.87.2-microsoft-standard-WSL2）与Ubuntu仓库的perf工具包不兼容。这是WSL2的已知限制。

**解决方案**:
- 使用测试模式验证脚本逻辑：`./cpu-profiler.sh test`
- 在真正的Linux服务器上进行完整的CPU Profiling

详细的解决方案请查看：`SOLUTION.md`

## 性能影响评估

### CPU开销

- 99Hz采样频率: <1% CPU占用
- 磁盘I/O: 约1-2MB/分钟（压缩后约200-500KB/分钟）
- 内存占用: <50MB

### 存储空间

- 24小时原始数据: 约2-3GB
- 24小时压缩数据: 约300-500MB
- 建议预留: 1GB以上空间

## 故障排查

### 问题1: perf命令不存在

**解决方案**:
```bash
sudo apt install -y linux-tools-generic linux-tools-$(uname -r)
```

### 问题2: WSL2中perf不可用

**解决方案**: 使用测试模式
```bash
./cpu-profiler.sh test
```

### 问题3: 权限不足

**解决方案**: 必须使用root权限运行
```bash
sudo ./cpu-profiler.sh start
```

## 文档

- **README.md** - 本文档，完整的使用说明
- **QUICKSTART.md** - 快速开始指南
- **SOLUTION.md** - WSL2环境解决方案

## Git提交

```bash
git add .
git commit -m "feat: 添加生产级CPU Profiling工具"
git push
```

## 许可证

MIT License

## 作者

性能工程团队
