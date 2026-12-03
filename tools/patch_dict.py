# Patch rime_ice.dict.yaml: 挂载个人词库 my.dict.yaml
# 幂等：已经有 - my 就不会重复插入
#
# 为什么必须改这个文件：
#   Rime 的 .dict.yaml 是自编译格式，不支持 .custom.yaml 补丁，
#   只能直接改它的 import_tables。放在最后 = 权重最高。
import io
import os
import sys


def main():
    if len(sys.argv) < 2:
        print('usage: python patch_dict.py <path to rime_ice.dict.yaml>')
        return 1
    path = sys.argv[1]
    if not os.path.exists(path):
        print('[X] not found: ' + path)
        return 1

    text = io.open(path, encoding='utf-8').read()
    if '\n  - my' in text or '\n  - my ' in text:
        print('[=] already mounted: - my')
        return 0

    lines = text.split('\n')
    anchor = None
    in_tables = False
    for i, line in enumerate(lines):
        if line.startswith('import_tables:'):
            in_tables = True
            continue
        if in_tables:
            if line.startswith('  - '):
                anchor = i
            elif line.strip() == '' or line.lstrip().startswith('#'):
                continue
            else:
                break

    if anchor is None:
        print('[X] import_tables not found in ' + path)
        return 1

    lines.insert(anchor + 1, '  - my                # 个人词库（放最后 = 权重最高）')
    io.open(path, 'w', encoding='utf-8', newline='\n').write('\n'.join(lines))
    print('[OK] mounted -> ' + path)
    return 0


if __name__ == '__main__':
    sys.exit(main())
