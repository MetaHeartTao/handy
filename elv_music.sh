#!/usr/bin/env elvish

use path

var gap-seconds = 5   # 每首歌之间的间隔秒数，例如 2、3、6

# 默认音乐目录（运行时不带参数，就播放这个目录）
var default-music-dir = '/home/truth/音乐/我的音乐'

# 带了参数就用参数，没带就用默认目录
var target-dir = $default-music-dir
if (> (count $args) 0) {
    set target-dir = $args[0]
}

# 检查目录是否存在
if (not (path:is-dir $target-dir)) {
    printf "错误: 路径 '%s' 不存在！\n" $target-dir >&2
    exit 1
}

echo
echo '🎵 正在启动: mpv播放器'
echo '📂 播放目录: '$target-dir
echo '⏱️ 切换间隔: '$gap-seconds' 秒'
echo '--------------------------------------------'

# mpv 的 Lua 脚本：每首歌加载前，暂停 gap-seconds 秒再继续
var lua-code = 'mp.add_hook("on_load", 50, function(hook)
    hook:defer()
    mp.add_timeout('$gap-seconds', function() hook:cont() end)
end)'

# Elvish 不支持 <(...)，改成写进一个临时 .lua 文件，用完删掉
var tmp = (e:mktemp --suffix=.lua)
print $lua-code > $tmp

try {
    # --no-video          只播放音频
    # --shuffle           随机播放（想按顺序播放就删掉这一行）
    # --gapless-audio=no  关掉无缝衔接，间隔才会出现
    # --loop-playlist=inf 整个列表无限循环
    # 传入目录时，mpv 默认会递归读取子目录里的音频文件
    e:mpv --no-video --shuffle --gapless-audio=no --loop-playlist=inf ^
        --script=$tmp $target-dir
} finally {
    e:rm -f $tmp
}
