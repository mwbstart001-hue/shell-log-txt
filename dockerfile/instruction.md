# 批量文件格式转换与备份脚本 - Docker 容器化说明文档

## 项目概述

本项目实现了一个功能完善的 Shell 脚本工具，用于批量将 `.txt` 文件转换为 `.md` 格式，并自动完成备份、日志统计等功能。现已完成 Docker 容器化部署。

## 功能特性

1. **批量文件转换**：自动扫描指定目录下所有 `.txt` 文本文件，批量转换为 `.md` 格式
2. **Markdown 头部信息**：为每个转换后的文件自动添加标准 Markdown 标题、创建时间、文件来源信息
3. **智能备份**：自动备份原始 `.txt` 文件到指定备份目录，按日期分文件夹存储
4. **统计报告**：统计转换成功/失败的文件数量，生成转换日志报告
5. **参数支持**：支持 `-b` 参数指定备份目录，默认备份到 `./backup/YYYYMMDD/` 目录

## 目录结构

```
dockerfile/
├── instruction.md                    # 本文档
└── environment/                      # 运行环境配置目录
    ├── Dockerfile                    # Docker 镜像构建文件
    └── repo/                         # 完整项目源码目录
        ├── src/                      # 项目源代码
        │   └── convert.sh            # 主脚本文件
        └── pom.xml                   # Maven 配置文件（用于标准化构建流程）
```

## Docker 构建与运行

### 构建镜像

```bash
cd dockerfile/environment
docker build -t txt2md-converter .
```

### 运行容器

```bash
# 基本运行
docker run --rm -v /your/data/dir:/data txt2md-converter

# 指定备份目录
docker run --rm -v /your/data/dir:/data txt2md-converter -b /backup /data
```

### 容器内置命令

```bash
# 查看帮助
docker run --rm txt2md-converter -h

# 查看版本
docker run --rm txt2md-converter -v
```

## 优化建议

1. **增加递归处理**：添加 `-r` 参数支持递归处理子目录下的文件
2. **多格式支持**：支持更多输入格式（如 `.doc`, `.docx`）
3. **并行处理**：支持多进程并行转换，提高大数量文件处理效率
4. **配置文件**：支持 YAML/JSON 配置文件，预设转换规则
5. **Web UI**：提供简单的 Web 界面进行文件上传和转换
