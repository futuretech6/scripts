# 先 rsync 到本地临时目录，再从本地 rsync 到目标服务器。
# 加载：source /home/ulysses/Git/scripts/rsync-via-local.sh
# 用法：rsync-via-local user@src:/src/path [user@src:/src/path ...] user@dst:/dst/path
# 最后一个参数是目标；多个源需位于同一主机，目标应为目录。
# 要求：本机和两端安装 rsync，本机能分别 SSH 登录两端，并有足够缓存空间。
# 两端地址和 SSH 配置均从本机解析；源路径末尾的 / 表示复制目录内容。
# 符号链接会复制为其指向的实际文件或目录。
# 成功后删除缓存；失败或中断时保留缓存。可用 TMPDIR 指定缓存所在目录。
rsync-via-local() (
    if (( $# < 2 )); then
        echo "用法：rsync-via-local user@src:/src/path [user@src:/src/path ...] user@dst:/dst/path" >&2
        return 2
    fi

    local cache completed=0 destination="${!#}"
    local -a source_args=("${@:1:$#-1}") sources
    cache=$(mktemp -d "${TMPDIR:-/tmp}/rsync-via-local.XXXXXXXX") || return
    trap 'if (( completed )); then
        rm -rf -- "$cache"
    else
        printf "传输未完成，本地缓存保留在：%s\n" "$cache" >&2
    fi' EXIT

    printf '本地缓存：%s\n' "$cache" >&2
    rsync -avzL -h --info=progress2 -s -e ssh -- "${source_args[@]}" "$cache/" || return

    if (( ${#source_args[@]} > 1 )) || [[ "$1" == */ ]]; then
        sources=("$cache/")
    else
        # 包含隐藏文件；在子 Shell 内设置，不影响调用者。
        shopt -s dotglob nullglob
        sources=("$cache"/*)
        if (( ${#sources[@]} == 0 )); then
            printf '源端没有可上传的条目，停止同步。\n' >&2
            return 1
        fi
    fi

    rsync -avzL -h --info=progress2 -s -e ssh -- "${sources[@]}" "$destination" || return
    completed=1
)

# Tab 补全：SSH 主机名和远端路径（依赖 bash-completion 2.12+）。
# 远端路径通过 SSH 查询，需要免交互认证。
_rsync-via-local-complete() {
    local cur prev words cword comp_args
    declare -F _comp_initialize >/dev/null || return
    _comp_initialize -n : -- "$@" || return
    (( cword >= 1 )) || return

    if [[ "$cur" == *:* ]]; then
        # -s 已保护传输参数，补全只需一层 Shell 转义。
        _comp_compgen -x scp remote_files -l
    else
        _comp_compgen_known_hosts -c -a
    fi
}
complete -o nospace -F _rsync-via-local-complete rsync-via-local
