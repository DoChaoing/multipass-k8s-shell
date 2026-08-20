# 在 macOS 上用 Multipass 搭建三节点 Kubernetes 开发集群

一套可重复执行的本地 Kubernetes 教程和脚本。在 macOS 上通过 Multipass 创建 3 台 Ubuntu 虚拟机，使用 `kubeadm + containerd + Flannel` 组建集群，并可选安装 Headlamp Web UI 与 Metrics Server。

已在以下环境实际验证：

- macOS / Apple Silicon（arm64）
- Multipass 1.16.3
- Ubuntu 24.04 LTS
- Kubernetes 1.36.3
- containerd 2.2.1
- Flannel 0.28.8
- Headlamp 0.44.0
- Metrics Server 0.9.0

脚本同时兼容 Intel Mac；Ubuntu 和 Kubernetes 会自动下载对应 CPU 架构的软件包与镜像。

## 集群架构

| 虚拟机 | 角色 | CPU | 内存 | 磁盘 |
|---|---|---:|---:|---:|
| `k8s-master` | control-plane | 8 | 16 GB | 60 GB |
| `k8s-node1` | worker | 4 | 8 GB | 50 GB |
| `k8s-node2` | worker | 4 | 8 GB | 50 GB |

Pod 网段默认为 `10.244.0.0/16`，Service 网段默认为 `10.96.0.0/12`。所有参数均可在 [`config.env`](config.env) 调整。

> 三台虚拟机的内存上限合计 32 GB。建议 Mac 至少有 36 GB 可用内存和约 160 GB 可用磁盘；资源不足时请先降低 `config.env` 中的配置。

## 1. 安装 Multipass

```bash
brew install --cask multipass
multipass version
multipass list
```

如果首次运行提示权限或后台服务问题，请启动一次 Multipass 图形应用，再重新执行命令。

## 2. 获取项目并配置

```bash
git clone https://github.com/DoChaoing/multipass-k8s-shell.git
cd multipass-k8s
```

按 Mac 的实际资源修改 `config.env`。如需固定 Kubernetes 小版本通道：

```bash
K8S_MINOR=v1.36
```

留空时，脚本从 Kubernetes 官方 `stable.txt` 自动选择当前稳定小版本。已经初始化的集群不会自动跨小版本升级。

## 3. 创建集群

```bash
./scripts/up.sh
```

脚本将依次完成：

1. 创建 1 台 control-plane 和 2 台 worker 虚拟机。
2. 关闭 swap，加载 `overlay`、`br_netfilter`，配置内核转发参数。
3. 安装 containerd，并启用 `SystemdCgroup`。
4. 从 Kubernetes 官方软件源安装并锁定 kubelet、kubeadm、kubectl。
5. 通过 kubeadm 初始化 control-plane。
6. 安装 Flannel，并让两台 worker 加入集群。
7. 将 kubeconfig 安全复制到 `artifacts/kubeconfig`。
8. 等待全部节点进入 `Ready` 状态。

首次执行需要下载 Ubuntu、系统软件包和容器镜像。脚本可重复执行：已有虚拟机会被复用，已初始化或已加入的节点会跳过对应步骤。

## 4. 验证和使用

无需在 Mac 上安装 kubectl：

```bash
./scripts/status.sh
./scripts/kubectl.sh get nodes -o wide
./scripts/kubectl.sh get pods -A
```

如果 Mac 已安装 kubectl：

```bash
export KUBECONFIG="$PWD/artifacts/kubeconfig"
kubectl get nodes
```

也可以进入 master 节点：

```bash
multipass shell k8s-master
kubectl get nodes
```

在 master 上不要使用 `sudo kubectl`。root 用户默认没有 kubeconfig，会导致 kubectl 错误访问 `localhost:8080`。确实需要 sudo 时使用：

```bash
sudo KUBECONFIG=/etc/kubernetes/admin.conf kubectl get nodes
```

## 5. 安装资源指标

Metrics Server 为 `kubectl top` 和 Headlamp CPU/内存图表提供数据：

```bash
./scripts/install-metrics-server.sh
./scripts/kubectl.sh top nodes
```

Multipass 中 kubelet 的 serving certificate 通常不包含虚拟机 IP SAN，因此脚本为 Metrics Server 启用了 `--kubelet-insecure-tls`。它仅适合隔离的本地开发环境，不应照搬到生产集群。

## 6. 安装 Headlamp Web UI

```bash
./scripts/install-headlamp.sh
```

默认访问地址为 `http://<master-ip>:30080`。安装脚本会显示一个 24 小时有效的登录 Token。过期后重新生成：

```bash
# default 命名空间可读写，其他非敏感资源只读
./scripts/headlamp-admin-token.sh

# 全集群只读账号
./scripts/headlamp-token.sh
```

`headlamp-admin` 的权限设计：

- 可以创建、修改和删除 `default` 命名空间中的工作负载。
- 可以查看所有命名空间中由 Kubernetes 内置 `view` 角色覆盖的非敏感资源。
- 可以只读查看 Node、Metrics、CRD 定义、IngressClass 和 JobSet。
- 不能读取 Secret、修改集群级 RBAC、修改或删除 Node、修改 CRD，或修改其他命名空间。

Headlamp 在浏览器控制台中可能探测已被 Kubernetes 移除的旧 API，例如 `apiextensions.k8s.io/v1beta1` 和 `extensions/v1beta1`。这些请求返回 404 属于兼容性探测；只要对应的 `v1` 请求成功，就不影响使用。

卸载 Headlamp：

```bash
./scripts/uninstall-headlamp.sh
```

## 暂停、恢复和删除

暂停集群不会删除数据：

```bash
multipass stop k8s-master k8s-node1 k8s-node2
multipass start k8s-master k8s-node1 k8s-node2
```

恢复后运行 `./scripts/status.sh`。Multipass 实例 IP 在重启后可能改变；如果 control-plane IP 改变，证书和 kubeconfig 中的地址不会自动更新，此时建议重建集群。

永久删除三台集群虚拟机：

```bash
./scripts/down.sh
```

脚本会要求二次确认，并保留本机 `artifacts/` 目录。删除前请自行备份需要保留的数据。

## 常见问题

### kubectl 访问 localhost:8080

```text
couldn't get current server API group list
dial tcp [::1]:8080: connect: connection refused
```

原因是当前用户未加载 kubeconfig。优先使用 `./scripts/kubectl.sh`，或者设置：

```bash
export KUBECONFIG="$PWD/artifacts/kubeconfig"
```

### 节点长时间 NotReady

```bash
./scripts/kubectl.sh get pods -A
multipass exec k8s-master -- sudo journalctl -u kubelet --no-pager -n 100
```

重点检查 Flannel Pod、containerd、网络访问和虚拟机 IP 是否变化。

### Headlamp 显示 Forbidden

先确认使用的是管理员 Token：

```bash
./scripts/headlamp-admin-token.sh
```

权限调整会实时生效，通常不需要重新生成 Token；如果浏览器保留旧会话，可退出后重新登录。

### 主机资源不足

停止集群并调低 `config.env` 只会影响新创建的虚拟机。Multipass 不会通过重新运行 `up.sh` 自动缩小已有实例，通常需要运行 `down.sh` 后重建。

## 项目文件

| 文件 | 用途 |
|---|---|
| `config.env` | 虚拟机资源、版本通道和网络配置 |
| `scripts/up.sh` | 创建虚拟机并组建 Kubernetes 集群 |
| `scripts/provision-node.sh` | 配置 Linux、containerd 和 Kubernetes 组件 |
| `scripts/kubectl.sh` | 通过 master 执行 kubectl |
| `scripts/status.sh` | 查看虚拟机、节点和系统 Pod 状态 |
| `scripts/down.sh` | 删除整个 Multipass 集群 |
| `scripts/install-metrics-server.sh` | 安装 Metrics Server |
| `k8s/headlamp.yaml` | Headlamp、ServiceAccount 与最小化 RBAC |
| `scripts/install-headlamp.sh` | 安装 Headlamp |
| `scripts/headlamp-admin-token.sh` | 生成管理 Token |
| `scripts/headlamp-token.sh` | 生成只读 Token |
| `scripts/uninstall-headlamp.sh` | 卸载 Headlamp |

## 安全说明

- `artifacts/kubeconfig` 包含集群管理员客户端证书，已通过 `.gitignore` 排除，禁止提交或分享。
- Headlamp 使用 HTTP NodePort，仅适合本机隔离网络；不要直接暴露到公共网络。
- 登录 Token 不写入仓库，默认 24 小时过期。
- 本项目用于本地开发学习，不是生产级高可用方案：control-plane 和 etcd 都是单节点。

## 参考资料

- [Multipass 文档](https://documentation.ubuntu.com/multipass/)
- [使用 kubeadm 创建集群](https://kubernetes.io/docs/setup/production-environment/tools/kubeadm/create-cluster-kubeadm/)
- [安装 kubeadm](https://kubernetes.io/docs/setup/production-environment/tools/kubeadm/install-kubeadm/)
- [containerd 运行时配置](https://kubernetes.io/docs/setup/production-environment/container-runtimes/)
- [Flannel](https://github.com/flannel-io/flannel)
- [Metrics Server](https://github.com/kubernetes-sigs/metrics-server)
- [Headlamp](https://headlamp.dev/docs/latest/installation/in-cluster/)
