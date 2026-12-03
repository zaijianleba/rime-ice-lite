#!/usr/bin/env python
# coding: utf-8
"""
最终筛选：把挖掘结果分成三类
1. 真正缺失的词 -> 进个人词库
2. 词库里有但排位靠后的专用词 -> 进个人词库并提权
3. 英文技术词 -> 单独处理（RIME 中文方案里输入英文需特殊配置）

输出: my_words_final.txt
"""
import os
import sys
import io
import re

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
DICT_FILES = ['cn_dicts/base.dict.yaml', 'cn_dicts/ext.dict.yaml',
              'cn_dicts/tencent.dict.yaml', 'cn_dicts/others.dict.yaml',
              'cn_dicts/8105.dict.yaml']

# 明显是解析噪声、不属于词表的
JUNK = set('''
image url Text IOS URL Context content use ssh key jev from extracted com Warnings
Variable Select Image Get Attached Text user tokens message cos computer agent
Code Error None True False def return import class self print
'''.split())

# 这些是真人会用的专名/术语，值得留
KEEP_ALWAYS = set('''
dota2hub github codex cloud blog Press OTA JSON wsl DeepSeek API hermes google
git esp32 Hermes GLM dota2Hub deepseek Wallachia Token PGL Jev Google Claude C13
配网
'''.split())


def load_words():
    """返回 {词: 最高权重} 以及全部词集合"""
    all_words = set()
    weights = {}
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
                parts = line.rstrip('\n').split('\t')
                if not parts or not parts[0].strip():
                    continue
                w = parts[0].strip()
                all_words.add(w)
                # tencent 无拼音行: 词\t权重；有拼音: 词\t拼音\t权重
                if len(parts) == 2:
                    try:
                        ww = int(parts[1])
                    except ValueError:
                        ww = 0
                    weights[w] = max(weights.get(w, 0), ww)
                elif len(parts) >= 3:
                    try:
                        ww = int(parts[2])
                    except ValueError:
                        ww = 0
                    weights[w] = max(weights.get(w, 0), ww)
    return all_words, weights


def main():
    all_words, weights = load_words()
    print('词库总词条: %d' % len(all_words))

    mined = []
    with io.open(os.path.join(RIME_DIR, 'mined_chat_words.txt'), encoding='utf-8') as f:
        for line in f:
            w = line.strip()
            if w and not w.startswith('#'):
                mined.append(w)

    add_new = []      # 完全没有
    low_rank = []     # 有但权重低（<200）
    already_ok = []

    for w in mined:
        if w in JUNK:
            continue
        has_cjk = bool(re.search(r'[\u4e00-\u9fff]', w))
        if w not in all_words:
            add_new.append(w)
        else:
            wt = weights.get(w, 0)
            # 中文常用词大多权重很高，不用动；低权重的专用词需要提权
            if has_cjk and wt < 800:
                low_rank.append((w, wt))
            elif not has_cjk and w in KEEP_ALWAYS:
                low_rank.append((w, wt))
            else:
                already_ok.append(w)

    print('')
    print('== 完全缺失，需要新增 (%d) ==' % len(add_new))
    print('  ' + ' '.join(add_new))
    print('')
    print('== 存在但权重低(<800)，需要提权 (%d) ==' % len(low_rank))
    for w, wt in sorted(low_rank, key=lambda x: x[1]):
        print('  %-14s 当前权重 %d' % (w, wt))
    print('')
    print('== 已足够，跳过 (%d) ==' % len(already_ok))

    out = os.path.join(RIME_DIR, 'my_words_final.txt')
    with io.open(out, 'w', encoding='utf-8', newline='\n') as f:
        f.write('# 个人词库 - 由真实聊天记录挖掘生成\n')
        f.write('# 每行: 词 <TAB> 权重\n\n')
        f.write('# --- 完全缺失的新词（权重 20000，最高优先级）---\n')
        for w in add_new:
            f.write(w + '\t20000\n')
        f.write('\n# --- 存在但排位靠后的专用词（提权）---\n')
        for w, wt in low_rank:
            f.write(w + '\t15000\n')

    print('')
    print('OK -> %s (%d 词)' % (out, len(add_new) + len(low_rank)))


if __name__ == '__main__':
    main()
