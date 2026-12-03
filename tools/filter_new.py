#!/usr/bin/env python
# coding: utf-8
"""
筛选出「雾凇词库里没有的」个人高频词 —— 这些才是真正需要补充的。

已经有的话，加进去纯属浪费；没有的话，每次都要选字。

用法:
    python filter_new.py
输出:
    my_new_words.txt   需要补充的新词（带频次权重）
"""
import os
import io
import re
import sys
from collections import Counter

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
DICT_FILES = [
    'cn_dicts/8105.dict.yaml',
    'cn_dicts/base.dict.yaml',
    'cn_dicts/ext.dict.yaml',
    'cn_dicts/tencent.dict.yaml',
    'cn_dicts/others.dict.yaml',
]


def load_existing():
    words = set()
    for rel in DICT_FILES:
        p = os.path.join(RIME_DIR, rel)
        if not os.path.exists(p):
            continue
        started = False
        with io.open(p, encoding='utf-8', errors='ignore') as f:
            for line in f:
                if not started:
                    if line.strip() == '...':
                        started = True
                    continue
                if not line.strip() or line.startswith('#'):
                    continue
                w = line.split('\t')[0].strip()
                if w:
                    words.add(w)
    return words


def main():
    existing = load_existing()
    print('雾凇现有词条: %d' % len(existing))

    src = os.path.join(RIME_DIR, 'mined_chat_words.txt')
    mined = []
    with io.open(src, encoding='utf-8') as f:
        for line in f:
            w = line.strip()
            if w and not w.startswith('#'):
                mined.append(w)
    print('挖掘候选: %d' % len(mined))

    # 保留：不在现词库里的
    new = [w for w in mined if w not in existing]
    # 已在词库里的（不需要处理）
    old = [w for w in mined if w in existing]

    print('')
    print('已在词库中(跳过): %d' % len(old))
    print('需要补充的新词: %d' % len(new))
    print('')
    print('新词清单:')
    print('  ' + ' '.join(new))

    out = os.path.join(RIME_DIR, 'my_new_words.txt')
    with io.open(out, 'w', encoding='utf-8', newline='\n') as f:
        f.write('# 雾凇词库里没有的个人高频词\n')
        f.write('# 频次越高排越前；数字是权重\n')
        for w in new:
            f.write(w + '\t8000\n')
    print('')
    print('OK -> %s' % out)


if __name__ == '__main__':
    main()
