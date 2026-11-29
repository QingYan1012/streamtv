"""按行/列扫描截图，报出颜色分段的起止坐标。
用来量侧栏宽度、画布圆角边界、底部导航条高度这类布局证据，
比逐点看像素更能说清「东西画在哪」。
"""
import sys

from PIL import Image


def runs(values, step_label, min_run=6, max_report=40):
    out = []
    start = 0
    for i in range(1, len(values)):
        prev = values[start]
        cur = values[i]
        if max(abs(a - b) for a, b in zip(prev[:3], cur[:3])) > 10:
            if i - start >= min_run:
                out.append((start, i - 1, prev))
            start = i
    if len(values) - start >= min_run:
        out.append((start, len(values) - 1, values[start]))
    print(f'{step_label} segments={len(out)}')
    for a, b, color in out[:max_report]:
        print(f'  {a}..{b} width={b - a + 1} rgb=({color[0]},{color[1]},{color[2]})')


def main():
    path = sys.argv[1]
    axis = sys.argv[2]  # row / col
    pos = int(sys.argv[3])
    im = Image.open(path).convert('RGB')
    px = im.load()
    if axis == 'row':
        values = [px[x, pos] for x in range(im.width)]
        label = f'{path} row y={pos} size={im.width}x{im.height}'
    else:
        values = [px[pos, y] for y in range(im.height)]
        label = f'{path} col x={pos} size={im.width}x{im.height}'
    runs(values, label)


main()
