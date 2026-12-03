#!/usr/bin/env python
# coding: utf-8
"""
个人词库生成器
把纯文本词表转成 Rime 词库格式（自动注音 + 权重）

用法:
    python build_my_dict.py wordlist.txt
    python build_my_dict.py my_words.txt my_words.local.txt

可以一次传入多个词表，按顺序合并；同一个词以先出现的为准。
个人/隐私词建议放在 my_words.local.txt（已被 .gitignore 忽略），
这样更新公开词表时不会把它们冲掉。

wordlist.txt 格式（每行一个词，简单到极致）:
    嵌入式开发
    雾凇拼音
    # 井号开头的行是注释，会被忽略
    # 也可以手动指定权重: 词<Tab>权重
    配网	8000

输出: my.dict.yaml（放到 %APPDATA%\\Rime\\ 下）
"""
import sys
import os
import re
import io

from pypinyin import lazy_pinyin, Style

HEADER = """# Rime dictionary - 个人词库
# encoding: utf-8
#
# 由 build_my_dict.py 自动生成
# 想加词就编辑同目录下的 my_words.txt，然后重新运行脚本
#
---
name: my
version: "{version}"
sort: by_weight
use_preset_vocabulary: false
...
"""

# 生僻多音字的读音覆盖表（pypinyin 可能注错，在这里手动修正）
PINYIN_OVERRIDE = {
    # 示例: "重装": "chong zhuang",
}

# 默认权重：越大越靠前。rime-ice 常用词权重多在 1000-30000
DEFAULT_WEIGHT = 10000


def has_chinese(s):
    return bool(re.search(r'[\u4e00-\u9fff]', s))


def to_pinyin(word):
    """中文转拼音，英文/数字原样保留（小写）"""
    if word in PINYIN_OVERRIDE:
        return PINYIN_OVERRIDE[word]
    if not has_chinese(word):
        return word.lower()
    parts = []
    for seg in re.findall(r'[\u4e00-\u9fff]+|[A-Za-z0-9]+|\S', word):
        if has_chinese(seg):
            parts.extend(lazy_pinyin(seg, style=Style.NORMAL, errors='default'))
        else:
            parts.append(seg.lower())
    return ' '.join(p for p in parts if p)


def parse_wordlist(path):
    """返回 [(词, 权重), ...]"""
    entries = []
    seen = set()
    with io.open(path, encoding='utf-8') as f:
        for raw in f:
            line = raw.strip()
            if not line or line.startswith('#'):
                continue
            if '\t' in line:
                word, _, w = line.partition('\t')
                word = word.strip()
                try:
                    weight = int(w.strip())
                except ValueError:
                    weight = DEFAULT_WEIGHT
            else:
                word = line
                weight = DEFAULT_WEIGHT
            if not word or word in seen:
                continue
            seen.add(word)
            entries.append((word, weight))
    return entries


def parse_wordlists(paths):
    """合并多个词表；同一个词以先出现的为准。返回 (entries, 实际使用的文件)"""
    merged = []
    seen = set()
    used = []
    for p in paths:
        if not os.path.exists(p):
            continue
        got = parse_wordlist(p)
        if not got:
            continue
        used.append(p)
        for word, weight in got:
            if word in seen:
                continue
            seen.add(word)
            merged.append((word, weight))
    return merged, used


def main():
    if len(sys.argv) < 2:
        print('用法: python build_my_dict.py <词表文件> [更多词表...]')
        sys.exit(1)

    sources = sys.argv[1:]
    entries, used = parse_wordlists(sources)
    if not entries:
        print('词表是空的或文件不存在: ' + ', '.join(sources))
        sys.exit(1)

    out_dir = os.path.dirname(os.path.abspath(used[0]))
    out_path = os.path.join(out_dir, 'my.dict.yaml')

    import datetime
    version = datetime.date.today().isoformat()

    lines = [HEADER.format(version=version)]
    lines.append('# 词条格式: 词 <TAB> 拼音 <TAB> 权重')
    lines.append('')

    no_pinyin = []
    for word, weight in entries:
        py = to_pinyin(word)
        if not py:
            no_pinyin.append(word)
            continue
        lines.append('%s\t%s\t%d' % (word, py, weight))

    with io.open(out_path, 'w', encoding='utf-8', newline='\n') as f:
        f.write('\n'.join(lines) + '\n')

    print('OK 已生成: ' + out_path)
    print('   词条数: %d' % (len(entries) - len(no_pinyin)))
    if len(used) > 1:
        print('   合并词表: ' + ' + '.join(os.path.basename(u) for u in used))
    if no_pinyin:
        print('   跳过(注音失败): ' + ', '.join(no_pinyin))
    print('   示例:')
    for word, weight in entries[:5]:
        print('     %s -> %s (%d)' % (word, to_pinyin(word), weight))


if __name__ == '__main__':
    main()
