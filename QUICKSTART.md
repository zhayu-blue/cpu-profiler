# 快速开始指南

## WSL环境部署步骤

### 1. 进入WSL Ubuntu环境

```powershell
# 在Windows PowerShell或CMD中执行
wsl
```

### 2. 进入项目目录

```bash
cd /mnt/e/Intelligent\ project/cpu_profiler
```

### 3. 一键部署

```bash
# 运行部署脚本（自动安装依赖）
sudo ./deploy.sh
```

### 4. 功能测试

```bash
# 运行测试脚本（验证所有功能）
sudo ./test.sh
```

### 5. 部署systemd服务（可选）

```bash
# 复制服务文件
sudo cp cpu-profiler.service /etc/systemd/system/

# 重新加载systemd配置
sudo systemctl daemon-reload

# 启用开机自启
sudo systemctl enable cpu-profiler.service

# 启动服务
sudo systemctl start cpu-profiler.service

# 查看服务状态
sudo systemctl status cpu-profiler.service
```

## 手动部署（如果自动部署失败）

### 安装perf工具

```bash
sudo apt update
sudo apt install -y linux-tools-generic linux-tools-$(uname -r)
```

### 设置执行权限

```bash
chmod +x cpu-profiler.sh query-flamegraph.sh deploy.sh test.sh
```

### 验证环境

```bash
# 检查perf版本
perf --version

# 测试perf权限
sudo perf record -F 99 -a -g -o /tmp/test.perf.data -- sleep 1
sudo rm /tmp/test-perf.data
```

### 测试运行

```bash
# 单次采样测试
sudo ./cpu-profiler.sh run_once

# 查看生成的数据文件
ls -lh data/

# 启动守护进程
sudo ./cpu-profiler.sh start

# 查看状态
sudo ./cpu-profiler.sh status

# 停止守护进程
sudo ./cpu-profiler.sh stop
```

## 常见问题

### Q: WSL中perf命令不存在

**A**: WSL默认不包含perf工具，需要手动安装：

```bash
sudo apt update
sudo apt install -y linux-tools-generic
```

### Q: perf权限不足

**A**: 必须使用sudo运行：

```bash
sudo ./cpu-profiler.sh start
```

### Q: systemd在WSL中不可用

**A**: WSL默认不包含systemd，可以：

1. 使用守护进程模式：`sudo ./cpu-profiler.sh start`
2. 或者安装systemd支持（需要配置WSL）

### Q: 火焰图生成失败

**A**: 检查网络连接，需要下载Flamegraph脚本：

```bash
mkdir -p scripts
curl -L https://raw.githubusercontent.com/brendangregg/FlameGraph/master/flamegraph.pl -o scripts/flamegraph.pl
curl -L https://raw.githubusercontent.com/brendangregg/FlameGraph/master/stackcollapse-perf.pl -o scripts/stackcollapse-perf.pl
chmod +x scripts/*.pl
```

## 验证部署成功

运行以下命令验证部署：

```bash
# 1. 检查脚本权限
ls -l *.sh

# 2. 检查perf安装
perf --version

# 3. 运行单次采样
sudo ./cpu-profiler.sh run_once

# 4. 检查数据文件
ls -lh data/

# 5. 查看日志
cat logs/cpu-profiler.log
```

如果以上步骤都成功，说明部署完成！
