# Hermes 技能同步 · 拉取端引导器（公开仓，不含任何技能内容/密钥）

其他电脑（学校 Ubuntu / 家里笔记本）用它把本机 Hermes 的技能库持续同步更新。

## 机制

```
本机(主力) skills/ ──每30分钟自动推──> 私有仓 hermes-skills ──各机每30分钟自动拉──> 各机 Hermes skills/
```

- 技能真身在**私有仓** `dapengzhanchi141345/hermes-skills`（default 全技能树 + 28 专家 profile）
- 本公开仓只放拉取脚本（`skills_sync_pull.sh`），零内容零密钥
- cron 每次先拉最新脚本再跑，**脚本本身的升级也是自动的**

## 一次性安装（每台目标机跑一次）

### 第 1 步：创建 PAT（浏览器，30 秒）

1. 打开 `https://github.com/settings/tokens`（左上角头像 → Settings → Developer settings → Fine-grained personal access tokens）
2. 点 **Generate new token**，名字写 `skills-sync`
3. 仓库权限：选 **Only select repositories** → 勾 `hermes-skills` → 权限 **Contents: Read only**
4. 点 **Generate token**，复制 `github_pat_...` 那串（只显示一次）

### 第 2 步：终端跑一行

```bash
curl -sL https://raw.githubusercontent.com/dapengzhanchi141345/hermes-sync-puller/main/skills_sync_pull.sh -o /tmp/sp.sh && bash /tmp/sp.sh --install --pat <你的PAT> --hermes-home <该机的hermes目录>
```

- `<该机的hermes目录>` = 那台机器上 Hermes 安装根目录（里面有 `skills/` 子目录的那个；不确定就不带 `--hermes-home`，脚本会按常见路径自动找）
- 看到 `✔ 技能同步完成` + `✔ 已安装：cron 每30分钟自动拉取` 即成

### 装完后（无需再管）

- 每 30 分钟自动：git pull 私有仓 → 解包到本机 skills/ 和已存在的 profile skills/
- 查状态：`cat ~/.hermes-skills-sync/last_sync`（最近一次同步时间）、`tail ~/.hermes-skills-sync/cron.log`
- 手动同步一次：`bash ~/.hermes-skills-sync/pull.sh`

## 故障速查

| 现象 | 原因/解决 |
|---|---|
| clone 401/403 | PAT 失效或权限不够 → 重新生成，重跑安装行 |
| 学校网拉不动 | 该网段到 github 的 443 被限 → 看 `~/.hermes-skills-sync/sync.log`；临时用手机热点跑一次 |
| 解包 0 项 | 本机 hermes 目录填错（`--hermes-home` 指错）→ 重跑安装行 |
| 某 profile 没同步 | 本机没有那个 profile 目录就故意跳过（日志有"跳过 profile"行） |

李彦明 15684394135
