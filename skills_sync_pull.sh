#!/usr/bin/env bash
# ============================================================
# Hermes 技能同步 · 拉取端（学校/家里 等"其他电脑"用）
# 机制：本脚本(公开仓 hermes-sync-puller) 是引导器；
#       私有仓 hermes-skills 是技能真身；
#       拉下来后按目录解包到本机 Hermes 的 skills/ 与各 profile 的 skills/。
#
# 一次性安装（每台机器跑一次）：
#   bash skills_sync_pull.sh --install --pat <你的PAT> --hermes-home <该机的hermes目录>
#   例： bash skills_sync_pull.sh --install --pat github_pat_xxx --hermes-home /home/teacher/workbuddy/hermes
# 手动拉一次（已装好）：
#   bash skills_sync_pull.sh
# 装完自动注册 crontab：每30分钟自动拉取+解包。
# ============================================================
set -u
SELF="$HOME/.hermes-skills-sync"
CONF="$SELF/config.env"
REPO_OWNER="dapengzhanchi141345"
REPO_NAME="hermes-skills"

PAT=""; HERMES_HOME=""; INSTALL=0; NO_UPLOAD=0
while [ $# -gt 0 ]; do
  case "$1" in
    --pat) PAT="$2"; shift 2;;
    --hermes-home) HERMES_HOME="$2"; shift 2;;
    --install) INSTALL=1; shift;;
    --no-upload) NO_UPLOAD=1; shift;;
    -h|--help) grep '^#' "$0" | head -14; exit 0;;
    *) echo "未知参数: $1"; exit 2;;
  esac
done

# ---------- 已装过则读配置 ----------
if [ "$INSTALL" = "0" ] && [ -f "$CONF" ]; then
  # shellcheck disable=SC1090
  . "$CONF"
fi

# ---------- 自动找 hermes 目录 ----------
if [ -z "${HERMES_HOME:-}" ]; then
  for c in "$HOME/workbuddy/国外模型/hermes" "$HOME/workbuddy/hermes" "$HOME/.hermes" "$HOME/hermes" "$HOME/agent/hermes"; do
    if [ -d "$c/skills" ]; then HERMES_HOME="$c"; break; fi
  done
fi
if [ -z "${HERMES_HOME:-}" ]; then
  echo "✘ 没找到 Hermes 目录（需含 skills/ 子目录）。请加 --hermes-home /path/to/hermes 重跑。"
  exit 1
fi

# ---------- PAT ----------
if [ -n "$PAT" ]; then
  GIT_URL="https://${PAT}@github.com/${REPO_OWNER}/${REPO_NAME}.git"
fi
if [ -z "${GIT_URL:-}" ]; then
  echo "✘ 无 PAT。首次安装请加 --pat <PAT>（GitHub 个人令牌，只读该仓库权限即可）。"
  exit 1
fi

# ---------- 拉仓库 ----------
mkdir -p "$SELF"
if [ -d "$SELF/repo/.git" ]; then
  if ! git -C "$SELF/repo" pull --ff-only >> "$SELF/sync.log" 2>&1; then
    echo "✘ git pull 失败（PAT 失效/网络断？），看 $SELF/sync.log"
    exit 1
  fi
else
  if ! git clone --depth 1 "$GIT_URL" "$SELF/repo" >> "$SELF/sync.log" 2>&1; then
    echo "✘ git clone 失败：检查 PAT 是否正确、学校网能否到 github.com"
    exit 1
  fi
fi

# ---------- 解包到本机 Hermes ----------
SKILLS_DST="$HERMES_HOME/skills"
mkdir -p "$SKILLS_DST"
copied=0
for item in "$SELF/repo"/*; do
  b=$(basename "$item")
  case "$b" in
    .gitignore|.curator_ledger.jsonl|sync|.git) continue;;
    profiles)
      # profile 级技能：只同步本机存在的 profile
      if [ -d "$HERMES_HOME/profiles" ]; then
        for p in "$item"/*/; do
          pname=$(basename "$p")
          if [ -d "$HERMES_HOME/profiles/$pname" ]; then
            mkdir -p "$HERMES_HOME/profiles/$pname/skills"
            cp -r "${p%/}"/* "$HERMES_HOME/profiles/$pname/skills/" 2>/dev/null
            copied=$((copied+1))
          else
            echo "  跳过 profile $pname（本机无此 profile）"
          fi
        done
      fi
      continue;;
  esac
  if [ -d "$item" ]; then
    cp -r "${item%/}"/* "$SKILLS_DST/" 2>/dev/null
    copied=$((copied+1))
  fi
done

TS=$(date '+%Y-%m-%d %H:%M:%S')
echo "$TS" > "$SELF/last_sync"
echo "$TS 解包 $copied 项 -> $SKILLS_DST ($(cd "$HERMES_HOME" && pwd))" >> "$SELF/sync.log"
echo "✔ 技能同步完成（$TS），解包 $copied 项，落在 $SKILLS_DST"

# ============================================================
# 上传端：把本机技能的新增/修改 传回私有仓 upstream 分支
# 主力机每 30 分钟聚合 upstream -> 合进 main 再分发全网。
# 规则：新文件采纳；同名文件主力机优先；只增删本机没有的不动。
# 用 --no-upload 关闭本机上传。
# ============================================================
if [ "$NO_UPLOAD" = "0" ]; then
  UP="$SELF/repo-up"
  if [ ! -d "$UP/.git" ]; then
    if ! git clone --depth 1 "$GIT_URL" "$UP" >> "$SELF/sync.log" 2>&1; then
      echo "△ upstream 仓 clone 失败，本轮跳过上传（看 $SELF/sync.log）"; UP=""
    fi
  fi
  if [ -n "$UP" ]; then
    if git -C "$UP" show-ref --verify --quiet refs/remotes/origin/upstream; then
      git -C "$UP" fetch origin >> "$SELF/sync.log" 2>&1
      git -C "$UP" checkout -B upstream origin/upstream >> "$SELF/sync.log" 2>&1
    else
      # 首次：以 main 树为基底建 upstream，保证日后合并有共同祖先
      git -C "$UP" checkout -B upstream origin/main >> "$SELF/sync.log" 2>&1
    fi
    # 暂存本机技能树（只增/改，不删别人贡献）
    cp -r "$SKILLS_DST"/. "$UP/" 2>/dev/null
    if [ -d "$HERMES_HOME/profiles" ]; then
      for p in "$HERMES_HOME/profiles"/*/; do
        pname=$(basename "$p")
        if [ -d "$p/skills" ]; then
          mkdir -p "$UP/profiles/$pname"
          cp -r "$p/skills/." "$UP/profiles/$pname/" 2>/dev/null
        fi
      done
    fi
    git -C "$UP" add -A
    if ! git -C "$UP" diff --cached --quiet; then
      git -C "$UP" commit -m "skills upload from $(hostname) $(date '+%Y-%m-%d %H:%M')" >> "$SELF/sync.log" 2>&1
      if git -C "$UP" push origin upstream >> "$SELF/sync.log" 2>&1; then
        echo "✔ 本机技能改动已上传 upstream（$(hostname)，下轮主力机聚合分发）"
      else
        echo "△ 上传失败：PAT 需要 Contents 读+写 权限（GitHub 设置-令牌 里把该令牌权限升成 read+write 即可）"
      fi
    else
      echo "（本机无新技能改动，未上传）"
    fi
  fi
fi

# ---------- 首次安装：写配置 + 注册 cron ----------
if [ "$INSTALL" = "1" ]; then
  cat > "$CONF" <<EOF
HERMES_HOME='$HERMES_HOME'
GIT_URL='https://github.com/${REPO_OWNER}/${REPO_NAME}.git'
# PAT 不落明文：存在 git 标准凭证文件 ~/.git-credentials（权限600）
EOF
  # token 存 git 标准凭证文件（全局，两个 clone 目录都受益），remote URL 保持无 token
  if ! grep -q "github.com" "$HOME/.git-credentials" 2>/dev/null; then
    echo "https://${PAT}@github.com" >> "$HOME/.git-credentials"
  fi
  chmod 600 "$HOME/.git-credentials" 2>/dev/null
  git config --global credential.helper store 2>/dev/null
  git -C "$SELF/repo" config credential.helper 'store' 2>/dev/null
  git -C "$SELF/repo" remote set-url origin "https://github.com/${REPO_OWNER}/${REPO_NAME}.git"

  CRONLINE="*/30 * * * * curl -sL https://raw.githubusercontent.com/${REPO_OWNER}/hermes-sync-puller/main/skills_sync_pull.sh -o $SELF/pull.sh && bash $SELF/pull.sh >> $SELF/cron.log 2>&1"
  if command -v crontab >/dev/null 2>&1; then
    ( crontab -l 2>/dev/null | grep -v "hermes-sync-puller" ; echo "$CRONLINE" ) | crontab -
    echo "✔ 已安装：cron 每30分钟自动拉取+上传；配置在 $CONF；日志 $SELF/cron.log"
  else
    echo "△ 本机没有 crontab（Windows 机）：未注册自动同步；手动跑 bash $SELF/pull.sh 即可。Linux 机不受影响。"
  fi
  echo "  手动查最近一次同步: cat $SELF/last_sync"
fi
