#!/usr/bin/env python
# coding: utf-8
"""
从 Hermes 会话中挖掘「你自己敲过的话」里的高频词。

只处理 role='user' 且排除工具通知/代码转储的消息，
这才是真实的中文表达习惯。

用法:
    python mine2.py                # 默认输出 500 个候选词
    python mine2.py --top 300
    python mine2.py --minfreq 4    # 至少出现 4 次

输出:
    mined_chat_words.txt   候选词（一行一个，按频次降序）
"""
import os
import re
import io
import sys
import sqlite3
from collections import Counter

import jieba

def get_rime_dir(argv=None):
    """定位 Rime 用户目录，支持 --rime-dir <path> 或 %RIME_DIR%"""
    argv = argv or sys.argv
    if '--rime-dir' in argv:
        return argv[argv.index('--rime-dir') + 1]
    if os.environ.get('RIME_DIR'):
        return os.environ['RIME_DIR']
    return os.path.join(os.environ.get('APPDATA') or
                        os.path.join(os.environ.get('USERPROFILE', ''), 'AppData', 'Roaming'),
                        'Rime')

CHAT_MAX = 7

STOP = set("""
的 了 是 在 我 有 和 就 不 人 都 一 上 也 很 到 说 要 去 你 会 着 没有 看 好
这 那 这个 那个 这些 那些 什么 怎么 为什么 因为 所以 但是 而且 如果 虽然
可以 应该 需要 可能 已经 现在 还是 就是 不是 这样 那样 一下 一样 一直 一些
自己 我们 你们 他们 大家 别人 东西 事情 时候 地方 问题 方法 感觉 觉得 认为
知道 明白 理解 希望 要求 必须 一定 其实 确实 然后 之后 之前 以后 以前 当时
目前 最近 刚才 马上 立刻 用的 进行 通过 根据 按照 关于 对于 由于 为了 除了
包括 例如 比如 嗯 啊 哦 呀 吧 呢 吗 哈 呗 唉 哎 喂 嘛 咯 啦 喔 噢
一个 两个 几个 很多 有些 所有 全部 其他 另外 第一 第二 最后 首先 其次
总之 这里 那里 哪里 这边 那边 上面 下面 里面 外面 前面 后面 中间 旁边
好的 行 对 收到 明白 了解 没问题 辛苦 谢谢 感谢 帮我 给我 让我 看看 试试
还有 那么 这么 一点 有点 太 更 最 才 又 再 还 只 把 被 让 给 跟 从 向 往
用 做 弄 搞 想 要 能 该 得 地 过 来 去 开 关 上 下 里 外 大 小 多 少
""".split())

DUMP_KEYS = (
    '[IMPORTANT: Background', '[INTERNAL NOTIFICATION', '[OUT-OF-BAND',
    'Background process', 'Traceback', 'Output:', 'MEDIA:', 'exit code',
)
SKIP_KINDS = ('hidden', 'process_complete', 'auto_continue', 'steer', 'model_switch')


def load_user_messages():
    db = os.path.join(os.environ.get('LOCALAPPDATA', ''), 'hermes', 'state.db')
    if not os.path.exists(db):
        return []
    uri = 'file:' + db.replace(chr(92), '/') + '?mode=ro'
    c = sqlite3.connect(uri, uri=True)
    rows = c.execute(
        "SELECT content, display_kind FROM messages "
        "WHERE role='user' AND content IS NOT NULL"
    ).fetchall()
    c.close()

    out = []
    for content, kind in rows:
        if kind in SKIP_KINDS:
            continue
        t = (content or '').strip()
        if len(t) < 4 or len(t) > 2500:
            continue
        if any(k in t for k in DUMP_KEYS):
            continue
        if t.count('```') >= 2:
            continue
        if re.match(r'^(hermes|git|pip|npm|cd|ls|curl|python|pwsh|powershell)\b', t):
            continue
        if not re.search(r'[\u4e00-\u9fff]', t):
            continue
        out.append(t)
    return out


def main():
    top_n, min_freq = 500, 3
    a = sys.argv
    if '--top' in a:
        top_n = int(a[a.index('--top') + 1])
    if '--minfreq' in a:
        min_freq = int(a[a.index('--minfreq') + 1])

    msgs = load_user_messages()
    print('可用语料（你自己写的中文消息）: %d 条' % len(msgs))

    jieba.initialize()
    cnt = Counter()
    for m in msgs:
        m = re.sub(r'```.*?```', ' ', m, flags=re.S)
        m = re.sub(r'`[^`]*`', ' ', m)
        m = re.sub(r'https?://\S+', ' ', m)
        m = re.sub(r'[A-Za-z]:\\\\?[^\s"\']+', ' ', m)
        m = re.sub(r'[0-9a-fA-F]{16,}', ' ', m)
        for w in jieba.cut(m):
            w = w.strip()
            if re.fullmatch(r'[\u4e00-\u9fff]{2,%d}' % CHAT_MAX, w) and w not in STOP:
                cnt[w] += 1
            elif re.fullmatch(r'[A-Za-z][A-Za-z0-9_.\-]{2,24}', w) and len(w) >= 3:
                cnt[w] += 1

    items = sorted(((n, w) for w, n in cnt.items() if n >= min_freq), reverse=True)[:top_n]

    out = os.path.join(get_rime_dir(), 'mined_chat_words.txt')
    with io.open(out, 'w', encoding='utf-8', newline='\n') as f:
        f.write('# 从你自己敲过的中文消息里挖出来的高频词，频次>=%d\n' % min_freq)
        f.write('# 删掉不要的，剩下的导入输入法\n')
        for n, w in items:
            f.write(w + '\n')

    print('')
    print('OK %s -> %d 个词' % (out, len(items)))
    print('')
    for i in range(0, min(150, len(items)), 10):
        print('  ' + '   '.join('%s(%d)' % (w, n) for n, w in items[i:i + 10]))


if __name__ == '__main__':
    main()
