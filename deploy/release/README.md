# Union Link · Linux x86_64 部署包

GitHub Actions 的 **Release server ZIP** 在手动运行时为所有 `release/` 分支各生成一个 ZIP。新分支包含工作流时，推送只打包当前提交。合入默认分支后每 6 小时检查一次旧分支，补齐尚无有效包的版本。下载 **Artifacts** 中所需的版本，核对 `BUILD.txt` 的分支和提交。包保留 14 天。

## 首次启动 Web

目标机需要 Docker Engine 和 Compose v2 或更高版本。将 ZIP 解压至独立目录。镜像已包含 Node.js 24、Next.js 生产构建、Prisma 客户端、数据库迁移和应用脚本，无需在服务器上执行 npm 或构建镜像。

```sh
sha256sum -c SHA256SUMS
docker load -i union-link.tar
mkdir -p keys
(umask 077; cp -n web.env.example web.env)
```

启动前完成以下配置。

1. 按 `BRANCH.md` 准备匹配版本的 PostgreSQL、受限角色、数据库迁移和私有对象存储。升级前备份数据库。迁移和管理员初始化由运维单独执行，Web 不会自动修改数据库结构。
2. 编辑 `web.env`，替换示例值，至少配置 APP_ORIGIN、三条 Web 数据库连接及对象存储。容器内的 127.0.0.1 指向自身，请使用容器可达的数据库地址。不要把管理员、迁移或 Worker 凭据放进 Web 环境文件。
3. 将部署使用的 Ed25519 签名密钥以 `keys/ed25519.pem` 只读提供给容器用户 UID 1000。限制文件权限。已有环境必须沿用原有签名密钥，不能使用 SSH 登录密钥。配置文件与密钥均由运维保管。
4. `docker compose up -d --pull never` 后用 `docker compose logs --tail 60 web` 检查。宿主机监听 `127.0.0.1:3001`，由宿主机 HTTPS 反向代理转发。使用容器化网关时请接入共同的 Docker 网络，转发到 `web:3001`。

后续升级可在同一部署目录替换包内文件并重新校验、加载和启动。保留自己的 `web.env` 和 `keys/`。所有版本共用 Compose 项目名和宿主机端口，默认只运行一个版本。

## Worker 与维护命令

Compose 默认仅启动 Web。镜像内保留 `npm run worker`、`npm run db:deploy` 等入口。使用单独的维护环境文件执行迁移，例如在已配置角色并备份后运行以下命令。

```sh
image=$(sed -n 's/^image=//p' BUILD.txt)
docker run --rm --env-file /etc/union-link/migration.env "$image" npm run db:deploy
```

此处 Docker 的 env 文件使用无引号的 `KEY=value` 格式。后台上传处理、扫描及组包还需要独立配置 Worker 和相应沙箱运行环境，详见对应版本说明。镜像不含宿主机 Docker daemon、gVisor 或执行镜像，Web 无需挂载 Docker socket。
